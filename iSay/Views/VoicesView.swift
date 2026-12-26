import AVFoundation
import SwiftUI

/// Voices: the character on the stage, the text to read, and the other characters on the shelf.
struct VoicesView: View {
    @Environment(SpeechController.self) private var speech
    @Binding var text: String
    @Binding var favorites: Set<String>
    let selection: EditorSelection
    let place: StagePlace
    /// The last voice picked from the full list that has no place of its own on the shelf.
    @AppStorage("shelfGuest") private var guest = ""
    @State private var showsAll = false

    var body: some View {
        StageAndPage(place: place) { stage } page: {
            Page(selected: speech.selectedVoiceID) { script } shelf: { shelf(width: $0) }
        }
    }

    // MARK: Stage

    @ViewBuilder private var stage: some View {
        if let voice = speech.selectedVoice {
            Stage(id: voice.id,
                  color: Color(hex: voice.avatar.colors[Int(PixelAvatar.Role.background.rawValue)]),
                  title: voice.name,
                  subtitle: isNameShared(voice) ? voice.languageName : nil) {
                PaceButton(wpm: Bindable(speech).wpm, range: SpeechRate.minWPM...SpeechRate.maxWPM)
                if speech.isExporting {
                    Text("Exporting…")
                } else if speech.state == .idle {
                    ReadingTime(seconds: TextStats(text).duration(atWPM: speech.wpm))
                } else {
                    let total = TextStats(speech.spokenText).duration(atWPM: speech.wpm)
                    Text("\(TextStats.format(total * (1 - speech.progress))) left")
                }
            } actions: {
                buttons
            } figure: { size in
                // The mouth moves only while words are actually being spoken; on pause it rests (and blinks).
                PixelAvatarView(voice: voice, size: size, isSpeaking: speech.state == .speaking, blinks: true)
            }
        } else {
            Paper.background
        }
    }

    private var buttons: some View {
        let state = speech.state
        return HStack(spacing: 10) {
            // One button all along, so Read turns into Pause in place.
            PillButton(title: state == .idle ? "Read" : state == .paused ? "Resume" : "Pause",
                       systemImage: state == .speaking ? "pause.fill" : "play.fill") {
                state == .idle ? speech.speak(text) : speech.togglePause()
            }
            .keyboardShortcut(state == .idle ? nil : KeyboardShortcut(.space, modifiers: []))
            .disabled(state == .idle && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help(state == .idle ? "Read the text aloud (⌘↩)" : "Pause or resume (Space)")
            if state != .idle {
                Button { speech.stop() } label: {
                    Image(systemName: "stop.fill").imageScale(.small).frame(width: PillButton.height, height: PillButton.height)
                }
                .buttonStyle(InkButtonStyle(shape: Circle()))
                .keyboardShortcut(.cancelAction)
                .help("Stop (Esc)")
                .accessibilityLabel("Stop")
                .transition(.offset(x: -16).combined(with: .opacity))
            }
        }
        .motion(Motion.move, value: state)
    }

    /// The same character often speaks several languages; then the name alone isn't enough.
    private func isNameShared(_ voice: VoiceInfo) -> Bool {
        speech.voices.contains { $0.name == voice.name && $0.id != voice.id }
    }

    // MARK: Text

    @ViewBuilder private var script: some View {
        if speech.state == .idle {
            ScriptEditor(text: $text, selection: selection, placeholder: "Type or paste text…")
        } else {
            HighlightedTextView(text: speech.spokenText, range: speech.spokenRange,
                                color: Palette.color(for: speech.selectedVoice?.name ?? ""))
        }
    }

    // MARK: Shelf

    @ViewBuilder private func shelf(width: CGFloat) -> some View {
        let ranked = Shelf.rank(speech.voices, favorites: favorites, language: AVSpeechSynthesisVoice.currentLanguageCode())
        let slots = max(1, Shelf.capacity(width: width) - 1)   // All Voices
        let base = ranked.prefix(slots).map(\.id)
        let selected = speech.selectedVoiceID
        let shown = Shelf.visible(ranked.map(\.id), capacity: slots,
                                  guest: selected.map { base.contains($0) ? guest : $0 })
        ForEach(shown, id: \.self) { id in
            if let voice = ranked.first(where: { $0.id == id }) {
                ShelfItem(title: "\(voice.name), \(voice.languageName)", isSelected: id == selected) {
                    speech.stop()
                    speech.selectedVoiceID = id
                } figure: {
                    PixelAvatarView(voice: voice, size: Shelf.tile)
                }
                .contextMenu { VoiceMenuItems(voice: voice, favorites: $favorites) }
            }
        }
        ShelfButton(title: "All Voices", systemImage: "ellipsis") { showsAll = true }
            .popover(isPresented: $showsAll, arrowEdge: .popoverAbove) { VoicePicker(favorites: $favorites).paperPopover() }
            .onChange(of: selected, initial: true) { _, id in
                if let id, !base.contains(id) { guest = id }
            }
    }
}

struct HighlightedTextView: View {
    let text: String
    let range: NSRange?
    let color: Color
    @Environment(\.pageMargin) private var margin

    var body: some View {
        ScrollView {
            Text(attributed)
                .font(.mono(16))
                .lineSpacing(8)   // Text adds a point the editor doesn't, so lines stay put
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, margin).padding(.bottom, 24)
                .padding(.top, ScriptEditor.topInset)
                .pageColumn()
                .textSelection(.enabled)
        }
        .scrollIndicators(.never)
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
