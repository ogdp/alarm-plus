import SwiftUI
import AVFoundation

struct AudioTrimmer: View {
    @Environment(\.dismiss) private var dismiss
    let source: AudioSource
    var onSave: (AudioClip) -> Void
    @State private var start = 0.0
    @State private var end = 1.0
    @State private var player: AVAudioPlayer?
    @State private var playing = false
    @State private var saving = false
    @State private var error: String?
    private var selectionLength: Double { end - start }

    init(source: AudioSource, onSave: @escaping (AudioClip) -> Void) {
        self.source = source
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label(source.name, systemImage: "music.note").font(.title2.bold())
                    Text("Kéo hai đầu vùng chọn hoặc chỉnh thanh trượt. Tối đa 29 giây.")
                        .foregroundStyle(.secondary).font(.subheadline)
                    waveform.frame(height: 150)
                    HStack {
                        metric("Bắt đầu", start)
                        Spacer()
                        metric("Kết thúc", end)
                        Spacer()
                        metric("Độ dài", selectionLength)
                    }
                    Text("Bắt đầu").font(.subheadline.weight(.medium))
                    Slider(value: Binding(get: { start }, set: { setStart($0) }), in: 0...max(0.001, source.duration - 1))
                        .disabled(source.duration <= 1)
                    Text("Kết thúc").font(.subheadline.weight(.medium))
                    Slider(value: Binding(get: { end }, set: { setEnd($0) }), in: 1...max(1.001, source.duration))
                        .disabled(source.duration <= 1)
                    Button {
                        if playing { stop() } else { preview() }
                    } label: {
                        Label(playing ? "Dừng nghe thử" : "Nghe thử đoạn chọn", systemImage: playing ? "pause.fill" : "play.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(12)
                    }.buttonStyle(.borderedProminent)
                    if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                }
                .padding(24)
            }
            .navigationTitle("Cắt nhạc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Đang lưu…" : "Dùng đoạn này") {
                        stop()
                        saving = true
                        let from = start, to = end, audio = source
                        Task {
                            do {
                                let clip = try await Task.detached(priority: .userInitiated) { try AudioEngine.export(audio, start: from, end: to) }.value
                                onSave(clip)
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                            saving = false
                        }
                    }.disabled(saving)
                }
            }
        }
        .onAppear { end = min(source.duration, AudioEngine.maxClipDuration) }
        .onDisappear { stop(); try? FileManager.default.removeItem(at: source.url) }
        .interactiveDismissDisabled(saving)
        .task(id: playing) {
            while playing && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                if let player, player.currentTime >= end || !player.isPlaying { stop() }
            }
        }
    }

    private func setStart(_ value: Double) {
        stop()
        start = min(max(0, value), max(0, source.duration - 1))
        end = min(source.duration, max(start + 1, min(end, start + AudioEngine.maxClipDuration)))
    }
    private func setEnd(_ value: Double) {
        stop()
        end = min(source.duration, max(1, value))
        start = max(0, min(end - 1, max(start, end - AudioEngine.maxClipDuration)))
    }

    private func metric(_ label: String, _ seconds: Double) -> some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(String(format: "%d:%04.1f", Int(seconds) / 60, seconds.truncatingRemainder(dividingBy: 60)))
                .font(.title3.monospacedDigit().bold())
        }
    }

    private var waveform: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let left = width * CGFloat(start / source.duration)
            let right = width * CGFloat(end / source.duration)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12).fill(Color(uiColor: .secondarySystemGroupedBackground))
                Rectangle().fill(Color.indigo.opacity(0.15)).frame(width: max(1, right - left)).offset(x: left)
                Canvas { context, size in
                    let step = size.width / CGFloat(max(source.peaks.count, 1))
                    for (index, peak) in source.peaks.enumerated() {
                        let x = CGFloat(index) * step
                        let h = max(2, CGFloat(peak) * size.height * 0.75)
                        let bar = CGRect(x: x, y: (size.height - h) / 2, width: max(1, step * 0.7), height: h)
                        context.fill(Path(roundedRect: bar, cornerRadius: 1), with: .color(x >= left && x <= right ? .indigo : .secondary.opacity(0.45)))
                    }
                }
                handle(at: left, width: width, isStart: true)
                handle(at: right, width: width, isStart: false)
            }
            .coordinateSpace(name: "wave")
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityLabel("Dạng sóng âm thanh")
    }

    private func handle(at x: CGFloat, width: CGFloat, isStart: Bool) -> some View {
        RoundedRectangle(cornerRadius: 6).fill(Color.indigo)
            .frame(width: 8, height: 100)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
            .offset(x: min(width - 16, max(-12, x - 16)))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("wave")).onChanged { value in
                let seconds = Double(min(width, max(0, value.location.x)) / max(width, 1)) * source.duration
                if isStart { setStart(seconds) } else { setEnd(seconds) }
            })
    }

    private func preview() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            let audio = try AVAudioPlayer(contentsOf: source.url)
            audio.currentTime = start
            audio.prepareToPlay()
            player = audio
            playing = audio.play()
            if !playing { throw AudioError.unsupported }
        } catch { stop(); self.error = error.localizedDescription }
    }
    private func stop() {
        player?.stop()
        player = nil
        if playing { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        playing = false
    }
}
