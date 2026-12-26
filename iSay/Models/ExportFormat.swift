import AVFoundation
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case m4a, wav, aiff, caf

    var id: String { rawValue }
    var title: String {
        switch self {
        case .m4a: "M4A (AAC)"
        case .wav: "WAV"
        case .aiff: "AIFF"
        case .caf: "CAF"
        }
    }
    var fileExtension: String { rawValue }

    /// The voice and the first words, without characters that don't belong in a file name.
    static func fileName(for text: String, voice: String?) -> String {
        let voice = voice ?? "iSay"
        let snippet = String(text.split(whereSeparator: \.isNewline).first?.prefix(30) ?? "")
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespaces)
        return snippet.isEmpty ? voice : "\(voice) — \(snippet)"
    }

    var contentType: UTType {
        switch self {
        case .m4a: UTType("com.apple.m4a-audio") ?? .mpeg4Audio   // .mpeg4Audio saves as .mp4
        case .wav: .wav
        case .aiff: .aiff
        case .caf: UTType(filenameExtension: "caf") ?? .audio
        }
    }

    func fileSettings(sampleRate: Double, channels: AVAudioChannelCount) -> [String: Any] {
        switch self {
        case .m4a:
            return [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate,
                    AVNumberOfChannelsKey: channels, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue]
        case .wav:
            return [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
                    AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        case .aiff:
            return [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
                    AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: true]
        case .caf:
            return [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
                    AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 32,
                    AVLinearPCMIsFloatKey: true]
        }
    }
}
