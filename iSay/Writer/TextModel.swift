import Foundation

enum TextModelAvailability: Equatable {
    case available
    case unavailable(String)   // why, in words for a tooltip
}

/// A language model that rewrites text. The app uses Apple's on-device model; tests use a fake.
@MainActor
protocol TextModel: AnyObject {
    var availability: TextModelAvailability { get }
    /// How many tokens fit in one request: instructions, prompt and answer together.
    var contextTokens: Int { get }
    func prewarm()
    /// Streams the answer; each element is the whole answer so far. Throws `WriterError`.
    func stream(instructions: String, prompt: String) -> AsyncThrowingStream<String, Error>
}

enum TextModels {
    /// Apple's on-device model, or nil before macOS 26.
    @MainActor static func system() -> (any TextModel)? {
        if #available(macOS 26, iOS 26, *) { return FoundationModelsTextModel() }
        return nil
    }
}

/// Turns a long text into translated text, one piece at a time.
@MainActor
protocol TextTranslator {
    func translate(_ text: String) async throws -> String
}
