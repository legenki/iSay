import AVFoundation

/// Renders an utterance to an audio file using AVSpeechSynthesizer.write(_:toBufferCallback:).
///
/// The end is an empty buffer or the delegate's `didFinish`, whichever comes first: the system
/// doesn't always send the empty buffer, and waiting for it alone would never return.
final class AudioExporter: NSObject, AVSpeechSynthesizerDelegate {
    enum ExportError: LocalizedError {
        case noAudio
        var errorDescription: String? { "The voice produced no audio for this text." }
    }

    private let synthesizer = AVSpeechSynthesizer()
    /// Buffers and delegate calls may arrive on different threads.
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var continuation: CheckedContinuation<Void, Error>?

    func export(_ utterance: AVSpeechUtterance, format: ExportFormat, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        synthesizer.delegate = self
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            lock.withLock { continuation = cont }
            synthesizer.write(utterance) { [self] buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 { finish() } else { append(pcm, format: format, to: url) }
            }
        }
    }

    private func append(_ pcm: AVAudioPCMBuffer, format: ExportFormat, to url: URL) {
        do {
            try lock.withLock {
                guard continuation != nil else { return }
                if file == nil {
                    let f = pcm.format
                    file = try AVAudioFile(forWriting: url,
                                           settings: format.fileSettings(sampleRate: f.sampleRate, channels: f.channelCount),
                                           commonFormat: f.commonFormat,
                                           interleaved: f.isInterleaved)
                }
                try file?.write(from: pcm)
            }
        } catch {
            finish(throwing: error)
        }
    }

    /// Closes the file and returns to the caller; later calls do nothing.
    private func finish(throwing error: Error? = nil) {
        let (cont, wroteAudio) = lock.withLock {
            defer { continuation = nil; file = nil }
            return (continuation, file != nil)
        }
        if let error {
            cont?.resume(throwing: error)
        } else if wroteAudio {
            cont?.resume()
        } else {
            cont?.resume(throwing: ExportError.noAudio)
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { finish() }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { finish() }
}
