import SwiftUI

struct SettingsView: View {
    var body: some View {
        #if os(macOS)
        TabView {
            VoiceSettings()
                .tabItem { Label("Voice", systemImage: "waveform") }
            PrompterSettings()
                .tabItem { Label("Teleprompter", systemImage: "text.alignleft") }
        }
        .frame(width: 460)
        .scenePadding()
        #else
        // The languages are a long list, so they come last.
        Form {
            PrompterSettings()
            VoiceSettings()
        }
        #endif
    }
}

private struct VoiceSettings: View {
    @Environment(SpeechController.self) private var speech
    @AppStorage("exportFormat") private var exportFormat: ExportFormat = .m4a

    var body: some View {
        @Bindable var speech = speech
        #if os(iOS)
        Section("Voices") {
            SettingsSlider(title: "Reading speed", value: $speech.wpm, range: SpeechRate.minWPM...SpeechRate.maxWPM, step: 5, unit: "wpm")
            Button("Refresh Voice List") { speech.reloadVoices() }
        }
        Section {
            ForEach(speech.installedLanguages, id: \.id) { lang in
                Toggle(isOn: languageBinding(lang.id)) {
                    HStack {
                        Text(lang.name)
                        Spacer()
                        Text("\(lang.count)").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                .disabled(isOnlyEnabled(lang.id))
            }
            Button("Show All") { speech.enabledLanguages = [] }
                .disabled(speech.enabledLanguages.isEmpty)
        } header: {
            Text("Languages")
        } footer: {
            Text(voicesNote).font(.monoCaption)
        }
        #else
        Form {
            LabeledContent("Reading speed:") {
                HStack {
                    Slider(value: $speech.wpm, in: SpeechRate.minWPM...SpeechRate.maxWPM, step: 5) {
                        Text("Reading speed")
                    }
                    .labelsHidden()
                    Text("\(Int(speech.wpm)) wpm").monospacedDigit().frame(width: 80, alignment: .trailing)
                }
            }
            Picker("Export format:", selection: $exportFormat) {
                ForEach(ExportFormat.allCases) { Text($0.title).tag($0) }
            }
            LabeledContent("Languages:") {
                VStack(alignment: .leading, spacing: 6) {
                    List {
                        ForEach(speech.installedLanguages, id: \.id) { lang in
                            Toggle(isOn: languageBinding(lang.id)) {
                                HStack {
                                    Text(lang.name)
                                    Spacer()
                                    Text("\(lang.count)").monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                            .disabled(isOnlyEnabled(lang.id))
                        }
                    }
                    .listStyle(.bordered(alternatesRowBackgrounds: true))
                    .frame(height: 180)
                    HStack {
                        Text(speech.enabledLanguages.isEmpty ? "All languages are shown"
                             : "\(speech.enabledLanguages.count) languages selected")
                            .font(.monoCallout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Show All") { speech.enabledLanguages = [] }
                            .disabled(speech.enabledLanguages.isEmpty)
                    }
                }
            }
            LabeledContent("Voices:") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(voicesNote)
                        .font(.monoCallout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Refresh Voice List") { speech.reloadVoices() }
                }
            }
        }
        #endif
    }

    private var voicesNote: String {
        "Showing \(speech.voices.count) of \(speech.allVoices.count). Download more voices in \(Device.settings) → Accessibility → Spoken Content."
    }
}

#if os(iOS)
private struct SettingsSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String

    var body: some View {
        HStack(spacing: 16) {
            Text(title)
            Slider(value: $value, in: range, step: step) { Text(title) }
            Text("\(Int(value)) \(unit)").monospacedDigit().frame(width: 64, alignment: .trailing)
        }
    }
}
#endif

private extension VoiceSettings {
    /// On when the language is shown. With nothing chosen every language is shown,
    /// so turning one off keeps all the others.
    func languageBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { speech.enabledLanguages.isEmpty || speech.enabledLanguages.contains(id) },
            set: { on in
                var set = speech.enabledLanguages.isEmpty
                    ? Set(speech.installedLanguages.map(\.id)) : speech.enabledLanguages
                if on { set.insert(id) } else { set.remove(id) }
                speech.enabledLanguages = set.count == speech.installedLanguages.count ? [] : set
            })
    }

    /// The last shown language can't be turned off.
    func isOnlyEnabled(_ id: String) -> Bool {
        speech.enabledLanguages == [id]
    }
}

private struct PrompterSettings: View {
    @Environment(PrompterController.self) private var prompter

    var body: some View {
        @Bindable var prompter = prompter
        #if os(iOS)
        Section("Teleprompter") {
            Picker("Theme", selection: $prompter.theme) {
                ForEach(PrompterTheme.allCases) { Text($0.title).tag($0) }
            }
            SettingsSlider(title: "Text size", value: $prompter.fontSize, range: PrompterController.fontRange, step: 2, unit: "pt")
            SettingsSlider(title: "Pace", value: $prompter.wpm, range: PrompterController.wpmRange, step: 5, unit: "wpm")
            Toggle("Monospaced font", isOn: $prompter.monoFont)
            Toggle("3-2-1 countdown", isOn: $prompter.countdownEnabled)
            Toggle("Focus on the current line", isOn: $prompter.focusBand)
            Toggle("Mirror text", isOn: $prompter.mirror)
        }
        #else
        Form {
            Picker("Theme:", selection: $prompter.theme) {
                ForEach(PrompterTheme.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Monospaced font", isOn: $prompter.monoFont)
                .help("Off: the proportional system font")
            LabeledContent("Font size:") {
                HStack {
                    Slider(value: $prompter.fontSize, in: PrompterController.fontRange, step: 2) { Text("Font size") }
                        .labelsHidden()
                    Text("\(Int(prompter.fontSize)) pt").monospacedDigit().frame(width: 50, alignment: .trailing)
                }
            }
            LabeledContent("Scroll speed:") {
                HStack {
                    Slider(value: $prompter.wpm, in: PrompterController.wpmRange, step: 5) { Text("Scroll speed") }
                        .labelsHidden()
                    Text("\(Int(prompter.wpm)) wpm").monospacedDigit().frame(width: 80, alignment: .trailing)
                }
            }
            LabeledContent("On start:") {
                VStack(alignment: .leading) {
                    Toggle("3-2-1 countdown", isOn: $prompter.countdownEnabled)
                    Toggle("Focus on the current line", isOn: $prompter.focusBand)
                    Toggle("Mirror text", isOn: $prompter.mirror)
                }
            }
        }
        #endif
    }
}
