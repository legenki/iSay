import Foundation
import NaturalLanguage

enum WriterLanguage {
    /// The text's language code ("en", "es", ...) when the recognizer is fairly sure, else nil.
    static func detect(_ text: String) -> String? {
        let r = NLLanguageRecognizer()
        r.processString(text)
        guard let (lang, p) = r.languageHypotheses(withMaximum: 1).first, p >= 0.8 else { return nil }
        return String(lang.rawValue.prefix(2))
    }
}
