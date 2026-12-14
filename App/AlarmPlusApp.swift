import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

@main
struct AlarmPlusApp: App {
    @StateObject private var store = AlarmStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            AlarmHome(store: store)
                .tint(.indigo)
                .task { await store.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await store.refresh() } }
                }
        }
    }
}

struct AlarmHome: View {
    @ObservedObject var store: AlarmStore
    @State private var editing: AlarmItem?
    @State private var showSkip = false
    @State private var skipScope = SkipScope.today
    @State private var deleting: AlarmItem?
    private let accent = Color(red: 0.38, green: 0.40, blue: 0.86)

    init(store: AlarmStore) { self.store = store }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month()))
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text("Alarm+").font(.system(size: 42, weight: .heavy, design: .rounded))
                        }
                        Spacer()
                        Button { editing = AlarmItem() } label: {
                            Image(systemName: "plus").font(.title2.bold())
                                .frame(width: 54, height: 54)
                                .foregroundStyle(.white)
                                .background(accent, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .accessibilityLabel("Thêm báo thức")
                        .disabled(store.busy || store.pending || !store.storageReady)
                    }

                    skipCard
                    if store.pending || !store.authorized || !store.storageReady {
                        Label("Cần kiểm tra quyền hoặc đồng bộ báo thức.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    if let warning = store.warning {
                        Label(warning, systemImage: "speaker.wave.2").font(.footnote).foregroundStyle(.orange)
                    }
                    if store.pending {
                        Button("Hủy thay đổi chưa đồng bộ", role: .destructive) { Task { await store.revertPending() } }
                            .disabled(store.busy || !store.storageReady)
                    }
                    if store.busy { ProgressView("Đang đồng bộ lịch…") }
                    HStack {
                        Text("Lịch báo thức").font(.title2.bold())
                        Spacer()
                        Text("\(store.items.filter(\.enabled).count) đang bật").font(.subheadline).foregroundStyle(.secondary)
                    }

                    if store.items.isEmpty {
                        ContentUnavailableView("Chưa có báo thức", systemImage: "alarm",
                                               description: Text("Thêm báo thức để bắt đầu."))
                    }
                    ForEach(store.items.sorted { $0.time < $1.time }) { item in
                        alarmRow(item)
                    }
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        Label("Đồng bộ lại lịch", systemImage: "arrow.clockwise").font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).padding(14)
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.busy || !store.storageReady)
                    if store.activeSkip != nil {
                        Text("Mở lại Alarm+ vào ngày mai để khôi phục lịch lặp vô thời hạn. Các lần dự phòng của thứ bị bỏ qua đã được đăng ký cho 4 tuần.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(22)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarHidden(true)
            .sheet(item: $editing) { item in
                AlarmEditor(item: item, library: store.clipLibrary) { value in
                    await store.save(value)
                }
            }
            .sheet(isPresented: $showSkip) { skipSheet }
            .alert("Lỗi đồng bộ", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                Button("Đóng", role: .cancel) { store.error = nil }
            } message: { Text(store.error ?? "") }
            .confirmationDialog("Xóa báo thức?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Xóa", role: .destructive) {
                    if let item = deleting { Task { await store.delete(item.id) } }
                    deleting = nil
                }
            }
        }
    }

    private var skipCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                Image(systemName: "moon.zzz.fill").font(.title2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.activeSkip == nil ? "Nghỉ báo thức hôm nay" : "Đang bỏ qua hôm nay").font(.headline)
                    Text("Giữ nguyên cấu hình lặp").font(.caption).opacity(0.8)
                }
                Spacer()
            }
            HStack {
                Button {
                    skipScope = .today
                    showSkip = true
                } label: {
                    Text("Chọn khoảng nghỉ").font(.subheadline.bold()).padding(10)
                        .frame(maxWidth: .infinity)
                        .background(.white.opacity(0.17), in: RoundedRectangle(cornerRadius: 12))
                }
                if store.activeSkip != nil {
                    Button("Khôi phục") { Task { await store.undoSkip() } }.font(.subheadline.bold())
                }
            }
            .disabled(store.busy || store.pending || !store.storageReady)
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(LinearGradient(colors: [Color(red: 0.20, green: 0.24, blue: 0.48), accent],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24))
    }

    private func alarmRow(_ item: AlarmItem) -> some View {
        let skipped = item.enabled && store.activeSkip?.applies(item, now: Date(), calendar: .current) == true
        return HStack(spacing: 15) {
            Button { editing = item } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.time).font(.system(size: 42, weight: .medium, design: .rounded)).monospacedDigit()
                        if skipped { Text("Đã bỏ qua").font(.caption).foregroundStyle(.orange) }
                    }
                    Text(item.title).font(.headline)
                    Text(repeatText(item)).font(.caption).foregroundStyle(.secondary)
                    if let clip = item.clip {
                        Label(clip.name, systemImage: "music.note").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .foregroundStyle(item.enabled ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            VStack {
                Toggle("Bật báo thức", isOn: Binding(get: { item.enabled }, set: { _ in Task { await store.toggle(item.id) } }))
                    .labelsHidden().tint(accent)
                Button { deleting = item } label: {
                    Image(systemName: "trash").font(.footnote).padding(10)
                }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Xóa báo thức")
            }
        }
        .disabled(store.busy || store.pending || !store.storageReady)
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
    }

    private func repeatText(_ item: AlarmItem) -> String {
        if item.weekdays.isEmpty { return "Một lần" }
        if item.weekdays.count == 7 { return "Hằng ngày" }
        if item.weekdays == [2,3,4,5,6] { return "Thứ 2 – Thứ 6" }
        return item.weekdays.map { $0 == 1 ? "CN" : "T\($0)" }.joined(separator: " · ")
    }

    private var skipSheet: some View {
        NavigationStack {
            Form {
                Section("Bỏ qua báo thức") {
                    Picker("Thời gian", selection: $skipScope) {
                        ForEach(SkipScope.allCases) { scope in Text(scope.title).tag(scope) }
                    }.pickerStyle(.inline)
                    Text("Chỉ tác động hôm nay. Báo thức lặp được giữ, báo thức một lần bị bỏ qua trong ngày sẽ hết hạn. Một lần lặp của thứ đã bỏ qua được dự phòng trong 4 tuần; mở app sau hôm nay để khôi phục lịch lặp đầy đủ.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Button("Xác nhận tạm ngưng", role: .destructive) {
                    let scope = skipScope
                    showSkip = false
                    Task { await store.skip(scope) }
                }
            }
            .navigationTitle("Tạm ngưng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { showSkip = false } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct AlarmEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: AlarmItem
    var library: [AudioClip]
    var onSave: (AlarmItem) async -> Bool
    @State private var importing = false
    @State private var source: AudioSource?
    @State private var loading = false
    @State private var error: String?
    @State private var saving = false

    init(item: AlarmItem, library: [AudioClip], onSave: @escaping (AlarmItem) async -> Bool) {
        _item = State(initialValue: item)
        self.library = library
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Giờ", selection: Binding(get: {
                        Calendar.current.date(bySettingHour: item.hour, minute: item.minute, second: 0, of: Date()) ?? Date()
                    }, set: {
                        item.hour = Calendar.current.component(.hour, from: $0)
                        item.minute = Calendar.current.component(.minute, from: $0)
                    }), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden()
                    TextField("Tên báo thức", text: $item.label)
                    Toggle("Bật báo thức", isOn: $item.enabled)
                }
                Section("Lặp") {
                    HStack {
                        Button("Hằng ngày") { item.weekdays = Array(1...7) }.buttonStyle(.borderless)
                        Spacer()
                        Button("Một lần") { item.weekdays = [] }.buttonStyle(.borderless)
                    }
                    HStack(spacing: 5) {
                        ForEach([2,3,4,5,6,7,1], id: \.self) { day in
                            Button(day == 1 ? "CN" : "T\(day)") {
                                if item.weekdays.contains(day) { item.weekdays.removeAll { $0 == day } }
                                else { item.weekdays.append(day); item.weekdays.sort() }
                            }
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .foregroundStyle(item.weekdays.contains(day) ? Color.white : Color.primary)
                            .background(item.weekdays.contains(day) ? Color.indigo : Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section("Âm báo") {
                    Label(item.clip?.name ?? "Âm mặc định", systemImage: "speaker.wave.2")
                    Button("Chọn file nhạc và cắt đoạn") { importing = true }
                    if !library.isEmpty {
                        Menu("Dùng lại đoạn nhạc") {
                            ForEach(library) { clip in Button(clip.name) { item.clip = clip } }
                        }
                    }
                    if item.clip != nil {
                        Button("Dùng âm mặc định", role: .destructive) { item.clip = nil }
                    }
                    if loading { ProgressView("Đang phân tích âm thanh…") }
                }
                if let error { Section { Text(error).foregroundStyle(.red).font(.footnote) } }
            }
            .navigationTitle("Báo thức")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Đang lưu…" : "Lưu") {
                        saving = true
                        Task {
                            if await onSave(item) { dismiss() }
                            else { error = "Không lưu được lịch. Đóng màn hình và đồng bộ lại." }
                            saving = false
                        }
                    }.disabled(saving || loading)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
                switch result {
                case .success(let url):
                    loading = true
                    error = nil
                    Task {
                        do { source = try await Task.detached(priority: .userInitiated) { try AudioEngine.importAudio(url) }.value }
                        catch { self.error = error.localizedDescription }
                        loading = false
                    }
                case .failure(let failure): error = failure.localizedDescription
                }
            }
            .sheet(item: $source) { source in
                AudioTrimmer(source: source) { clip in item.clip = clip }
            }
        }
        .interactiveDismissDisabled(saving || loading)
    }
}
