import Foundation

enum VoiceMatcher {
    /// The same character in another language (Eddy → Eddy), else that language's best voice.
    static func voice(for current: VoiceInfo?, language code: String, in voices: [VoiceInfo]) -> VoiceInfo? {
        let candidates = voices.filter { $0.languageCode == code }
        if let current, let same = candidates.first(where: { $0.systemName == current.systemName }) {
            return same
        }
        return candidates.min {
            $0.quality.rawValue != $1.quality.rawValue ? $0.quality.rawValue > $1.quality.rawValue : $0.name < $1.name
        }
    }
}
