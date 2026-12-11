import SwiftUI

/// Full-screen teleprompter window.
struct PrompterView: View {
    @Environment(PrompterController.self) private var prompter
    @Environment(\.dismissWindow) private var dismissWindow
    @FocusState private var focused: Bool
    @State private var hudVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var showRemote = false
    @State private var window: NSWindow?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the reading line sits, as a fraction of the window height.
    private let bandFraction: CGFloat = 0.32

    var body: some View {
        GeometryReader { geo in
            let bandY = geo.size.height * bandFraction
            ZStack(alignment: .top) {
                prompter.theme.background.ignoresSafeArea()

                scrollingText(width: geo.size.width)
                    .offset(y: bandY - prompter.offset)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .clipped()

                if prompter.focusBand { focusBand(bandY: bandY, height: geo.size.height) }

                if case .countdown(let n) = prompter.phase { countdown(n) }
                if prompter.phase == .finished { finishedBadge }

                VStack {
                    Spacer()
                    if hudVisible || prompter.phase != .running {
                        PrompterHUD(showRemote: $showRemote, exit: exit)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(prompter.theme.colorScheme)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(action: handleKey)
        .onContinuousHover { _ in pokeHUD() }
        .onAppear {
            focused = true
            if prompter.text.isEmpty { dismissWindow(id: "prompter"); return }
            prompter.begin()
            pokeHUD()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("prompter") == true }) {
                    window = w
                    enterFullScreen(w)
                }
            }
        }
        .onDisappear { prompter.close() }
        .animation(.easeInOut(duration: 0.25), value: hudVisible)
        .animation(.easeInOut(duration: 0.25), value: prompter.phase)
    }

    // MARK: Pieces

    private func scrollingText(width: CGFloat) -> some View {
        PrompterTextView(text: prompter.text,
                         fontSize: prompter.fontSize,
                         monoFont: prompter.monoFont,
                         color: NSColor(prompter.theme.foreground),
                         width: max(200, min(width - 160, prompter.fontSize * 24)),
                         highlight: prompter.spokenRange,
                         highlightColor: NSColor(prompter.theme.band.opacity(0.28)),
                         layout: prompter.layout,
                         onHeight: { prompter.contentHeight = $0 })
            .padding(.bottom, 400)
            .scaleEffect(x: prompter.mirror ? -1 : 1, y: 1)
            .frame(maxWidth: .infinity)
    }

    private func focusBand(bandY: CGFloat, height: CGFloat) -> some View {
        let bandHeight = prompter.fontSize * 1.6
        let top = bandY - prompter.fontSize * 0.3
        let bg = prompter.theme.background
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                LinearGradient(colors: [bg.opacity(0.85), bg.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                    .frame(height: max(0, top))
                Color.clear.frame(height: bandHeight)
                LinearGradient(colors: [bg.opacity(0.45), bg.opacity(0.9)], startPoint: .top, endPoint: .bottom)
            }
            Rectangle()
                .fill(prompter.theme.band.opacity(0.10))
                .frame(height: bandHeight)
                .overlay(alignment: .leading) {
                    Image(systemName: prompter.mirror ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill")
                        .font(.mono(22))
                        .foregroundStyle(prompter.theme.band)
                        .padding(.horizontal, 28)
                        .frame(maxWidth: .infinity, alignment: prompter.mirror ? .trailing : .leading)
                }
                .offset(y: top)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }

    private func countdown(_ n: Int) -> some View {
        ZStack {
            prompter.theme.background.opacity(0.75).ignoresSafeArea()
            Text("\(n)")
                .font(.mono(220, .bold))
                .foregroundStyle(prompter.theme.band)
                .contentTransition(.numericText(countsDown: true))
                .id(n)
                .transition(reduceMotion ? .opacity : .scale(scale: 1.4).combined(with: .opacity))
        }
        .allowsHitTesting(false)
    }

    private var finishedBadge: some View {
        VStack {
            Label("End of Text", systemImage: "checkmark.circle")
                .font(.mono(17, .medium))
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 40)
            Spacer()
        }
    }

    // MARK: Behaviour

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        pokeHUD()
        switch press.key {
        case .space: prompter.togglePause()
        case .rightArrow: prompter.faster()
        case .leftArrow: prompter.slower()
        case .upArrow: press.modifiers.contains(.shift) ? prompter.jump(lines: -3) : prompter.bigger()
        case .downArrow: press.modifiers.contains(.shift) ? prompter.jump(lines: 3) : prompter.smaller()
        case .escape: exit()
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

    private func pokeHUD() {
        hudVisible = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled && !showRemote { hudVisible = false }
        }
    }

    private func enterFullScreen(_ window: NSWindow) {
        window.backgroundColor = NSColor(prompter.theme.background)
        window.collectionBehavior.insert(.fullScreenPrimary)
        if !window.styleMask.contains(.fullScreen) {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
            }
        }
    }

    private func exit() {
        prompter.close()
        if let window, window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { dismissWindow(id: "prompter") }
        } else {
            dismissWindow(id: "prompter")
        }
    }
}

/// Bottom control strip in the teleprompter.
struct PrompterHUD: View {
    @Environment(PrompterController.self) private var prompter
    @Environment(SpeechController.self) private var speech
    @Binding var showRemote: Bool
    let exit: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            hudButton("Exit", "xmark", "Esc", action: exit)
            hudButton("Back 3 Lines", "gobackward", "⇧↑") { prompter.jump(lines: -3) }
            hudButton(prompter.phase == .running ? "Pause" : "Resume",
                      prompter.phase == .running ? "pause.fill" : "play.fill", "Space") { prompter.togglePause() }
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 4) {
                MeterBar(value: prompter.progress)
                    .frame(width: 180)
                Text("\(TextStats.format(prompter.remaining)) left")
                    .font(.monoCaption).monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            Divider().frame(height: 24)

            hudButton("Slower", "tortoise", "←") { prompter.slower() }
            Text("\(Int(prompter.effectiveWPM)) wpm").monospacedDigit().lineLimit(1).fixedSize()
            hudButton("Faster", "hare", "→") { prompter.faster() }

            Divider().frame(height: 24)

            hudButton("Smaller", "textformat.size.smaller", "↓") { prompter.smaller() }
            hudButton("Larger", "textformat.size.larger", "↑") { prompter.bigger() }
            Toggle(isOn: Bindable(prompter).mirror) {
                Label("Mirror", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right").labelStyle(.iconOnly)
            }
            .toggleStyle(.button).help("Mirror (M)")
            Toggle(isOn: Bindable(prompter).focusBand) {
                Label("Focus Band", systemImage: "rectangle.center.inset.filled").labelStyle(.iconOnly)
            }
            .toggleStyle(.button).help("Focus Band (F)")
            Menu {
                Picker("Theme", selection: Bindable(prompter).theme) {
                    ForEach(PrompterTheme.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            } label: { Label("Theme", systemImage: "paintpalette").labelStyle(.iconOnly) }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Theme (T)")

            if prompter.isVoiced, let voice = speech.selectedVoice {
                Divider().frame(height: 24)
                HStack(spacing: 6) {
                    PixelAvatarView(voice: voice, size: 32, isSpeaking: speech.state == .speaking)
                    Text(voice.name).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Read by \(voice.name)")
                .help("Read by \(voice.name)")
            }

            Divider().frame(height: 24)

            Button {
                showRemote.toggle()
                if showRemote && prompter.remoteURL == nil { prompter.startRemote() }
            } label: {
                Label("Remote", systemImage: "iphone.radiowaves.left.and.right")
            }
            .popover(isPresented: $showRemote, arrowEdge: .top) { RemotePopover() }
        }
        .buttonStyle(.borderless)
        .font(.mono(17))
        .imageScale(.large)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }

    private func hudButton(_ title: String, _ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).labelStyle(.iconOnly) }
            .help("\(title) (\(key))")
    }
}
