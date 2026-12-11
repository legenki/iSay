import Foundation

/// What the speech writer can do to a passage.
enum WriterAction: Hashable {
    case rewriteForListening
    case fitToTime(seconds: Int)
    case spellOut
    case translate(to: String)   // language code: "en", "es" or "it"

    /// The languages the writer understands, in menu order.
    static let languages = ["en", "es", "it"]

    static func languageName(_ code: String) -> String {
        Locale(identifier: "en_US").localizedString(forLanguageCode: code) ?? code
    }

    var title: String {
        switch self {
        case .rewriteForListening: "Rewrite for Listening"
        case .fitToTime: "Fit to Time"
        case .spellOut: "Spell Out for Voice"
        case .translate(let code): "Translate to \(Self.languageName(code))"
        }
    }
}

/// What went wrong, in words for the preview sheet.
enum WriterError: Error, Equatable {
    case declined
    case unsupportedLanguage
    case contextOverflow          // internal: the writer splits the passage and tries again
    case tooLong
    case busy
    case repeating
    case unavailable(String)
    case alreadyInLanguage(String)
    case failed(String)

    var message: String {
        switch self {
        case .declined: "The model declined to rewrite this text."
        case .unsupportedLanguage: "Speech Writer supports English, Spanish and Italian."
        case .contextOverflow, .tooLong: "This passage is too long to process."
        case .busy: "Apple Intelligence is busy. Try again in a moment."
        case .repeating: "The model got stuck repeating itself. Try Again usually helps."
        case .unavailable(let reason): reason
        case .alreadyInLanguage(let name): "The text is already in \(name)."
        case .failed(let message): message
        }
    }
}
