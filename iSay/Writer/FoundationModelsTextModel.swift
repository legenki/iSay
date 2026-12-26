import Foundation
import FoundationModels

/// Apple's on-device language model (Apple Intelligence).
@available(macOS 26, iOS 26, *)
@MainActor
final class FoundationModelsTextModel: TextModel {
    private let model = SystemLanguageModel.default

    var availability: TextModelAvailability {
        switch model.availability {
        case .available: return .available
        case .unavailable(.deviceNotEligible): return .unavailable("This \(Device.name) doesn't support Apple Intelligence.")
        case .unavailable(.appleIntelligenceNotEnabled): return .unavailable("Turn on Apple Intelligence in \(Device.settings).")
        case .unavailable(.modelNotReady): return .unavailable("Apple Intelligence is still getting ready.")
        case .unavailable: return .unavailable("Apple Intelligence isn't available.")
        }
    }

    var contextTokens: Int { model.contextSize }

    func prewarm() {
        LanguageModelSession(model: model).prewarm()
    }

    func stream(instructions: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    // A new session per request: chunks are independent, and history would eat the context.
                    let session = LanguageModelSession(model: model, instructions: instructions)
                    for try await snapshot in session.streamResponse(to: prompt) {
                        continuation.yield(snapshot.content)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.writerError(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func writerError(_ error: Error) -> Error {
        guard let e = error as? LanguageModelSession.GenerationError else { return error }
        switch e {
        case .guardrailViolation, .refusal: return WriterError.declined
        case .unsupportedLanguageOrLocale: return WriterError.unsupportedLanguage
        case .exceededContextWindowSize: return WriterError.contextOverflow
        case .rateLimited, .concurrentRequests: return WriterError.busy
        case .assetsUnavailable: return WriterError.unavailable("Apple Intelligence is still getting ready.")
        default: return WriterError.failed(e.localizedDescription)
        }
    }
}
