import SwiftUI

enum AppMode: String, CaseIterable {
    case voices, prompter
    var title: String { self == .voices ? "Voices" : "Teleprompter" }
}

struct ContentView: View {
    @Environment(SpeechController.self) private var speech
    @Environment(DraftStore.self) private var store
    @Environment(PrompterController.self) private var prompter
    @Environment(\.undoManager) private var undoManager
    @Environment(SpeechWriter.self) private var writer
    @State private var selection = EditorSelection()
    @AppStorage("mode") private var mode: AppMode = .voices
    @AppStorage("text") private var text = "Hi! This is iSay, a native app for the voices built into macOS. Pick a voice on the left, set the speed, and click Read Aloud."
    @AppStorage("favorites") private var favoritesRaw = ""

    private var theme: ModeTheme { .of(mode) }

    var body: some View {
        GeometryReader { geo in
            let stageWidth = StageMetrics.width(window: geo.size.width)
            ZStack {
                if prompter.isPresented {
                    PrompterView().transition(.opacity)
                } else {
                    switch mode {
                    case .voices:
                        VoicesView(text: $text, favorites: favoritesBinding,
                                   selection: selection, stageWidth: stageWidth).transition(.opacity)
                    case .prompter:
                        TeleprompterView(selection: selection,
                                         stageWidth: stageWidth, start: startPrompter).transition(.opacity)
                    }
                    ModeBar(mode: $mode, stage: stageColor)
                        .padding(.leading, stageWidth)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.opacity)
                }
            }
        }
        // Shows through while the modes cross-fade, so the page stays as light as it is.
        .background(Paper.sheet)
        // The stage and the prompter run up under the title bar.
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.25), value: prompter.isPresented)
        .animation(.easeInOut(duration: 0.2), value: mode)
        .tint(theme.accent)
        .environment(\.modeTheme, theme)
        .onChange(of: mode) {
            if prompter.isPresented { prompter.dismiss() }
            speech.stop()
            selection.offsets = nil
        }
        .onChange(of: store.selectedID) { selection.offsets = nil }
        .environment(\.writerHooks, writerHooks)
        .sheet(isPresented: Binding(get: { writer.job != nil }, set: { if !$0 { writer.cancel() } })) {
            WriterPreviewSheet(isScript: mode == .prompter, onReplace: commitWriter, onNewDraft: { commit in
                store.add(text: commit.text)
                if let code = commit.language { switchVoice(to: code) }
            })
            .environment(\.modeTheme, theme)
            .tint(theme.accent)
            .font(.monoBody)
        }
        .focusedSceneValue(\.appActions, actions)
        .alert(speech.lastError?.title ?? "", isPresented: Binding(
            get: { speech.lastError != nil },
            set: { if !$0 { speech.lastError = nil } }),
               presenting: speech.lastError
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { error in
            Text(error.message)
        }
    }

    private var stageColor: Color {
        switch mode {
        case .voices:
            speech.selectedVoice.map { Color(hex: $0.avatar.colors[Int(PixelAvatar.Role.background.rawValue)]) } ?? Paper.background
        case .prompter:
            store.selected.map { Color(hex: $0.color) } ?? Paper.background
        }
    }

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var actions: AppActions {
        let draft = store.selected
        let draftHasText = draft.map { TextStats($0.text).words > 0 } ?? false
        return AppActions(
            mode: mode,
            setMode: { mode = $0 },
            newDraft: { mode = .prompter; store.add() },
            openFile: openFile,
            primary: mode == .voices
                ? (hasText ? { speech.speak(text) } : nil)
                : (draftHasText ? { startPrompter() } : nil),
            exportAudio: exportText.map { t in { AudioExportPanel.run(text: t, speech: speech) } },
            copySayCommand: exportText.map { t in { SayCommand.copy(text: t, speech: speech) } },
            duplicateDraft: mode == .prompter && draft != nil ? { store.duplicate(draft!.id) } : nil,
            deleteDraft: mode == .prompter && draft != nil ? { store.delete(draft!.id, undoManager: undoManager) } : nil,
            writer: writerHooks
        )
    }

    // MARK: Speech Writer

    private var writerWPM: Double { mode == .voices ? speech.wpm : prompter.wpm }

    /// nil when there's nothing to work on, or while reading aloud.
    private var writerHooks: WriterHooks? {
        let hasPassage = mode == .voices ? hasText : TextStats(store.selected?.text ?? "").words > 0
        guard hasPassage, speech.state == .idle else { return nil }
        let wpm = writerWPM
        return WriterHooks(
            run: { runWriter($0) },
            passageSeconds: { writerTarget().map { Int(TextStats($0.passage).duration(atWPM: wpm).rounded()) } ?? 0 },
            wpm: wpm)
    }

    /// The selection in the visible editor, or its whole text. Read only when an action runs.
    private func writerTarget() -> WriterTarget? {
        let current = mode == .voices ? text : (store.selected?.text ?? "")
        let target = WriterTarget(text: current, range: selection.range(in: current))
        return target.passage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : target
    }

    private func runWriter(_ action: WriterAction) {
        guard let target = writerTarget() else { return }
        speech.stop()
        writer.start(action, target: target, voiceLanguage: speech.selectedVoice?.language ?? "en-US", wpm: writerWPM)
    }

    private func commitWriter(_ commit: WriterCommit) {
        switch mode {
        case .voices:
            undoableReplace($text, with: commit.text, action: commit.actionName, undoManager: undoManager)
        case .prompter:
            if let id = store.selectedID {
                store.replaceText(id, with: commit.text, undoManager: undoManager, actionName: commit.actionName)
            }
        }
        selection.offsets = nil
        if let code = commit.language { switchVoice(to: code) }
    }

    /// After Translate: the same character in the new language, shown even if that language was turned off.
    private func switchVoice(to code: String) {
        guard let voice = VoiceMatcher.voice(for: speech.selectedVoice, language: code, in: speech.allVoices) else { return }
        if !speech.enabledLanguages.isEmpty { speech.enabledLanguages.insert(voice.language) }
        speech.selectedVoiceID = voice.id
    }

    /// Text for Export and “Copy say command”. Only in Voices: a teleprompter script is for you to read.
    private var exportText: String? { mode == .voices && hasText ? text : nil }

    private func openFile() {
        switch TextFilePanel.run() {
        case .success(let s)?:
            if mode == .voices {
                let old = text
                text = s
                undoManager?.registerUndo(withTarget: UndoProxy.shared) { _ in text = old }
                undoManager?.setActionName("Open File")
            } else {
                store.add(text: s)
            }
        case .failure(let e)?: speech.lastError = e
        case nil: break
        }
    }

    private func startPrompter() {
        guard let draft = store.selected else { return }
        store.saveNow()
        prompter.present(draft.text, title: draft.title, color: draft.color, mascot: draft.mascotPNGs)
    }

    private var favoritesBinding: Binding<Set<String>> {
        Binding(
            get: { Set(favoritesRaw.split(separator: "\n").map(String.init)) },
            set: { favoritesRaw = $0.sorted().joined(separator: "\n") }
        )
    }
}
