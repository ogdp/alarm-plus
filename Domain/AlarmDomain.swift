import Foundation

struct AudioClip: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var fileName: String { id.uuidString + ".caf" }
}

struct AlarmItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var hour = 7
    var minute = 15
    var label = ""
    var enabled = true
    // Foundation weekday convention: Sunday = 1, Saturday = 7.
    var weekdays = Array(1...7)
    var once: Date?
    var clip: AudioClip?
    var title: String { label.isEmpty ? "Báo thức" : label }
    var time: String { String(format: "%02d:%02d", hour, minute) }
}

enum SkipScope: Int, CaseIterable, Identifiable {
    case morning = 1, afternoon = 2, today = 3
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .morning: "Buổi sáng · 00:00–12:00"
        case .afternoon: "Buổi chiều · 12:00–24:00"
        case .today: "Cả ngày hôm nay"
        }
    }
}

struct SkipRule: Codable, Hashable {
    var day: Date
    var mask: Int
    func applies(_ item: AlarmItem, now: Date, calendar: Calendar) -> Bool {
        guard calendar.isDate(day, inSameDayAs: now) else { return false }
        let bit = item.hour < 12 ? 1 : 2
        guard mask & bit != 0 else { return false }
        if let once = item.once, item.weekdays.isEmpty {
            return calendar.isDate(once, inSameDayAs: now)
        }
        return item.weekdays.contains(calendar.component(.weekday, from: now))
    }
}

enum Slot: Codable, Hashable {
    case weekly([Int])
    case fixed(Date)
}

struct Registration: Codable, Hashable, Identifiable {
    var id = UUID()
    var alarm: AlarmItem
    var slot: Slot
}

enum Planner {
    static let reserveWeeks = 4

    static func nextDate(hour: Int, minute: Int, after: Date, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: after,
                          matching: DateComponents(hour: hour, minute: minute, second: 0),
                          matchingPolicy: .nextTime,
                          repeatedTimePolicy: .first,
                          direction: .forward)
    }

    static func slots(for item: AlarmItem, skip: SkipRule?, now: Date, calendar: Calendar = .current) -> [Slot] {
        guard item.enabled else { return [] }
        let skipped = skip?.applies(item, now: now, calendar: calendar) == true
        if item.weekdays.isEmpty {
            guard let date = item.once, date > now, !skipped else { return [] }
            return [.fixed(date)]
        }
        let days = Array(Set(item.weekdays)).sorted()
        guard skipped else { return [.weekly(days)] }
        let weekday = calendar.component(.weekday, from: now)
        let remaining = days.filter { $0 != weekday }
        var result: [Slot] = remaining.isEmpty ? [] : [.weekly(remaining)]
        // Weekly recurrence has no public one-day exclusion. Reserve the excluded weekday
        // for the next 4 weeks before cancelling the old recurrence.
        for week in 1...reserveWeeks {
            guard let futureDay = calendar.date(byAdding: .day, value: 7 * week, to: calendar.startOfDay(for: now)),
                  let date = calendar.date(bySettingHour: item.hour, minute: item.minute, second: 0, of: futureDay),
                  calendar.isDate(date, inSameDayAs: futureDay), date > now else { continue }
            result.append(.fixed(date))
        }
        return result
    }

    static func registrations(items: [AlarmItem], skip: SkipRule?, previous: [Registration], now: Date,
                              calendar: Calendar = .current) -> [Registration] {
        items.flatMap { item in
            slots(for: item, skip: skip, now: now, calendar: calendar).map { slot in
                previous.first { $0.alarm == item && $0.slot == slot } ?? Registration(alarm: item, slot: slot)
            }
        }
    }
}
