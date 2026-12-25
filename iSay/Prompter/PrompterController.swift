import SwiftUI
import Observation

/// Drives the teleprompter: countdown, smooth scrolling at a words-per-minute pace and settings.
@MainActor
@Observable
final class PrompterController {
    enum Phase: Equatable { case idle, countdown(Int), running, paused, finished }

    static let wpmRange: ClosedRange<Double> = 60...300
    static let fontRange: ClosedRange<Double> = 28...140

    private(set) var phase: Phase = .idle
    private(set) var text = ""
    /// The prompter is showing in the main window, in place of the editor.
    private(set) var isPresented = false
    private(set) var words = 0
    /// How far the text has scrolled, in points.
    var offset: CGFloat = 0

    /// Height of the laid-out text. When it changes (font size, window size) the position stays on the
    /// spoken word's line, or is kept proportionally when nothing is being spoken.
    var contentHeight: CGFloat = 0 {
        didSet {
            guard oldValue > 0, contentHeight > 0, oldValue != contentHeight else { return }
            if let range = spokenRange, let y = layout.y(for: range) {
                target = y
                offset = y   // also while paused, when no tick would glide there
            } else {
                offset *= contentHeight / oldValue
            }
        }
    }

    var wpm: Double = 140 { didSet { save("prompter.wpm", wpm) } }
    var fontSize: Double = 56 { didSet { save("prompter.fontSize", fontSize) } }
    var mirror = false { didSet { save("prompter.mirror", mirror) } }
    var focusBand = true { didSet { save("prompter.focusBand", focusBand) } }
    var countdownEnabled = true { didSet { save("prompter.countdown", countdownEnabled) } }
    var theme: PrompterTheme = .draft { didSet { save(Self.themeKey, theme.rawValue) } }
    /// Not the old "prompter.theme": the draft's color became the default look for everyone.
    private static let themeKey = "prompter.stageTheme"
    /// The color of the draft being shown (0xRRGGBB).
    private(set) var tile: UInt32 = 0x9BBCB9
    var colors: PrompterColors { theme.colors(tile: tile) }
    /// The phone remote's QR code is on screen.
    var showsRemote = false { didSet { if showsRemote && remoteURL == nil { startRemote() } } }
    /// Show the script in SF Mono, like the rest of the app; off gives the proportional system font.
    var monoFont = true { didSet { save("prompter.monoFont", monoFont) } }
    /// Read the text aloud with the selected voice and scroll along with the spoken words.
    var voiceMode = false { didSet { save("prompter.voice", voiceMode) } }

    /// Speech engine used in voice mode (shared with the Voices screen).
    @ObservationIgnored let speech: SpeechController?
    /// Positions of words in the laid-out text; set by the view.
    @ObservationIgnored let layout = PrompterLayout()
    /// Where the scroll is heading in voice mode (top of the spoken line).
    @ObservationIgnored private var target: CGFloat = 0

    let remote = RemoteServer()
    private(set) var remoteURL: URL?
    var remoteError: String?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?

    init(speech: SpeechController? = nil, defaults: UserDefaults = .standard) {
        self.speech = speech
        self.defaults = defaults
        voiceMode = speech != nil && defaults.bool(forKey: "prompter.voice")
        if let v = defaults.object(forKey: "prompter.wpm") as? Double { wpm = v.clamped(to: Self.wpmRange) }
        if let v = defaults.object(forKey: "prompter.fontSize") as? Double { fontSize = v.clamped(to: Self.fontRange) }
        mirror = defaults.bool(forKey: "prompter.mirror")
        focusBand = defaults.object(forKey: "prompter.focusBand") as? Bool ?? true
        countdownEnabled = defaults.object(forKey: "prompter.countdown") as? Bool ?? true
        monoFont = defaults.object(forKey: "prompter.monoFont") as? Bool ?? true
        theme = PrompterTheme(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .draft
        remote.onCommand = { [weak self] command in
            Task { @MainActor in self?.handle(command) }
        }
    }

    // MARK: Derived values

    /// Scrolling speed that matches the chosen reading pace.
    /// True while the voice is driving the scroll.
    var isVoiced: Bool { voiceMode && speech != nil }

    /// Pace shown and changed by the controls: the voice's pace in voice mode.
    var effectiveWPM: Double { isVoiced ? speech!.wpm : wpm }

    /// Range of the word being spoken in `text`, for highlighting.
    var spokenRange: NSRange? {
        guard isVoiced, let speech, speech.state != .idle, speech.spokenText == text else { return nil }
        return speech.spokenRange
    }

    var pointsPerSecond: CGFloat {
        guard words > 0, contentHeight > 0, effectiveWPM > 0 else { return 0 }
        let duration = Double(words) / effectiveWPM * 60
        return contentHeight / duration
    }

    var progress: Double {
        guard contentHeight > 0 else { return 0 }
        return min(1, max(0, offset / contentHeight))
    }

    var remaining: TimeInterval {
        let pps = pointsPerSecond
        guard pps > 0 else { return 0 }
        return max(0, (contentHeight - offset) / pps)
    }

    var total: TimeInterval { TextStats(text).duration(atWPM: effectiveWPM) }

    // MARK: Control

    func load(_ text: String) {
        stopTimer()
        countdownTask?.cancel()
        self.text = text
        words = TextStats(text).words
        offset = 0
        phase = .idle
    }

    /// Shows the prompter in the main window with this script.
    func present(_ text: String, color: UInt32? = nil) {
        load(text)
        if let color { tile = color }
        isPresented = true
    }

    /// Stops and returns to the editor.
    func dismiss() {
        close()
        showsRemote = false
        isPresented = false
    }

    func begin() {
        speech?.stop()
        offset = 0
        target = 0
        if countdownEnabled { runCountdown() } else { run() }
    }

    func togglePause() {
        switch phase {
        case .running: pause()
        case .idle: begin()
        case .paused: run()
        case .finished: begin()
        case .countdown: countdownTask?.cancel(); run()
        }
    }

    func pause() {
        countdownTask?.cancel()
        stopTimer()
        if isVoiced, speech?.state == .speaking { speech?.togglePause() }
        phase = .paused
    }

    func restart() {
        stopTimer()
        begin()
    }

    func close() {
        countdownTask?.cancel()
        stopTimer()
        if isVoiced { speech?.stop() }
        phase = .idle
        stopRemote()
    }

    func faster() { changePace(by: 10) }
    func slower() { changePace(by: -10) }

    private func changePace(by delta: Double) {
        if isVoiced, let speech {
            speech.wpm = (speech.wpm + delta).clamped(to: SpeechRate.minWPM...SpeechRate.maxWPM)
            wpm = speech.wpm.clamped(to: Self.wpmRange)   // remembered for the next start
        } else {
            wpm = (wpm + delta).clamped(to: Self.wpmRange)
        }
    }
    func bigger() { fontSize = (fontSize + 6).clamped(to: Self.fontRange) }
    func smaller() { fontSize = (fontSize - 6).clamped(to: Self.fontRange) }

    /// Moves by a few lines; negative goes back.
    func jump(lines: Int) {
        let lineHeight = fontSize * 1.35
        offset = min(max(0, offset + CGFloat(lines) * lineHeight), contentHeight)
        target = offset
        if phase == .finished && offset < contentHeight { phase = .paused }
        // In voice mode the voice continues from the line now in the focus band.
        // While paused the voice is stopped instead, so resuming starts from the new place.
        if isVoiced, let speech {
            if phase == .running, let index = layout.characterIndex(atY: offset) {
                speech.speak(text, from: index)
            } else {
                speech.stop()
            }
        }
    }

    func handle(_ command: String) {
        switch command {
        case "toggle": togglePause()
        case "faster": faster()
        case "slower": slower()
        case "bigger": bigger()
        case "smaller": smaller()
        case "back": jump(lines: -3)
        case "forward": jump(lines: 3)
        case "restart": restart()
        case "mirror": mirror.toggle()
        default: break
        }
    }

    // MARK: Remote

    func startRemote() {
        remoteError = nil
        remote.start { [weak self] url in
            Task { @MainActor in
                self?.remoteURL = url
                if url == nil { self?.remoteError = "Couldn’t start the remote. Make sure your Mac is connected to Wi-Fi." }
            }
        }
    }

    func stopRemote() {
        remote.stop()
        remoteURL = nil
    }

    // MARK: Private

    private func runCountdown() {
        countdownTask?.cancel()
        stopTimer()
        countdownTask = Task { [weak self] in
            for n in stride(from: 3, through: 1, by: -1) {
                self?.phase = .countdown(n)
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            self?.run()
        }
    }

    private func run() {
        if phase == .finished || offset >= contentHeight { offset = 0; target = 0 }
        if isVoiced, let speech {
            if speech.state == .paused && speech.spokenText == text {
                speech.togglePause()
            } else {
                speech.wpm = wpm.clamped(to: SpeechRate.minWPM...SpeechRate.maxWPM)
                speech.speak(text, from: layout.characterIndex(atY: offset) ?? 0)
            }
        }
        phase = .running
        lastTick = Date()
        stopTimer()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func tick(now: Date = Date()) {
        guard phase == .running else { return }
        let dt = now.timeIntervalSince(lastTick ?? now)
        lastTick = now
        if isVoiced, let speech {
            // Follow the spoken word: glide towards the top of its line.
            if let range = spokenRange, let y = layout.y(for: range) { target = y }
            offset += (target - offset) * CGFloat(min(1, dt * 6))
            if speech.state == .idle {
                stopTimer()
                phase = .finished
            }
            return
        }
        offset += pointsPerSecond * dt
        if contentHeight > 0, offset >= contentHeight {
            offset = contentHeight
            stopTimer()
            phase = .finished
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func save(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
