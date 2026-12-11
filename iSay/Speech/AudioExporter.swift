import AVFoundation

/// Renders an utterance to an audio file using AVSpeechSynthesizer.write(_:toBufferCallback:).
final class AudioExporter {
    enum ExportError: LocalizedError {
        case noAudio
        var errorDescription: String? { "The voice produced no audio for this text." }
    }

    private let synthesizer = AVSpeechSynthesizer()

    func export(_ utterance: AVSpeechUtterance, format: ExportFormat, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let synth = synthesizer
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            var file: AVAudioFile?
            var finished = false
            synth.write(utterance) { buffer in
                guard !finished else { return }
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                do {
                    if pcm.frameLength == 0 {
                        finished = true
                        file = nil // closes the file
                        if FileManager.default.fileExists(atPath: url.path) {
                            cont.resume()
                        } else {
                            cont.resume(throwing: ExportError.noAudio)
                        }
                        return
                    }
                    if file == nil {
                        let f = pcm.format
                        file = try AVAudioFile(forWriting: url,
                                               settings: format.fileSettings(sampleRate: f.sampleRate, channels: f.channelCount),
                                               commonFormat: f.commonFormat,
                                               interleaved: f.isInterleaved)
                    }
                    try file?.write(from: pcm)
                } catch {
                    finished = true
                    file = nil
                    cont.resume(throwing: error)
                }
            }
        }
    }
}
