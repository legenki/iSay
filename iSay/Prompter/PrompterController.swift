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
    var offset: CGFloat = 0 { didSet { layout.position = offset } }

    /// Height of the laid-out text. When it changes (font size, window size) the same words stay
    /// at the reading line; without a layout to ask, the position is kept proportionally.
    var contentHeight: CGFloat = 0 {
        didSet {
            let moved = layout.takeMovedPosition()
            guard oldValue > 0, contentHeight > 0 else { return }
            if let moved { offset = moved } else if oldValue != contentHeight { offset *= contentHeight / oldValue }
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
    /// The draft's title and mascot (PNG frames), for the phone.
    private(set) var title = ""
    private(set) var mascot: [Data] = []
    var colors: PrompterColors { theme.colors(tile: tile) }
    /// The phone remote's QR code is on screen.
    var showsRemote = false {
        didSet {
            guard showsRemote else { return }
            holdForPairing()
            if remoteURL == nil { startRemote() }
        }
    }
    /// Show the script in SF Mono, like the rest of the app; off gives the proportional system font.
    var monoFont = true { didSet { save("prompter.monoFont", monoFont) } }

    /// Positions of the lines in the laid-out text; set by the view.
    @ObservationIgnored let layout = PrompterLayout()

    let remote = RemoteServer()
    private(set) var remoteURL: URL?
    var remoteError: String?
    /// False while macOS keeps phones from reaching iSay.
    private(set) var remoteAllowed = true

    @ObservationIgnored private let defaults: UserDefaults
    #if os(macOS)
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var awake: NSObjectProtocol?
    #else
    @ObservationIgnored private var link: DisplayLink?
    #endif
    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var isSuspended = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let v = defaults.object(forKey: "prompter.wpm") as? Double { wpm = v.clamped(to: Self.wpmRange) }
        if let v = defaults.object(forKey: "prompter.fontSize") as? Double { fontSize = v.clamped(to: Self.fontRange) }
        mirror = defaults.bool(forKey: "prompter.mirror")
        focusBand = defaults.object(forKey: "prompter.focusBand") as? Bool ?? true
        countdownEnabled = defaults.object(forKey: "prompter.countdown") as? Bool ?? true
        monoFont = defaults.object(forKey: "prompter.monoFont") as? Bool ?? true
        theme = PrompterTheme(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .draft
        remote.onAccess = { [weak self] in self?.remoteAllowed = $0 }
        remote.onCommand = { [weak self] in self?.handle($0) }
        remote.state = { [weak self] in self?.remoteState ?? RemoteState(title: "", color: "", mascot: [], phase: "idle", left: 0, progress: 0, wpm: 0, size: 0, mirror: false) }
        // The phone is connected: the code has done its job and would only cover the script.
        remote.onOpen = { [weak self] in self?.showsRemote = false }
    }

    // MARK: Derived values

    /// Scrolling speed that matches the chosen reading pace.
    var pointsPerSecond: CGFloat {
        guard words > 0, contentHeight > 0, wpm > 0 else { return 0 }
        let duration = Double(words) / wpm * 60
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

    var total: TimeInterval { TextStats(text).duration(atWPM: wpm) }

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
    func present(_ text: String, title: String = "", color: UInt32? = nil, mascot: [Data] = []) {
        load(text)
        self.title = title
        self.mascot = mascot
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
        keepDisplayAwake()
        offset = 0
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
        phase = .paused
    }

    func restart() {
        stopTimer()
        begin()
    }

    func close() {
        countdownTask?.cancel()
        stopTimer()
        phase = .idle
        stopRemote()
        letDisplaySleep()
    }

    /// The iPad app leaves the screen: the script stops where it is.
    func suspend() {
        holdForPairing()
        isSuspended = true
    }

    /// Back on the screen. iOS closes the sockets of an app it puts to sleep, so the server starts
    /// again on the same address and the phone's page reconnects by itself.
    func resume() {
        guard isSuspended else { return }
        isSuspended = false
        if remoteURL != nil { startRemote() }
    }

    #if os(macOS)
    private func letDisplaySleep() {
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
    }

    /// Nobody touches the Mac while reading, so without this the display would go to sleep.
    private func keepDisplayAwake() {
        guard awake == nil else { return }
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled],
                                                      reason: "The teleprompter is on screen")
    }
    #else
    private func letDisplaySleep() { UIApplication.shared.isIdleTimerDisabled = false }
    private func keepDisplayAwake() { UIApplication.shared.isIdleTimerDisabled = true }
    #endif

    /// The script waits while the phone is being connected.
    private func holdForPairing() {
        switch phase {
        case .running: pause()
        case .countdown:
            countdownTask?.cancel()
            phase = .idle   // Play counts down again
        default: break
        }
    }

    func faster() { wpm = (wpm + 10).clamped(to: Self.wpmRange) }
    func slower() { wpm = (wpm - 10).clamped(to: Self.wpmRange) }
    func bigger() { fontSize = (fontSize + 6).clamped(to: Self.fontRange) }
    func smaller() { fontSize = (fontSize - 6).clamped(to: Self.fontRange) }

    /// Moves by a few lines; negative goes back.
    func jump(lines: Int) {
        let lineHeight = fontSize * 1.35
        offset = min(max(0, offset + CGFloat(lines) * lineHeight), contentHeight)
        if phase == .finished && offset < contentHeight { phase = .paused }
    }

    /// Follows a finger dragging the text.
    func scroll(to position: CGFloat) {
        offset = min(max(0, position), contentHeight)
        if phase == .finished && offset < contentHeight { phase = .paused }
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
                if url == nil { self?.remoteError = "Couldn’t start the remote. Make sure your \(Device.name) is connected to Wi-Fi." }
            }
        }
    }

    var remoteState: RemoteState {
        let name = switch phase {
        case .idle: "idle"
        case .countdown: "countdown"
        case .running: "running"
        case .paused: "paused"
        case .finished: "finished"
        }
        return RemoteState(title: title, color: String(format: "#%06X", tile), mascot: mascot.map { $0.base64EncodedString() },
                           phase: name, left: Int(remaining.rounded()), progress: progress,
                           wpm: Int(wpm), size: Int(fontSize), mirror: mirror)
    }

    func stopRemote() {
        remote.stop()
        remoteURL = nil
    }

    // MARK: Private

    private func runCountdown() {
        countdownTask?.cancel()
        stopTimer()
        phase = .countdown(3)   // at once, so the phone's answer to Restart already says so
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
        if phase == .finished || offset >= contentHeight { offset = 0 }
        phase = .running
        lastTick = Date()
        stopTimer()
        #if os(macOS)
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        #else
        // In step with the screen, up to 120 times a second.
        link = DisplayLink { [weak self] in self?.tick() }
        #endif
    }

    func tick(now: Date = Date()) {
        guard phase == .running else { return }
        let dt = now.timeIntervalSince(lastTick ?? now)
        lastTick = now
        offset += pointsPerSecond * dt
        if contentHeight > 0, offset >= contentHeight {
            offset = contentHeight
            stopTimer()
            phase = .finished
        }
    }

    private func stopTimer() {
        #if os(macOS)
        timer?.invalidate()
        timer = nil
        #else
        link?.stop()
        link = nil
        #endif
    }

    private func save(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
    }
}

#if os(iOS)
/// Calls back before every frame until stopped.
@MainActor
private final class DisplayLink: NSObject {
    private var link: CADisplayLink?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() { link?.invalidate() }

    @objc private func step() { action() }
}
#endif

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
