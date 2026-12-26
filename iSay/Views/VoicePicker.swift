import SwiftUI

/// Every voice, by language, with search and favorites. Opens from the end of the shelf.
struct VoicePicker: View {
    @Environment(SpeechController.self) private var speech
    @Binding var favorites: Set<String>
    @State private var query = ""

    var body: some View {
        @Bindable var speech = speech
        VStack(spacing: 0) {
            PickerSearchField(prompt: "Name or language", query: $query)
            ScrollViewReader { scroll in
                List(selection: $speech.selectedVoiceID) {
                    let favs = filtered.filter { favorites.contains($0.id) }
                    if !favs.isEmpty {
                        Section { ForEach(favs) { row($0, showLanguage: true) } } header: {
                            Text("Favorites").font(.monoCaption)
                        }
                    }
                    // One section per language, so the same name in two languages doesn't read as a repeat.
                    let rest = filtered.filter { !favorites.contains($0.id) }
                    ForEach(Dictionary(grouping: rest, by: \.language).sorted { $0.value[0].languageName < $1.value[0].languageName },
                            id: \.key) { _, voices in
                        Section { ForEach(voices) { row($0) } } header: {
                            Text(voices[0].languageName).font(.monoCaption)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .pickerList()
                .onAppear {
                    #if os(macOS)
                    scroll.scrollTo(speech.selectedVoiceID, anchor: .center)
                    #else
                    // The rows are there only after the popover's first layout.
                    Task {
                        try? await Task.sleep(for: .milliseconds(50))
                        if let id = speech.selectedVoiceID { scroll.scrollTo(id, anchor: .center) }
                    }
                    #endif
                }
            }
            .overlay { if filtered.isEmpty { ContentUnavailableView.search(text: query) } }
        }
        .frame(width: 320, height: 440)
    }

    private var filtered: [VoiceInfo] {
        speech.voices.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
                || $0.languageName.localizedCaseInsensitiveContains(query)
        }
    }

    private func row(_ voice: VoiceInfo, showLanguage: Bool = false) -> some View {
        VoiceRow(voice: voice, showLanguage: showLanguage,
                 isSpeaking: speech.state == .speaking && speech.selectedVoiceID == voice.id,
                 isFavorite: favorites.contains(voice.id),
                 toggleFavorite: { favorites.formSymmetricDifference([voice.id]) })
            .tag(voice.id)
            .listRowSeparator(.hidden)
            .contextMenu { VoiceMenuItems(voice: voice, favorites: $favorites) }
    }
}

/// The context menu of a voice, on the shelf and in the list.
struct VoiceMenuItems: View {
    @Environment(SpeechController.self) private var speech
    let voice: VoiceInfo
    @Binding var favorites: Set<String>

    var body: some View {
        Button("Play Sample") { speech.preview(voice) }
        Button(favorites.contains(voice.id) ? "Remove from Favorites" : "Add to Favorites") {
            favorites.formSymmetricDifference([voice.id])
        }
    }
}

/// The search field on top of the voice and draft lists.
struct PickerSearchField: View {
    let prompt: String
    @Binding var query: String
    @FocusState private var focused: Bool

    var body: some View {
        TextField(prompt, text: $query)
            .textFieldStyle(.plain)
            .font(.mono(14))
            .focused($focused)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .hairline(.bottom)
            #if os(macOS)
            .onAppear { focused = true }
            #endif
    }
}

struct VoiceRow: View {
    let voice: VoiceInfo
    var showLanguage = true
    let isSpeaking: Bool
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    #if os(macOS)
    @State private var hovering = false
    #else
    @State private var hovering = true   // no pointer to show the star for
    #endif

    var body: some View {
        HStack(spacing: 10) {
            PixelAvatarView(voice: voice, size: 32, isSpeaking: isSpeaking)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(voice.name).font(.mono(13, .medium))
                    if voice.quality != .default {
                        Text(voice.quality == .premium ? "Pro" : "HD").font(.monoCaption).foregroundStyle(.secondary)
                    }
                }
                if showLanguage {
                    Text(voice.languageName).font(.monoCaption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if isFavorite || hovering {
                Button(action: toggleFavorite) { Image(systemName: isFavorite ? "star.fill" : "star").touchTarget() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(isFavorite ? "Remove from Favorites" : "Add to Favorites")
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        #if os(macOS)
        .onHover { hovering = $0 }
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAction(named: isFavorite ? "Remove from Favorites" : "Add to Favorites", toggleFavorite)
    }

    private var accessibilityText: String {
        var parts = [voice.name, voice.languageName]
        if voice.quality != .default { parts.append(voice.qualityLabel) }
        if isFavorite { parts.append("favorite") }
        if isSpeaking { parts.append("speaking") }
        return parts.joined(separator: ", ")
    }
}
