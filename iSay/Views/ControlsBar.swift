import SwiftUI

struct ControlsBar: View {
    @Environment(SpeechController.self) private var speech
    let text: String

    private var canPlay: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(spacing: 16) {
            if speech.state == .idle {
                rateControl
                Spacer()
                Button {
                    speech.speak(text)
                } label: {
                    Label("Read Aloud", systemImage: "play.fill")
                        .frame(minWidth: 110)
                }
                .controlSize(.large)
                .glassProminentButton()
                .disabled(!canPlay)
                .help("Read the text aloud (⌘↩)")
            } else {
                progressView
                speedSegments
                Button {
                    speech.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
                .help("Stop (Esc or ⌘.)")
                Button {
                    speech.togglePause()
                } label: {
                    Label(speech.state == .paused ? "Resume" : "Pause",
                          systemImage: speech.state == .paused ? "play.fill" : "pause.fill")
                        .frame(minWidth: 110)
                }
                .controlSize(.large)
                .glassProminentButton()
                .keyboardShortcut(.space, modifiers: [])
                .help("Pause / resume (Space)")
            }
        }
        .glassButtons()
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Paper.sheet)
        .hairline(.top)
        .animation(.easeInOut(duration: 0.2), value: speech.state)
    }

    private var rateControl: some View {
        @Bindable var speech = speech
        return HStack(spacing: 10) {
            Image(systemName: "tortoise").foregroundStyle(.secondary).accessibilityHidden(true)
            Slider(value: $speech.wpm, in: SpeechRate.minWPM...SpeechRate.maxWPM, step: 5) {
                Text("Reading speed")
            }
            .labelsHidden()
            .accessibilityValue("\(Int(speech.wpm)) words per minute")
            .frame(width: 180)
            Image(systemName: "hare").foregroundStyle(.secondary).accessibilityHidden(true)
            Text("\(Int(speech.wpm)) wpm")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 90, alignment: .leading)
                .accessibilityHidden(true)
        }
        .help("Reading speed in words per minute (approximate). Faster/slower: ⌥⌘→ / ⌥⌘←")
    }

    private var speedSegments: some View {
        let presets: [(String, Double)] = [("0.75×", 145), ("1×", 190), ("1.25×", 240), ("1.5×", 285)]
        return Picker("Speed", selection: Binding(
            get: { presets.min(by: { abs($0.1 - speech.wpm) < abs($1.1 - speech.wpm) })!.1 },
            set: { speech.wpm = $0 })
        ) {
            ForEach(presets, id: \.1) { Text($0.0).tag($0.1) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 220)
        .help("Reading speed")
    }

    private var progressView: some View {
        let total = TextStats(speech.spokenText).duration(atWPM: speech.wpm)
        return HStack(spacing: 10) {
            MeterBar(value: speech.progress)
                .accessibilityLabel("Reading progress")
            Text("\(TextStats.format(total * speech.progress)) / \(TextStats.format(total))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Export split button: click saves an audio file, the arrow offers related commands.
struct ExportMenu: View {
    @Environment(SpeechController.self) private var speech
    let text: String
    @State private var copied = false

    private var canPlay: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Menu {
            Button(copied ? "Copied" : "Copy say Command") {
                SayCommand.copy(text: text, speech: speech)
                copied = true
                Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
            }
        } label: {
            if speech.isExporting {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Export…") }
            } else {
                Label("Export…", systemImage: "square.and.arrow.up")
            }
        } primaryAction: {
            AudioExportPanel.run(text: text, speech: speech)
        }
        .fixedSize()
        .disabled(!canPlay || speech.isExporting)
        .help("Save as an audio file (⇧⌘E)")
    }
}
