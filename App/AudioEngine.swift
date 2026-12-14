import Foundation
import AVFoundation
import UniformTypeIdentifiers

struct AudioSource: Identifiable, Sendable {
    let id = UUID()
    let url: URL
    let name: String
    let duration: Double
    let peaks: [Float]
}

enum AudioError: LocalizedError {
    case unsupported, tooLarge, invalidRange
    var errorDescription: String? {
        switch self {
        case .unsupported: "Không đọc được âm thanh hoặc file không hỗ trợ."
        case .tooLarge: "File tối đa 100 MB, thời lượng tối đa 30 phút."
        case .invalidRange: "Chọn đoạn nhạc từ 1 đến 29 giây."
        }
    }
}

enum AudioEngine {
    static let maxClipDuration = 29.0

    static func url(for clip: AudioClip) -> URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sounds", isDirectory: true)
            .appendingPathComponent(clip.fileName)
    }

    static func importAudio(_ input: URL) throws -> AudioSource {
        let accessed = input.startAccessingSecurityScopedResource()
        defer { if accessed { input.stopAccessingSecurityScopedResource() } }
        let size = try input.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= 100 * 1024 * 1024 else { throw AudioError.tooLarge }
        let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(input.pathExtension)
        try FileManager.default.copyItem(at: input, to: local)
        do {
            let file = try AVAudioFile(forReading: local)
            let format = file.processingFormat
            guard format.sampleRate > 0, (1...2).contains(Int(format.channelCount)), file.length > 0 else { throw AudioError.unsupported }
            let duration = Double(file.length) / format.sampleRate
            guard duration >= 1, duration <= 1800 else { throw AudioError.tooLarge }
            let count = 220
            var peaks = Array(repeating: Float.zero, count: count)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else { throw AudioError.unsupported }
            var offset: AVAudioFramePosition = 0
            while offset < file.length {
                try file.read(into: buffer)
                let frames = Int(buffer.frameLength)
                guard frames > 0, let channels = buffer.floatChannelData else { break }
                for frame in stride(from: 0, to: frames, by: 4) {
                    let bin = min(count - 1, Int(Double(offset + AVAudioFramePosition(frame)) / Double(file.length) * Double(count)))
                    for channel in 0..<Int(format.channelCount) {
                        peaks[bin] = max(peaks[bin], abs(channels[channel][frame]))
                    }
                }
                offset += AVAudioFramePosition(frames)
            }
            let largest = max(peaks.max() ?? 0, 0.001)
            return AudioSource(url: local, name: input.deletingPathExtension().lastPathComponent,
                               duration: duration, peaks: peaks.map { $0 / largest })
        } catch {
            try? FileManager.default.removeItem(at: local)
            throw error
        }
    }

    static func export(_ source: AudioSource, start: Double, end: Double) throws -> AudioClip {
        guard start.isFinite, end.isFinite, start >= 0, end <= source.duration,
              end - start >= 1, end - start <= maxClipDuration + 0.001 else { throw AudioError.invalidRange }
        let clip = AudioClip(name: source.name + " • " + String(format: "%.0fs", end - start))
        let destination = url(for: clip)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let input = try AVAudioFile(forReading: source.url)
        let format = input.processingFormat
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        do {
            let output = try AVAudioFile(forWriting: destination, settings: settings)
            input.framePosition = AVAudioFramePosition(start * format.sampleRate)
            var remaining = min(input.length - input.framePosition,
                                AVAudioFramePosition((end - start) * format.sampleRate))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else { throw AudioError.unsupported }
            while remaining > 0 {
                try input.read(into: buffer, frameCount: AVAudioFrameCount(min(remaining, 8192)))
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
                remaining -= AVAudioFramePosition(buffer.frameLength)
            }
            return clip
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}
