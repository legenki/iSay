import AVFoundation

struct VoiceInfo: Identifiable, Hashable {
    let id: String          // AVSpeechSynthesisVoice.identifier
    /// Name shown in the app.
    let name: String
    /// Name the system uses (what `say -v` expects).
    let systemName: String
    let language: String    // BCP-47, e.g. "ru-RU"
    let gender: AVSpeechSynthesisVoiceGender
    let quality: AVSpeechSynthesisVoiceQuality

    init(_ voice: AVSpeechSynthesisVoice) {
        id = voice.identifier
        systemName = voice.name
        name = Self.displayName(identifier: voice.identifier, systemName: voice.name)
        language = voice.language
        gender = voice.gender
        quality = voice.quality
    }

    init(id: String, name: String, language: String,
         gender: AVSpeechSynthesisVoiceGender = .unspecified,
         quality: AVSpeechSynthesisVoiceQuality = .default) {
        self.id = id; self.name = name; self.systemName = name; self.language = language
        self.gender = gender; self.quality = quality
    }

    var languageCode: String { String(language.prefix(while: { $0 != "-" && $0 != "_" })) }

    /// e.g. "English (US)": the language plus a short region name.
    var languageName: String {
        let parts = language.split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
        guard parts.count >= 2 else { return languageFamilyName }
        let region = Self.shortRegions[parts[1]]
            ?? Locale.ui.localizedString(forRegionCode: parts[1]) ?? parts[1]
        return "\(languageFamilyName) (\(region))"
    }

    private static let shortRegions = ["US": "US", "GB": "UK", "AE": "UAE"]

    var languageFamilyName: String {
        Locale.ui.localizedString(forLanguageCode: languageCode)?.capitalized(with: .ui) ?? languageCode
    }

    var genderLabel: String {
        switch gender {
        case .female: "Female"
        case .male: "Male"
        default: "Neutral"
        }
    }

    var qualityLabel: String {
        switch quality {
        case .premium: "Premium"
        case .enhanced: "Enhanced"
        default: "Default"
        }
    }

    var initial: String { String(name.prefix(1)).uppercased() }

    /// All installed voices except novelty ones (Bells, Bubbles, Zarvox…), sorted by language then name.
    static func installed() -> [VoiceInfo] {
        unique(AVSpeechSynthesisVoice.speechVoices()
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) }
            .map(VoiceInfo.init))
            .sorted { ($0.languageName, $0.name) < ($1.languageName, $1.name) }
    }

    /// macOS often installs one voice in two sizes (compact and super-compact) under the same name.
    /// Keeps one voice per name and language: the best quality, then the larger size.
    static func unique(_ voices: [VoiceInfo]) -> [VoiceInfo] {
        Dictionary(grouping: voices, by: { "\($0.language)|\($0.name)" })
            .values
            .compactMap { $0.max(by: { $0.rank < $1.rank }) }
    }

    private var rank: (Int, Int) {
        (quality.rawValue, id.contains("super-compact") ? 0 : 1)
    }

    /// Siri and neural voices come with names like “Voce 2”; show the real name where the identifier has it.
    static func displayName(identifier: String, systemName: String) -> String {
        if let r = identifier.range(of: "neural_") {
            let rest = identifier[r.upperBound...]
            if let name = rest.split(separator: "_").first, name.first?.isUppercase == true {
                return String(name)
            }
        }
        if identifier.contains(".siri.") {
            let last = identifier.split(separator: ".").last.map(String.init) ?? ""
            if last.first?.isUppercase == true, last.allSatisfy(\.isLetter) {
                return "\(last) (Siri)"
            }
            let number = systemName.reversed().prefix(while: \.isNumber).reversed()
            return number.isEmpty ? "Siri" : "Siri \(String(number))"
        }
        return systemName
    }
}

extension Locale {
    /// The interface is in English, so language names are shown in English too.
    static let ui = Locale(identifier: "en_US")
}
