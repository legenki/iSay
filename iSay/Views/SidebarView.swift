import SwiftUI

struct SidebarView: View {
    @Environment(SpeechController.self) private var speech
    @Binding var favorites: Set<String>
    @State private var query = ""
    @AppStorage("languageFilter") private var languageFilter = ""   // "" = all

    var body: some View {
        @Bindable var speech = speech
        List(selection: $speech.selectedVoiceID) {
            let shown = filtered
            // Favorites stay visible whatever language is chosen; search still applies.
            let favs = speech.voices.filter { favorites.contains($0.id) && matchesQuery($0) }
            if !favs.isEmpty {
                Section {
                    ForEach(favs) { row($0, showLanguage: true) }
                } header: {
                    Text("Favorites").font(.monoCaption)
                }
            }
            // One section per language, so the same name in two languages doesn't read as a repeat.
            let rest = shown.filter { !favorites.contains($0.id) }
            ForEach(Dictionary(grouping: rest, by: \.language).sorted { $0.value[0].languageName < $1.value[0].languageName },
                    id: \.key) { _, voices in
                Section {
                    ForEach(voices) { row($0) }
                } header: {
                    Text(voices[0].languageName).font(.monoCaption)
                }
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search Voices")
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .toolbar {
            ToolbarItem {
                languageMenu
            }
        }
        .onAppear {
            resetFilterIfNeeded()
        }
        .onChange(of: speech.enabledLanguages) { resetFilterIfNeeded() }
    }

    /// Never hide the selected voice behind a filter left over from last time,
    /// or keep a filter for a language that is no longer shown.
    private func resetFilterIfNeeded() {
        guard !languageFilter.isEmpty else { return }
        if !languages.contains(where: { $0.code == languageFilter }) {
            languageFilter = ""
        } else if let v = speech.selectedVoice, v.language != languageFilter, !favorites.contains(v.id) {
            languageFilter = v.language
        }
    }

    private func matchesQuery(_ v: VoiceInfo) -> Bool {
        query.isEmpty || v.name.localizedCaseInsensitiveContains(query)
            || v.languageName.localizedCaseInsensitiveContains(query)
    }

    private func row(_ voice: VoiceInfo, showLanguage: Bool = false) -> some View {
        VoiceRow(voice: voice, showLanguage: showLanguage,
                 isSpeaking: speech.state == .speaking && speech.selectedVoiceID == voice.id,
                 isFavorite: favorites.contains(voice.id))
            .tag(voice.id)
            .contextMenu {
                Button("Play Sample") { speech.preview(voice) }
                Button(favorites.contains(voice.id) ? "Remove from Favorites" : "Add to Favorites") {
                    toggleFavorite(voice.id)
                }
            }
    }

    private var languageMenu: some View {
        Menu {
            Picker("Language", selection: $languageFilter) {
                Text("All Languages (\(speech.voices.count))").tag("")
                Divider()
                ForEach(languages, id: \.code) { lang in
                    Text("\(lang.name) (\(lang.count))").tag(lang.code)
                }
            }
            .pickerStyle(.inline)
            Divider()
            SettingsLink { Text("Choose Languages…") }
        } label: {
            Label(languageFilter.isEmpty ? "All Languages" : languageTitle(languageFilter), systemImage: "globe")
        }
        .help("Filter by language")
    }

    private var languages: [(code: String, name: String, count: Int)] {
        Dictionary(grouping: speech.voices, by: \.language)
            .map { (code: $0.key, name: $0.value[0].languageName, count: $0.value.count) }
            .sorted { $0.name < $1.name }
    }

    private func languageTitle(_ code: String) -> String {
        Locale.ui.localizedString(forIdentifier: code)?.capitalized(with: .ui) ?? code
    }

    private var filtered: [VoiceInfo] {
        speech.voices.filter { v in
            (languageFilter.isEmpty || v.language == languageFilter) && matchesQuery(v)
        }
    }

    private func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
    }
}

struct VoiceRow: View {
    @Environment(\.modeTheme) private var theme
    let voice: VoiceInfo
    var showLanguage = true
    let isSpeaking: Bool
    let isFavorite: Bool

    var body: some View {
        HStack(spacing: 8) {
            PixelAvatarView(voice: voice, size: 32, isSpeaking: isSpeaking)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(voice.name).font(.mono(13, .medium))
                    if voice.quality != .default {
                        StatusLabel(text: voice.quality == .premium ? "Pro" : "HD", color: theme.accent)
                    }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.monoCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if isFavorite {
                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// Language in Favorites; inside a language section only what is actually known (gender).
    private var subtitle: String? {
        if showLanguage { return voice.languageName }
        return voice.gender == .unspecified ? nil : voice.genderLabel
    }

    private var accessibilityText: String {
        var parts = [voice.name, voice.languageName]
        if voice.quality != .default { parts.append(voice.qualityLabel) }
        if isFavorite { parts.append("favorite") }
        if isSpeaking { parts.append("speaking") }
        return parts.joined(separator: ", ")
    }
}
