import SwiftUI

/// What the Edit ▸ Speech Writer menu needs from the window; nil when there's no text.
struct WriterHooks {
    var run: (WriterAction) -> Void
    /// The passage's reading time now, in seconds, for the Fit to Time popover.
    var passageSeconds: () -> Int
    var wpm: Double
}

private struct WriterHooksKey: EnvironmentKey {
    static let defaultValue: WriterHooks? = nil
}

extension EnvironmentValues {
    var writerHooks: WriterHooks? {
        get { self[WriterHooksKey.self] }
        set { self[WriterHooksKey.self] = newValue }
    }
}

/// The four actions, as they appear in the Edit menu.
struct WriterMenuItems: View {
    let writer: SpeechWriter
    let hooks: WriterHooks?

    var body: some View {
        item(.rewriteForListening)
        Button("Fit to Time…") { writer.isAskingForDuration = true }
            .disabled(hooks == nil || reason(.fitToTime(seconds: 0)) != nil)
            .help(reason(.fitToTime(seconds: 0)) ?? "Shorten or lengthen to a reading time")
        item(.spellOut)
        Menu("Translate To") {
            ForEach(WriterAction.languages, id: \.self) { code in
                Button(WriterAction.languageName(code)) { hooks?.run(.translate(to: code)) }
            }
        }
        .disabled(hooks == nil || reason(.translate(to: "en")) != nil)
        .help(reason(.translate(to: "en")) ?? "Translate and switch to a voice for that language")
    }

    private func item(_ action: WriterAction) -> some View {
        Button(action.title) { hooks?.run(action) }
            .disabled(hooks == nil || reason(action) != nil)
            .help(reason(action) ?? "")
    }

    private func reason(_ action: WriterAction) -> String? { writer.unavailableReason(for: action) }
}

/// Asks for the reading time to fit to, as m:ss.
struct FitToTimePopover: View {
    let currentSeconds: Int
    let wpm: Double
    let fit: (Int) -> Void
    @State private var seconds: Int
    @State private var field: String

    init(currentSeconds: Int, wpm: Double, fit: @escaping (Int) -> Void) {
        self.currentSeconds = currentSeconds
        self.wpm = wpm
        self.fit = fit
        let start = FitToTime.defaultTarget(currentSeconds: currentSeconds)
        _seconds = State(initialValue: start)
        _field = State(initialValue: TextStats.format(Double(start)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Fit to Time").font(.monoHeadline)
            HStack {
                TextField("m:ss", text: $field)
                    .frame(width: 70)
                    #if os(iOS)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numbersAndPunctuation)
                    #endif
                    .monospacedDigit()
                    .onSubmit(readField)
                Stepper("Duration", value: $seconds, in: 5...3600, step: 5)
                    .labelsHidden()
                    .onChange(of: seconds) { field = TextStats.format(Double(seconds)) }
            }
            Text("Now ≈ \(TextStats.format(Double(currentSeconds))) at \(Int(wpm)) wpm → \(TextStats.format(Double(seconds)))")
                .font(.monoCallout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Fit") {
                    readField()
                    fit(seconds)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 290)
    }

    private func readField() {
        if let s = FitToTime.parse(field) { seconds = min(max(s, 5), 3600) }
        field = TextStats.format(Double(seconds))
    }
}
