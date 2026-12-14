import Foundation
import SwiftUI
import AlarmKit
import ActivityKit
import OSLog

struct WakeMetadata: AlarmMetadata {}

struct Snapshot: Codable {
    var items: [AlarmItem] = []
    var skip: SkipRule?
    var registrations: [Registration] = []
}

struct DiskState: Codable {
    var version = 1
    var committed = Snapshot()
    var pending: Snapshot?
}

enum StoreError: LocalizedError {
    case authorization, invalidTime, journal, nearAlarm, missingAudio
    var errorDescription: String? {
        switch self {
        case .authorization: "Chưa cấp quyền báo thức. Hãy bật quyền trong Cài đặt."
        case .invalidTime: "Giờ báo thức không hợp lệ."
        case .journal: "Dữ liệu chưa đồng bộ. Chọn Đồng bộ lại trước khi chỉnh sửa."
        case .nearAlarm: "Có báo thức sắp reo hoặc đang reo. Hãy dừng báo thức rồi thử lại."
        case .missingAudio: "Không tìm thấy file nhạc. Hãy sửa báo thức và chọn âm mặc định."
        }
    }
}

@MainActor
final class AlarmStore: ObservableObject {
    @Published private(set) var state = DiskState()
    @Published private(set) var busy = false
    @Published var error: String?
    @Published private(set) var warning: String?
    @Published private(set) var storageReady = true
    @Published private(set) var authorized = false
    private let manager = AlarmManager.shared
    private let logger = Logger(subsystem: "vn.alarmplus.app", category: "Scheduler")
    private var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("alarm-state-v1.json")
    }
    var items: [AlarmItem] { state.committed.items }
    var clipLibrary: [AudioClip] {
        Array(Set(items.compactMap(\.clip))).sorted { $0.name < $1.name }
    }
    var activeSkip: SkipRule? {
        guard let skip = state.committed.skip, Calendar.current.isDateInToday(skip.day) else { return nil }
        return skip
    }
    var pending: Bool { state.pending != nil }

    init() {
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let loaded = try JSONDecoder().decode(DiskState.self, from: Data(contentsOf: fileURL))
                guard loaded.version == 1 else { throw StoreError.journal }
                state = loaded
            }
        } catch {
            // Fail closed: never overwrite corrupted or newer-version data.
            storageReady = false
            self.error = "Không đọc được dữ liệu. Không thay đổi báo thức hệ thống."
            logger.error("Persistent state could not be decoded")
        }
    }

    private func persist(_ value: DiskState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: fileURL, options: .atomic)
        state = value
    }

    private func authorize() async throws {
        let status = try await manager.requestAuthorization()
        authorized = status == .authorized
        guard authorized else { throw StoreError.authorization }
    }

    private func schedule(_ registration: Registration) async throws {
        let item = registration.alarm
        let schedule: Alarm.Schedule
        switch registration.slot {
        case .fixed(let date): schedule = .fixed(date)
        case .weekly(let days):
            let weekdays: [Locale.Weekday] = days.compactMap { day in
                switch day {
                case 1: .sunday
                case 2: .monday
                case 3: .tuesday
                case 4: .wednesday
                case 5: .thursday
                case 6: .friday
                case 7: .saturday
                default: nil
                }
            }
            schedule = .relative(.init(time: .init(hour: item.hour, minute: item.minute), repeats: .weekly(weekdays)))
        }
        let sound: AlertConfiguration.AlertSound
        if let clip = item.clip {
            guard FileManager.default.fileExists(atPath: AudioEngine.url(for: clip).path) else { throw StoreError.missingAudio }
            sound = .named(clip.fileName)
        } else {
            sound = .default
        }
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: item.title),
            stopButton: AlarmButton(text: "Dừng", textColor: .white, systemImageName: "stop.circle")
        )
        let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                                         metadata: WakeMetadata(), tintColor: .indigo)
        let config = AlarmManager.AlarmConfiguration<WakeMetadata>.alarm(schedule: schedule, attributes: attributes, sound: sound)
        _ = try await manager.schedule(id: registration.id, configuration: config)
    }

    // Persist intent FIRST. Register new alarms before removing obsolete ones.
    // If anything fails, keep the journal, stop modifying and offer explicit retry.
    private func reconcile(_ target: Snapshot) async throws {
        let alarms = try manager.alarms
        let desired = Set(target.registrations.map(\.id))
        guard !alarms.contains(where: { $0.state == .alerting && !desired.contains($0.id) }) else { throw StoreError.nearAlarm }
        var next = state
        next.pending = target
        try persist(next)
        var actual = Set(alarms.map(\.id))
        var added: [UUID] = []
        do {
            for entry in target.registrations where !actual.contains(entry.id) {
                if case .fixed(let date) = entry.slot, date <= Date() { continue }
                try await schedule(entry)
                added.append(entry.id)
                actual.insert(entry.id)
            }
        } catch {
            // Keep old registrations on scheduling failure; report any rollback issue.
            for id in added {
                do { try manager.cancel(id: id) }
                catch { logger.error("Rollback failed for new registration") }
            }
            throw error
        }
        // This app's daemon registrations are isolated from Apple Clock.
        for id in actual.subtracting(desired) {
            try manager.cancel(id: id)
        }
        var committed = DiskState()
        committed.committed = target
        try persist(committed)
        logger.info("Scheduler committed \(desired.count) registrations")
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !busy, storageReady else { return }
        busy = true
        defer { busy = false }
        error = nil
        warning = nil
        do { try await operation() }
        catch {
            logger.error("Alarm operation failed")
            self.error = "\(error.localizedDescription)\nKiểm tra lại lịch và chọn Đồng bộ lại. Không dựa vào báo thức chưa đồng bộ."
        }
    }

    private func plan(_ candidate: Snapshot, now: Date = Date()) -> Snapshot {
        var result = candidate
        if let rule = result.skip, !Calendar.current.isDate(rule.day, inSameDayAs: now) { result.skip = nil }
        for index in result.items.indices {
            let item = result.items[index]
            if let clip = item.clip, !FileManager.default.fileExists(atPath: AudioEngine.url(for: clip).path) {
                result.items[index].clip = nil
                warning = "File nhạc không còn. Báo thức được chuyển sang âm mặc định."
            }
            if item.weekdays.isEmpty, let date = item.once, date <= now { result.items[index].enabled = false }
        }
        let previous = candidate.registrations + state.committed.registrations
        result.registrations = Planner.registrations(items: result.items, skip: result.skip,
                                                     previous: previous, now: now)
        return result
    }

    // Called on foreground and on demand. Never requires a midnight background timer.
    func refresh() async {
        await perform {
            try await authorize()
            let candidate = state.pending ?? state.committed
            let target = plan(candidate)
            try await reconcile(target)
        }
    }

    private func update(_ change: (inout Snapshot) throws -> Void) async {
        await perform {
            guard state.pending == nil else { throw StoreError.journal }
            try await authorize()
            var candidate = state.committed
            try change(&candidate)
            try await reconcile(plan(candidate))
        }
    }

    func save(_ item: AlarmItem) async -> Bool {
        guard !busy, storageReady else { return false }
        await update { snapshot in
            var value = item
            guard (0...23).contains(value.hour), (0...59).contains(value.minute) else { throw StoreError.invalidTime }
            value.weekdays = Array(Set(value.weekdays.filter { (1...7).contains($0) })).sorted()
            if value.weekdays.isEmpty {
                value.once = Planner.nextDate(hour: value.hour, minute: value.minute, after: Date())
                guard value.once != nil else { throw StoreError.invalidTime }
            } else { value.once = nil }
            if let index = snapshot.items.firstIndex(where: { $0.id == value.id }) {
                snapshot.items[index] = value
            } else { snapshot.items.append(value) }
        }
        return error == nil && !pending
    }

    func revertPending() async {
        await perform {
            guard state.pending != nil else { return }
            try await authorize()
            try await reconcile(plan(state.committed))
        }
    }

    func toggle(_ id: UUID) async {
        await update { snapshot in
            guard let index = snapshot.items.firstIndex(where: { $0.id == id }) else { return }
            snapshot.items[index].enabled.toggle()
            let item = snapshot.items[index]
            if item.enabled, item.weekdays.isEmpty {
                snapshot.items[index].once = Planner.nextDate(hour: item.hour, minute: item.minute, after: Date())
            }
        }
    }

    func delete(_ id: UUID) async {
        await update { $0.items.removeAll { $0.id == id } }
    }

    func skip(_ scope: SkipScope) async {
        await update { snapshot in
            let now = Date()
            let mask = activeSkip?.mask ?? 0
            snapshot.skip = SkipRule(day: now, mask: mask | scope.rawValue)
        }
    }

    func undoSkip() async { await update { $0.skip = nil } }
}
