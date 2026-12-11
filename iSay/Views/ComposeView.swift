import SwiftUI
import UniformTypeIdentifiers

struct ComposeView: View {
    @Environment(SpeechController.self) private var speech
    @Environment(\.undoManager) private var undoManager
    @Binding var text: String
    @Binding var favorites: Set<String>
    let selection: EditorSelection

    var body: some View {
        VStack(spacing: 0) {
            if let voice = speech.selectedVoice {
                VoiceHeader(voice: voice,
                            state: speech.state,
                            isFavorite: favorites.contains(voice.id),
                            toggleFavorite: { toggleFavorite(voice.id) },
                            preview: { speech.preview(voice) })
            }
            editor.hairline(.top)
            footer
            ControlsBar(text: text)
        }
        .background(Paper.sheet)
        .navigationTitle(speech.selectedVoice?.name ?? "iSay")
        .navigationSubtitle(speech.selectedVoice?.languageName ?? "")
        .toolbar {
            ToolbarItem(placement: .navigation) { ExportMenu(text: text).labelStyle(.titleAndIcon) }
        }
    }

    @ViewBuilder private var editor: some View {
        if speech.state == .idle {
            SelectableTextEditor(text: $text, selection: selection)
                .font(.mono(15))
                .lineSpacing(5)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 20).padding(.top, 14)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Type or paste text…")
                            .font(.mono(15))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 25).padding(.top, 14)
                            .allowsHitTesting(false)
                    }
                }
        } else {
            HighlightedTextView(text: speech.spokenText, range: speech.spokenRange,
                                color: Palette.color(for: speech.selectedVoice?.name ?? ""))
        }
    }

    private var footer: some View {
        EditBar(text: text, wpm: speech.wpm, disabled: speech.state != .idle,
                replace: { replaceText($0, action: $1) }, openFile: openFile)
            .animation(.easeInOut(duration: 0.2), value: speech.state)
    }

    private func replaceText(_ new: String, action: String) {
        undoableReplace($text, with: new, action: action, undoManager: undoManager)
    }

    private func openFile() {
        switch TextFilePanel.run() {
        case .success(let s)?: replaceText(s, action: "Open File")
        case .failure(let e)?: speech.lastError = e
        case nil: break
        }
    }

    private func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
    }
}

struct VoiceHeader: View {
    let voice: VoiceInfo
    let state: SpeechController.State
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let preview: () -> Void
    @Environment(\.modeTheme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            // The mouth moves only while words are actually being spoken; on pause it rests (and blinks).
            PixelAvatarView(voice: voice, size: 64, isSpeaking: state == .speaking, blinks: true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(voice.name).font(.mono(22, .semibold))
                    if state != .idle {
                        StatusLabel(text: state == .paused ? "Paused" : "Speaking", color: theme.accent)
                    }
                }
                Text("\(voice.languageName) · \(voice.genderLabel) · \(voice.qualityLabel)")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: preview) { Label("Sample", systemImage: "play.circle") }
                .buttonStyle(.borderless)
                .disabled(state != .idle)
                .help("Hear a short phrase in this voice")
            Button(action: toggleFavorite) {
                Label(isFavorite ? "Remove from Favorites" : "Add to Favorites",
                      systemImage: isFavorite ? "star.fill" : "star")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(isFavorite ? theme.accent : .secondary)
            }
            .buttonStyle(.borderless)
            .help(isFavorite ? "Remove from Favorites" : "Add to Favorites")
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }
}

struct HighlightedTextView: View {
    let text: String
    let range: NSRange?
    let color: Color

    var body: some View {
        ScrollView {
            Text(attributed)
                .font(.mono(15))
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 25).padding(.vertical, 14)
                .textSelection(.enabled)
        }
    }

    private var attributed: AttributedString {
        var result = AttributedString(text)
        if let range, let r = Range(range, in: text),
           let lower = AttributedString.Index(r.lowerBound, within: result),
           let upper = AttributedString.Index(r.upperBound, within: result) {
            result[result.startIndex..<lower].foregroundColor = .secondary
            result[lower..<upper].backgroundColor = color.opacity(0.25)
            result[lower..<upper].foregroundColor = .primary
        }
        return result
    }
}
