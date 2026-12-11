import SwiftUI

struct DraftsSidebar: View {
    @Environment(DraftStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @Environment(PrompterController.self) private var prompter
    @State private var query = ""

    var body: some View {
        @Bindable var store = store
        List(selection: $store.selectedID) {
            Section {
                ForEach(filtered) { draft in
                    DraftRow(draft: draft, wpm: prompter.wpm)
                        .tag(draft.id)
                        .contextMenu {
                            Button("Duplicate") { store.duplicate(draft.id) }
                            Divider()
                            Button("Delete", role: .destructive) { store.delete(draft.id, undoManager: undoManager) }
                        }
                }
            } header: {
                Text("Drafts").font(.monoCaption)
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search Drafts")
        .overlay {
            if filtered.isEmpty && !query.isEmpty { ContentUnavailableView.search(text: query) }
        }
        .toolbar {
            ToolbarItem {
                Button { store.add() } label: { Label("New Draft", systemImage: "square.and.pencil") }
                    .help("New draft (⌘N)")
            }
        }
        .onDeleteCommand { if let id = store.selectedID { store.delete(id, undoManager: undoManager) } }
    }

    private var filtered: [Draft] {
        query.isEmpty ? store.sorted : store.sorted.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }
}

struct DraftRow: View {
    let draft: Draft
    let wpm: Double

    var body: some View {
        let stats = TextStats(draft.text)
        HStack(spacing: 8) {
            DraftIconView(draft: draft, size: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(draft.title).font(.mono(13, .medium)).lineLimit(1)
                HStack(spacing: 4) {
                    Text(draft.updated, format: .relative(presentation: .named))
                    Text("·")
                    Text("\(stats.words) words · \(TextStats.format(stats.duration(atWPM: wpm)))").monospacedDigit()
                }
                .font(.monoCaption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

struct DraftEditorView: View {
    @Environment(DraftStore.self) private var store
    @Environment(PrompterController.self) private var prompter
    @Environment(SpeechController.self) private var speech
    @Environment(\.undoManager) private var undoManager
    let selection: EditorSelection

    var body: some View {
        if let draft = store.selected {
            VStack(spacing: 0) {
                header(draft)
                SelectableTextEditor(text: Binding(
                    get: { store.selected?.text ?? "" },
                    set: { store.update(draft.id, text: $0) }), selection: selection)
                    .font(.mono(15))
                    .lineSpacing(5)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 20).padding(.top, 14)
                    .overlay(alignment: .topLeading) {
                        if draft.text.isEmpty {
                            Text("Your script…")
                                .font(.mono(15)).foregroundStyle(.tertiary)
                                .padding(.horizontal, 25).padding(.top, 14)
                                .allowsHitTesting(false)
                        }
                    }
                    .id(draft.id)
                    .hairline(.top)
                EditBar(text: draft.text, wpm: prompter.wpm,
                        replace: { replace(draft, with: $0, action: $1) },
                        openFile: { openFile(into: draft) })
                PrompterSettingsBar(start: { start(draft) }, canStart: TextStats(draft.text).words > 0)
            }
            .background(Paper.sheet)
            .navigationTitle(draft.title)
            .navigationSubtitle("Teleprompter")
            .toolbar {
                ToolbarItem(placement: .navigation) { PrompterOptionsMenu().labelStyle(.titleAndIcon) }
            }
        } else {
            ContentUnavailableView {
                Label("No Drafts", systemImage: "text.alignleft")
            } description: {
                Text("Create a draft, then start the teleprompter.")
            } actions: {
                Button("New Draft") { store.add() }
            }
        }
    }

    /// The same pattern as the voice header: the icon, the title, and a line of details.
    private func header(_ draft: Draft) -> some View {
        HStack(spacing: 14) {
            DraftIconView(draft: draft, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(draft.title).font(.mono(22, .semibold)).lineLimit(1)
(Text("Script · edited ") + Text(draft.updated, format: .relative(presentation: .named)))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    private func replace(_ draft: Draft, with text: String, action: String) {
        store.replaceText(draft.id, with: text, undoManager: undoManager, actionName: action)
    }

    private func openFile(into draft: Draft) {
        switch TextFilePanel.run() {
        case .success(let s)?: replace(draft, with: s, action: "Open File")
        case .failure(let e)?: speech.lastError = e
        case nil: break
        }
    }

    private func start(_ draft: Draft) {
        store.saveNow()
        prompter.present(draft.text)
    }
}

struct PrompterSettingsBar: View {
    @Environment(PrompterController.self) private var prompter
    let start: () -> Void
    let canStart: Bool

    var body: some View {
        @Bindable var prompter = prompter
        ActionBar {
            SpeedControl(wpm: $prompter.wpm, range: PrompterController.wpmRange,
                         help: prompter.voiceMode ? "Voice pace in words per minute (approximate)" : "Scroll speed in words per minute")
            HStack(spacing: 6) {
                Image(systemName: "textformat.size").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Slider(value: $prompter.fontSize, in: PrompterController.fontRange, step: 2) { Text("Font size") }
                    .labelsHidden()
                    .accessibilityValue("\(Int(prompter.fontSize)) points")
                    .frame(width: 90)
            }
            .help("Font size: \(Int(prompter.fontSize)) pt")
            VoiceModeMenu()
        } primary: {
            Button(action: start) { PrimaryLabel(title: "Start", systemImage: "play.fill") }
                .primaryActionStyle()
                .disabled(!canStart)
                .help("Start the teleprompter (⌘↩)")
        }
    }
}

/// Theme, countdown, focus band, font and mirror.
struct PrompterOptionsMenu: View {
    @Environment(PrompterController.self) private var prompter

    var body: some View {
        @Bindable var prompter = prompter
        Menu {
            Picker("Theme", selection: $prompter.theme) {
                ForEach(PrompterTheme.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Toggle("3-2-1 Countdown", isOn: $prompter.countdownEnabled)
            Toggle("Focus Band", isOn: $prompter.focusBand)
            Toggle("Monospaced Font", isOn: $prompter.monoFont)
            Toggle("Mirror", isOn: $prompter.mirror)
        } label: {
            Label("Options", systemImage: "slider.horizontal.3")
        }
        .fixedSize()
        .help("Theme, countdown, focus band and mirror")
    }
}

/// Turns voice reading on or off and picks the voice (favorites and the current one).
struct VoiceModeMenu: View {
    @Environment(PrompterController.self) private var prompter
    @Environment(SpeechController.self) private var speech
    @AppStorage("favorites") private var favoritesRaw = ""
    @AppStorage("mode") private var mode: AppMode = .prompter

    var body: some View {
        @Bindable var prompter = prompter
        @Bindable var speech = speech
        Menu {
            Toggle("Read Aloud", isOn: $prompter.voiceMode)
            Divider()
            Picker("Voice", selection: $speech.selectedVoiceID) {
                ForEach(choices) { v in
                    Label {
                        Text("\(v.name) — \(v.languageName)")
                    } icon: {
                        Image(nsImage: AvatarCache.shared.nsImage(v.avatar, size: 16))
                    }
                    .tag(Optional(v.id))
                }
            }
            .pickerStyle(.inline)
            Divider()
            Button("More Voices…") { mode = .voices }
        } label: {
            HStack(spacing: 6) {
                if prompter.voiceMode, let v = speech.selectedVoice {
                    Image(nsImage: AvatarCache.shared.nsImage(v.avatar, size: 16))
                    Text(v.name)
                } else {
                    Image(systemName: "speaker.slash")
                    Text("No Voice")
                }
            }
        }
        .fixedSize()
        .help("Read the text aloud with the chosen voice; scrolling follows the spoken words")
    }

    private var choices: [VoiceInfo] {
        let favs = Set(favoritesRaw.split(separator: "\n").map(String.init))
        var list = speech.voices.filter { favs.contains($0.id) }
        if let current = speech.selectedVoice, !list.contains(current) { list.insert(current, at: 0) }
        return list
    }
}
