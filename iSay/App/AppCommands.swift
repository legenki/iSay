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
            Button("Copy say Command") { actions?.copySayCommand?() }
                .disabled(actions?.copySayCommand == nil)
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
            PlaybackMenuItems(speech: speech, actions: actions)
        }
        CommandMenu("Teleprompter") {
            PrompterMenuItems(prompter: prompter, speech: speech)
        }
    }
}

/// A view, so the titles and enabled states follow the speech state live.
private struct PlaybackMenuItems: View {
    let speech: SpeechController
    let actions: AppActions?

    var body: some View {
        Button(actions?.mode == .prompter ? "Start Teleprompter" : "Read Aloud") { actions?.primary?() }
            .keyboardShortcut(.return)
            .disabled(actions?.primary == nil || speech.state != .idle)
        Button(speech.state == .paused ? "Resume" : "Pause") { speech.togglePause() }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(speech.state == .idle)
        Button("Stop") { speech.stop() }
            .keyboardShortcut(".")
            .disabled(speech.state == .idle)
        Divider()
        Button("Faster") { speech.wpm = min(speech.wpm + 10, SpeechRate.maxWPM) }
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            .disabled(speech.wpm >= SpeechRate.maxWPM)
        Button("Slower") { speech.wpm = max(speech.wpm - 10, SpeechRate.minWPM) }
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            .disabled(speech.wpm <= SpeechRate.minWPM)
    }
}

/// How the script is shown; the same options as in Settings.
private struct PrompterMenuItems: View {
    @Bindable var prompter: PrompterController
    let speech: SpeechController

    var body: some View {
        Toggle(speech.selectedVoice.map { "Read Aloud with \($0.name)" } ?? "Read Aloud", isOn: $prompter.voiceMode)
            .disabled(prompter.isPresented)
        Divider()
        Picker("Theme", selection: $prompter.theme) {
            ForEach(PrompterTheme.allCases) { Text($0.title).tag($0) }
        }
        Button("Larger Text") { prompter.bigger() }
            .keyboardShortcut("+")
        Button("Smaller Text") { prompter.smaller() }
            .keyboardShortcut("-")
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
