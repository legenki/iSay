import SwiftUI

struct AppCommands: Commands {
    @FocusedValue(\.appActions) private var actions
    let speech: SpeechController
    let writer: SpeechWriter
    let prompter: PrompterController

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Draft") { actions?.newDraft() }
                .keyboardShortcut("n")
                .disabled(actions == nil)
            Button("Open Text File…") { actions?.openFile() }
                .keyboardShortcut("o")
                .disabled(actions == nil)
        }
        CommandGroup(after: .saveItem) {
            Divider()
            Button("Export Audio…") { actions?.exportAudio?() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(actions?.exportAudio == nil)
            #if os(macOS)
            Button("Copy say Command") { actions?.copySayCommand?() }
                .disabled(actions?.copySayCommand == nil)
            #endif
            if actions?.mode == .prompter {
                Divider()
                Button("Duplicate Draft") { actions?.duplicateDraft?() }
                    .keyboardShortcut("d")
                    .disabled(actions?.duplicateDraft == nil)
                Button("Delete Draft") { actions?.deleteDraft?() }
                    .disabled(actions?.deleteDraft == nil)
            }
        }
        CommandGroup(after: .textEditing) {
            Menu("Speech Writer") {
                WriterMenuItems(writer: writer, hooks: actions?.writer)
            }
            .disabled(actions?.writer == nil)
        }
        CommandGroup(before: .sidebar) {
            ForEach(Array(AppMode.allCases.enumerated()), id: \.element) { i, mode in
                Button(mode.title) { actions?.setMode(mode) }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                    .disabled(actions == nil)
            }
            Divider()
        }
        CommandMenu("Playback") {
            PlaybackMenuItems(speech: speech, prompter: prompter, actions: actions)
        }
        CommandMenu("Teleprompter") {
            PrompterMenuItems(prompter: prompter)
        }
    }
}

/// A view, so the titles and enabled states follow the speech and prompter state live.
private struct PlaybackMenuItems: View {
    let speech: SpeechController
    let prompter: PrompterController
    let actions: AppActions?

    private var isPrompter: Bool { actions?.mode == .prompter }
    private var isActive: Bool { isPrompter ? prompter.isPresented : speech.state != .idle }
    private var isPaused: Bool { isPrompter ? prompter.phase == .paused : speech.state == .paused }

    var body: some View {
        Button(isPrompter ? "Start Teleprompter" : "Read Aloud") { actions?.primary?() }
            .keyboardShortcut(.return)
            .disabled(actions?.primary == nil || isActive)
        Button(isPaused ? "Resume" : "Pause") { isPrompter ? prompter.togglePause() : speech.togglePause() }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(!isActive)
        Button("Stop") { isPrompter ? prompter.dismiss() : speech.stop() }
            .keyboardShortcut(".")
            .disabled(!isActive)
        Divider()
        Button("Faster") { isPrompter ? prompter.faster() : setSpeechRate(speech.wpm + 10) }
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            .disabled(isPrompter ? prompter.wpm >= PrompterController.wpmRange.upperBound : speech.wpm >= SpeechRate.maxWPM)
        Button("Slower") { isPrompter ? prompter.slower() : setSpeechRate(speech.wpm - 10) }
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            .disabled(isPrompter ? prompter.wpm <= PrompterController.wpmRange.lowerBound : speech.wpm <= SpeechRate.minWPM)
    }

    private func setSpeechRate(_ wpm: Double) { speech.wpm = wpm.clamped(to: SpeechRate.minWPM...SpeechRate.maxWPM) }
}

/// How the script is shown; the same options as in Settings.
struct PrompterMenuItems: View {
    @Bindable var prompter: PrompterController
    /// False where the text size has its own buttons.
    var showsTextSize = true

    var body: some View {
        Picker("Theme", selection: $prompter.theme) {
            ForEach(PrompterTheme.allCases) { Text($0.title).tag($0) }
        }
        if showsTextSize {
            Button("Larger Text") { prompter.bigger() }
                .keyboardShortcut("+")
            Button("Smaller Text") { prompter.smaller() }
                .keyboardShortcut("-")
        }
        Toggle("Monospaced Font", isOn: $prompter.monoFont)
        Divider()
        Toggle("3-2-1 Countdown", isOn: $prompter.countdownEnabled)
        Toggle("Focus on the Current Line", isOn: $prompter.focusBand)
        Toggle("Mirror", isOn: $prompter.mirror)
        Divider()
        Button("Phone Remote…") { prompter.showsRemote = true }
            .disabled(!prompter.isPresented)
    }
}
