import SwiftUI

/// The teleprompter, shown in the main window in place of the editor. Only the script and one
/// quiet line under it; everything else is a key or the Teleprompter menu.
struct PrompterView: View {
    @Environment(PrompterController.self) private var prompter
    @FocusState private var focused: Bool
    /// The pointer moved a moment ago: show the way out.
    @State private var pointerActive = false
    @State private var hideTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if os(iOS)
    /// Where the script was when a finger took it, and whether it was running.
    @State private var drag: (start: CGFloat, wasRunning: Bool)?
    #endif

    /// Where the reading line sits, as a fraction of the window height.
    private let bandFraction: CGFloat = 0.32
    private var statusHeight: CGFloat {
        #if os(iOS)
        if showsControls { return 84 + PadPrompterControls.height }
        #endif
        return 84
    }

    #if os(iOS)
    private var showsControls: Bool { prompter.phase != .running && drag == nil }
    #endif

    var body: some View {
        @Bindable var prompter = prompter
        let colors = prompter.colors
        GeometryReader { geo in
            let width = max(200, min(geo.size.width - (geo.size.width < 700 ? 64 : 192), prompter.fontSize * 24))
            ZStack(alignment: .top) {
                colors.background

                script(width: width, bandY: geo.size.height * bandFraction, colors: colors)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .clipped()
                    .mask { lineMask(bandY: geo.size.height * bandFraction) }
                    .mask { edgeMask(height: geo.size.height) }

                if case .countdown(let n) = prompter.phase { countdown(n, colors: colors) }

                #if os(macOS)
                PrompterStatus(showsExit: pointerActive || prompter.phase != .running)
                    .frame(width: width, height: 24)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 32)
                #else
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { prompter.togglePause() }
                    .gesture(scrolling)
                    .accessibilityHidden(true)
                PadPrompterControls(showsAll: showsControls)
                    .frame(width: max(width, min(geo.size.width - 48, 460)))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 32)
                #endif
            }
        }
        .foregroundStyle(colors.foreground)
        .environment(\.colorScheme, colors.scheme)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(action: handleKey)
        .onContinuousHover { _ in pointerMoved() }
        .onAppear {
            focused = true
            if prompter.text.isEmpty { prompter.dismiss(); return }
            prompter.begin()
            pointerMoved()
        }
        .onDisappear { hideTask?.cancel(); prompter.close() }
        .animation(.easeInOut(duration: 0.25), value: pointerActive)
        .animation(.easeInOut(duration: 0.25), value: prompter.phase)
        .sheet(isPresented: $prompter.showsRemote) {
            VStack(spacing: 0) {
                RemotePopover()
                Button { prompter.showsRemote = false } label: { Text("Done").touchTarget() }
                    .keyboardShortcut(.defaultAction)
                    .padding(.bottom, 20)
            }
            .environment(\.colorScheme, .light)
            #if os(iOS)
            .tint(Paper.outline)
            .presentationDetents([.height(480)])
            .presentationBackground(Paper.sheet)
            #endif
        }
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
    }

    #if os(iOS)
    /// The script follows the finger and goes on from there if it was running.
    private var scrolling: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if drag == nil {
                    drag = (prompter.offset + value.translation.height, prompter.phase == .running)
                    if prompter.phase == .running { prompter.pause() }
                }
                if let drag { prompter.scroll(to: drag.start - value.translation.height) }
            }
            .onEnded { _ in
                if drag?.wasRunning == true, prompter.phase == .paused { prompter.togglePause() }
                drag = nil
            }
    }
    #endif

    // MARK: Pieces

    private func script(width: CGFloat, bandY: CGFloat, colors: PrompterColors) -> some View {
        PrompterTextView(text: prompter.text,
                         fontSize: prompter.fontSize,
                         monoFont: prompter.monoFont,
                         color: PlatformColor(colors.foreground),
                         width: width,
                         layout: prompter.layout,
                         position: scrolledTo,
                         onHeight: { prompter.contentHeight = $0 })
            .padding(.bottom, 400)
            .scaleEffect(x: prompter.mirror ? -1 : 1, y: 1)
            .frame(maxWidth: .infinity)
            .offset(y: bandY - prompter.offset)
    }

    /// On the iPad, in steps: the text view only has to know roughly which part to draw.
    private var scrolledTo: CGFloat {
        #if os(macOS)
        0
        #else
        (prompter.offset / 300).rounded(.down) * 300
        #endif
    }

    /// Full strength on the line to read, fainter on the lines before and after it.
    private func lineMask(bandY: CGFloat) -> some View {
        let offset = prompter.offset
        let focus = prompter.focusBand
        let lines = prompter.contentHeight > 0 ? prompter.layout.lines : []
        return Canvas { context, size in
            guard focus, !lines.isEmpty else {
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                return
            }
            for line in lines {
                let y = bandY - offset + line.top
                guard y < size.height, y + line.height > 0 else { continue }
                let opacity = PrompterLayout.emphasis(of: line, at: offset, past: 0.3, next: 0.6)
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: line.height)),
                             with: .color(.black.opacity(opacity)))
            }
        }
    }

    /// The script is gone under the window buttons and the status line.
    private func edgeMask(height: CGFloat) -> some View {
        let end = height - statusHeight
        func stop(_ opacity: Double, _ y: CGFloat) -> Gradient.Stop {
            .init(color: .black.opacity(opacity), location: min(max(y / max(height, 1), 0), 1))
        }
        return LinearGradient(stops: [stop(0, 0), stop(0, 36), stop(1, 64), stop(1, end - 56), stop(0, end), stop(0, height)],
                              startPoint: .top, endPoint: .bottom)
    }

    private func countdown(_ n: Int, colors: PrompterColors) -> some View {
        ZStack {
            colors.background.opacity(0.85)
            Text("\(n)")
                .font(.mono(220, .bold))
                .contentTransition(.numericText(countsDown: true))
                .id(n)
                .transition(reduceMotion ? .opacity : .scale(scale: 1.4).combined(with: .opacity))
        }
        .allowsHitTesting(false)
    }

    // MARK: Behaviour

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .space: prompter.togglePause()
        case .rightArrow: prompter.faster()
        case .leftArrow: prompter.slower()
        case .upArrow: press.modifiers.contains(.shift) ? prompter.jump(lines: -3) : prompter.bigger()
        case .downArrow: press.modifiers.contains(.shift) ? prompter.jump(lines: 3) : prompter.smaller()
        case .escape: prompter.dismiss()
        default:
            switch press.characters.lowercased() {
            case "m", "ь": prompter.mirror.toggle()
            case "f", "а": prompter.focusBand.toggle()
            case "r", "к": prompter.restart()
            case "t", "е": cycleTheme()
            default: return .ignored
            }
        }
        return .handled
    }

    private func cycleTheme() {
        let all = PrompterTheme.allCases
        prompter.theme = all[(all.firstIndex(of: prompter.theme)! + 1) % all.count]
    }

    private func pointerMoved() {
        pointerActive = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { pointerActive = false }
        }
    }
}

/// Pause, the pixel progress and the time left; the pace flashes when it changes.
struct PrompterStatus: View {
    @Environment(PrompterController.self) private var prompter
    let showsExit: Bool
    @State private var paceShown = false
    @State private var paceTask: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 20) {
            Button { prompter.togglePause() } label: {
                Image(systemName: symbol).font(.system(size: 16, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .touchTarget()
            }
            .help("\(actionTitle) (Space)")
            .accessibilityLabel(actionTitle)

            PixelProgress(value: prompter.phase == .finished ? 1 : prompter.progress)

            Text(paceShown ? "\(Int(prompter.wpm)) wpm" : "\(TextStats.format(prompter.remaining)) left")
                .monospacedDigit().fixedSize()

            if showsExit {
                Button { prompter.dismiss() } label: { Text(Self.exitTitle).touchTarget() }
                    .fixedSize()
                    .help("Back to the draft (Esc)")
                    .accessibilityLabel("Exit")
                    .transition(.opacity)
            }
        }
        .buttonStyle(.plain)
        .font(.mono(14))
        .onChange(of: prompter.wpm) {
            paceShown = true
            paceTask?.cancel()
            paceTask = Task {
                try? await Task.sleep(for: .seconds(1.2))
                if !Task.isCancelled { paceShown = false }
            }
        }
    }

    #if os(macOS)
    private static let exitTitle = "Esc"
    #else
    private static let exitTitle = "Done"
    #endif

    private var symbol: String {
        switch prompter.phase {
        case .running, .countdown: "pause.fill"
        case .finished: "arrow.counterclockwise"
        default: "play.fill"
        }
    }

    private var actionTitle: String {
        switch prompter.phase {
        case .running: "Pause"
        case .countdown: "Skip Countdown"
        case .finished: "Start Over"
        default: "Resume"
        }
    }
}

/// Progress as a row of pixels in the surrounding text color.
struct PixelProgress: View {
    let value: Double
    private let pixel: CGFloat = 12, gap: CGFloat = 4

    var body: some View {
        Canvas { context, size in
            let count = max(1, Int((size.width + gap) / (pixel + gap)))
            let filled = Int((Double(count) * min(max(value, 0), 1)).rounded())
            for i in 0..<count {
                let rect = CGRect(x: CGFloat(i) * (pixel + gap), y: 0, width: pixel, height: pixel)
                context.fill(Path(rect), with: .style(.foreground.opacity(i < filled ? 1 : 0.18)))
            }
        }
        .frame(height: pixel)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}
