import SwiftUI

// The bottom of both tabs is built the same way: an edit row (Paste, Open File, Clear and the
// text's stats), then an action bar (speed on the left, the tab's own controls, the main button
// on the right).

/// Paste, Open File, Clear, and the word count, characters and reading time.
struct EditBar: View {
    let text: String
    let wpm: Double
    var disabled = false
    /// Replaces the whole text, undoably; the second argument is the undo action name.
    let replace: (String, String) -> Void
    let openFile: () -> Void

    var body: some View {
        let stats = TextStats(text)
        HStack(spacing: 4) {
            Button { replace(NSPasteboard.general.string(forType: .string) ?? text, "Paste") } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
            }
            .help("Replace the text with the clipboard contents")
            .disabled(NSPasteboard.general.string(forType: .string) == nil)
            Button(action: openFile) { Label("Open File…", systemImage: "doc.text") }
                .help("Replace the text with a text file")
            Button { replace("", "Clear") } label: { Label("Clear", systemImage: "xmark") }
                .help("Remove all text. You can undo with ⌘Z")
                .disabled(text.isEmpty)
            Spacer()
            Text("\(stats.words) words · \(stats.characters) characters · ≈ \(TextStats.format(stats.duration(atWPM: wpm)))")
                .font(.monoCallout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.accessoryBar)
        .disabled(disabled)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Paper.sheet)
        .hairline(.top)
    }
}

/// Tortoise, slider, hare and the words per minute.
struct SpeedControl: View {
    @Binding var wpm: Double
    let range: ClosedRange<Double>
    var help = "Speed in words per minute"

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tortoise").foregroundStyle(.secondary).accessibilityHidden(true)
            Slider(value: $wpm, in: range, step: 5) { Text("Speed") }
                .labelsHidden()
                .accessibilityValue("\(Int(wpm)) words per minute")
                .frame(width: 150)
            Image(systemName: "hare").foregroundStyle(.secondary).accessibilityHidden(true)
            Text("\(Int(wpm)) wpm")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 70, alignment: .leading)
                .accessibilityHidden(true)
        }
        .help(help)
    }
}

/// The tab's controls on the left, its main button on the right.
struct ActionBar<Controls: View, Primary: View>: View {
    @ViewBuilder let controls: Controls
    @ViewBuilder let primary: Primary

    var body: some View {
        HStack(spacing: 16) {
            controls
            Spacer(minLength: 0)
            primary
        }
        .glassButtons()
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(minHeight: 56)
        .background(Paper.sheet)
        .hairline(.top)
    }
}

extension View {
    /// The main button of a bar: large, tinted, the same width in both tabs.
    func primaryActionStyle() -> some View {
        controlSize(.large).glassProminentButton()
    }
}

/// The label of a main button, at a common width.
struct PrimaryLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage).frame(minWidth: 110)
    }
}
