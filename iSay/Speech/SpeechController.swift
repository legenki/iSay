import AVFoundation
import Observation

@MainActor
@Observable
final class SpeechController: NSObject {
    enum State: Equatable { case idle, speaking, paused }

    /// Every installed voice.
    private(set) var allVoices: [VoiceInfo] = []

    /// Locales (BCP-47, e.g. "en-US") whose voices the app shows. Empty means all.
    var enabledLanguages: Set<String> = [] {
        didSet {
            defaults.set(enabledLanguages.sorted(), forKey: "enabledLanguages")
            keepSelectionVisible()
        }
    }

    /// Voices of the enabled languages.
    var voices: [VoiceInfo] {
        enabledLanguages.isEmpty ? allVoices : allVoices.filter { enabledLanguages.contains($0.language) }
    }

    /// Every installed locale with its display name and number of voices, sorted by name.
    var installedLanguages: [(id: String, name: String, count: Int)] {
        Dictionary(grouping: allVoices, by: \.language)
            .map { (id: $0.key, name: $0.value[0].languageName, count: $0.value.count) }
            .sorted { $0.name < $1.name }
    }
    private(set) var state: State = .idle
    /// Range of the word being spoken, in the coordinates of `spokenText`.
    private(set) var spokenRange: NSRange?
    /// The text being spoken right now (frozen copy, so edits can't break highlighting).
    private(set) var spokenText: String = ""
    private(set) var isExporting = false
    var lastError: AppError?

    var selectedVoiceID: String? {
        didSet { defaults.set(selectedVoiceID, forKey: "voiceID") }
    }
    var wpm: Double = SpeechRate.defaultWPM {
        didSet {
            defaults.set(wpm, forKey: "wpm")
            if state == .speaking, abs(oldValue - wpm) >= 1 { restartFromCurrentWord() }
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var offset = 0           // where the current utterance starts inside spokenText
    @ObservationIgnored private var currentUtterance: AVSpeechUtterance?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
        synthesizer.delegate = self
        let saved = defaults.double(forKey: "wpm")
        wpm = saved > 0 ? min(max(saved, SpeechRate.minWPM), SpeechRate.maxWPM) : SpeechRate.defaultWPM
        enabledLanguages = Set(defaults.stringArray(forKey: "enabledLanguages") ?? [])
        reloadVoices()
        let savedVoice = defaults.string(forKey: "voiceID")
        selectedVoiceID = voices.first(where: { $0.id == savedVoice })?.id ?? defaultVoiceID()
        keepSelectionVisible()
    }

    var selectedVoice: VoiceInfo? { allVoices.first { $0.id == selectedVoiceID } }

    /// If the selected voice's language was turned off, switch to a voice that is shown.
    private func keepSelectionVisible() {
        guard !allVoices.isEmpty, !voices.contains(where: { $0.id == selectedVoiceID }) else { return }
        stop()
        selectedVoiceID = defaultVoiceID()
    }

    var progress: Double {
        guard let r = spokenRange, !spokenText.isEmpty else { return state == .idle ? 0 : 0 }
        return Double(r.location + r.length) / Double((spokenText as NSString).length)
    }

    func reloadVoices() {
        allVoices = VoiceInfo.installed()
    }

    private func defaultVoiceID() -> String? {
        let lang = AVSpeechSynthesisVoice.currentLanguageCode()
        if let id = AVSpeechSynthesisVoice(language: lang)?.identifier, voices.contains(where: { $0.id == id }) {
            return id
        }
        // Prefer a better-quality voice among the shown ones.
        return voices.max(by: { $0.quality.rawValue < $1.quality.rawValue })?.id ?? voices.first?.id
    }

    // MARK: Playback

    func speak(_ text: String, from location: Int = 0) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        stop()
        spokenText = text
        start(at: max(0, location))
    }

    /// Plays a short sample in the given voice.
    func preview(_ voice: VoiceInfo) {
        selectedVoiceID = voice.id
        speak(Self.sample(for: voice))
    }

    func togglePause() {
        switch state {
        case .speaking: synthesizer.pauseSpeaking(at: .word); state = .paused
        case .paused: synthesizer.continueSpeaking(); state = .speaking
        case .idle: break
        }
    }

    func stop() {
        currentUtterance = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        state = .idle
        spokenRange = nil
    }

    private func start(at location: Int) {
        let ns = spokenText as NSString
        guard location < ns.length else { finish(); return }
        offset = location
        let utterance = makeUtterance(ns.substring(from: location))
        currentUtterance = utterance
        state = .speaking
        synthesizer.speak(utterance)
    }

    private func restartFromCurrentWord() {
        let resumeAt = spokenRange?.location ?? offset
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        start(at: resumeAt)
    }

    private func finish() {
        currentUtterance = nil
        state = .idle
        spokenRange = nil
    }

    func makeUtterance(_ text: String) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: text)
        if let id = selectedVoiceID { u.voice = AVSpeechSynthesisVoice(identifier: id) }
        u.rate = SpeechRate.utteranceRate(forWPM: wpm)
        return u
    }

    // MARK: Export

    func export(_ text: String, format: ExportFormat, to url: URL) async {
        isExporting = true
        defer { isExporting = false }
        do {
            try await AudioExporter().export(makeUtterance(text), format: format, to: url)
        } catch {
            lastError = AppError(title: "Couldn’t Export Audio", message: error.localizedDescription)
        }
    }

    static func sample(for voice: VoiceInfo) -> String {
        switch voice.languageCode {
        case "ru": "Привет! Меня зовут \(voice.name). Я прочитаю любой ваш текст."
        case "de": "Hallo! Ich heiße \(voice.name). Ich lese jeden Text für Sie vor."
        case "fr": "Bonjour ! Je m’appelle \(voice.name). Je peux lire n’importe quel texte."
        case "es": "¡Hola! Me llamo \(voice.name). Puedo leer cualquier texto."
        case "it": "Ciao! Mi chiamo \(voice.name). Posso leggere qualsiasi testo."
        case "ja": "こんにちは、\(voice.name)です。どんな文章でも読み上げます。"
        case "zh": "你好，我是\(voice.name)。我可以朗读任何文字。"
        default: "Hello! My name is \(voice.name). I can read any text for you."
        }
    }
}

extension SpeechController: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let current = self.currentUtterance, ObjectIdentifier(current) == id else { return }
                self.spokenRange = NSRange(location: characterRange.location + self.offset, length: characterRange.length)
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let current = self.currentUtterance, ObjectIdentifier(current) == id else { return }
                self.finish()
            }
        }
    }
}
