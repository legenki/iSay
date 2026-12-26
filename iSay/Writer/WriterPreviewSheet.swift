import SwiftUI
import AVFoundation
import Translation

/// Before / After for a speech-writer job, with Listen (in Voices), Try Again and Replace.
struct WriterPreviewSheet: View {
    @Environment(SpeechWriter.self) private var writer
    @Environment(SpeechController.self) private var speech
    @Environment(\.modeTheme) private var theme
    /// A teleprompter draft: it can become a new draft, and there's no voice to listen to.
    let isScript: Bool
    let onReplace: (WriterCommit) -> Void
    let onNewDraft: (WriterCommit) -> Void
    @State private var speaker = PreviewSpeaker()
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        Group {
            if let job = writer.job { content(job) }
        }
        .modifier(TranslationRunner(writer: writer))
        .onDisappear { speaker.stop() }
    }

    private func content(_ job: WriterJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(job.action.title, systemImage: "sparkles").font(.monoHeadline)
                Spacer()
                if case .working(let step, let count) = job.phase {
                    Text(count > 1 ? "Writing… \(step) of \(count)" : "Writing…").foregroundStyle(.secondary)
                }
            }
            if case .working(let step, let count) = job.phase {
                MeterBar(value: (Double(step) - 0.5) / Double(count))
            }
            columnLayout {
                let texts = columns(job)
                column("Before", texts.before)
                column("After", texts.after)
            }
            stats(job)
            if case .failed(let error) = job.phase {
                Label(error.message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            if let note = job.note {
                Text(note).font(.monoCaption).foregroundStyle(.secondary)
            }
            buttons(job)
        }
        .padding(20)
        .background(Paper.sheet)
        #if os(macOS)
        .frame(minWidth: 720, idealWidth: 820, minHeight: 440, idealHeight: 540)
        #else
        .buttonStyle(.bordered)
        .roomySheet()
        #endif
    }

    /// Before and After side by side, or one above the other in a narrow iPad window.
    private var columnLayout: AnyLayout {
        #if os(iOS)
        if sizeClass == .compact { return AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) }
        #endif
        return AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    }

    /// Plain text while streaming; once done, removed words struck through and inserted words tinted.
    private func columns(_ job: WriterJob) -> (before: AttributedString, after: AttributedString) {
        guard job.phase == .done else { return (AttributedString(job.target.passage), AttributedString(job.result)) }
        let diff = TextDiff.compare(job.target.passage, job.result)
        var before = AttributedString(), after = AttributedString()
        for token in diff.before {
            var piece = AttributedString(token.text)
            if token.changed { piece.strikethroughStyle = .single; piece.foregroundColor = .secondary }
            before += piece
        }
        for token in diff.after {
            var piece = AttributedString(token.text)
            if token.changed { piece.backgroundColor = theme.accent.opacity(0.18) }
            after += piece
        }
        return (before, after)
    }

    private func column(_ title: String, _ text: AttributedString) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.mono(11, .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            ScrollView {
                Text(text)
                    .font(.mono(14)).lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .overlay(Rectangle().strokeBorder(Paper.rule))
        }
    }

    private func stats(_ job: WriterJob) -> some View {
        let before = TextStats(job.target.passage), after = TextStats(job.result)
        var line = "\(before.words) → \(after.words) words · \(TextStats.format(before.duration(atWPM: job.wpm))) → \(TextStats.format(after.duration(atWPM: job.wpm))) at \(Int(job.wpm)) wpm"
        if case .fitToTime(let seconds) = job.action { line += " · target \(TextStats.format(Double(seconds)))" }
        return Text(line).font(.monoCallout).foregroundStyle(.secondary)
    }

    private func buttons(_ job: WriterJob) -> some View {
        HStack {
            if !isScript {
                Button { speaker.toggle(listenUtterance(job)) } label: {
                    Label(speaker.isSpeaking ? "Stop" : "Listen", systemImage: speaker.isSpeaking ? "stop.fill" : "play.fill")
                }
                .disabled(job.result.isEmpty || (job.isWorking && !speaker.isSpeaking))
            }
            Spacer()
            Button("Cancel", role: .cancel) { writer.cancel() }
                .keyboardShortcut(.cancelAction)
            Button("Try Again") { speaker.stop(); writer.retry() }
                .disabled(job.isWorking)
            if isScript {
                Button("As New Draft") { if let c = writer.commit(asNewDraft: true) { onNewDraft(c) } }
                    .disabled(job.phase != .done)
            }
            Button("Replace") { if let c = writer.commit() { onReplace(c) } }
                .keyboardShortcut(.defaultAction)
                .disabled(job.phase != .done)
        }
    }

    /// The result in the current voice; a translation in that voice's counterpart for the new language.
    private func listenUtterance(_ job: WriterJob) -> AVSpeechUtterance {
        let u = speech.makeUtterance(job.result)
        if case .translate(let code) = job.action,
           let v = VoiceMatcher.voice(for: speech.selectedVoice, language: code, in: speech.allVoices) {
            u.voice = AVSpeechSynthesisVoice(identifier: v.id)
        }
        return u
    }
}

#if os(iOS)
private extension View {
    /// A sheet wide enough for two columns.
    @ViewBuilder func roomySheet() -> some View {
        if #available(iOS 18, *) { presentationSizing(.page) } else { self }
    }
}
#endif

/// Plays the preview without touching the main reader's state (highlighting, Pause, progress).
@MainActor
@Observable
final class PreviewSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var isSpeaking = false
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func toggle(_ utterance: @autoclosure () -> AVSpeechUtterance) {
        if isSpeaking { stop(); return }
        synthesizer.speak(utterance())
        isSpeaking = true
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}

/// Runs a Translate job: Apple's translation session is only handed out to a view.
private struct TranslationRunner: ViewModifier {
    let writer: SpeechWriter

    func body(content: Content) -> some View {
        if #available(macOS 15, iOS 18, *) {
            content.modifier(SessionModifier(writer: writer))
        } else {
            content
        }
    }

    @available(macOS 15, iOS 18, *)
    private struct SessionModifier: ViewModifier {
        let writer: SpeechWriter
        @State private var configuration: TranslationSession.Configuration?

        func body(content: Content) -> some View {
            content
                .translationTask(configuration) { session in
                    await writer.translate(using: SessionTranslator(session: session))
                }
                .task(id: writer.job?.attempt) { await prepare() }
        }

        /// Starts (or, on Try Again, restarts) the session for the job's language pair.
        private func prepare() async {
            guard let job = writer.job, case .translate(let code) = job.action else { return }
            let target = Locale.Language(identifier: code)
            let source = WriterLanguage.detect(job.target.passage).map { Locale.Language(identifier: $0) }
            if let source, await LanguageAvailability().status(from: source, to: target) == .unsupported {
                writer.fail(.unsupportedLanguage)
                return
            }
            if configuration == nil {
                configuration = TranslationSession.Configuration(source: source, target: target)
            } else {
                configuration?.invalidate()
            }
        }
    }
}

@available(macOS 15, iOS 18, *)
private struct SessionTranslator: TextTranslator {
    let session: TranslationSession

    func translate(_ text: String) async throws -> String {
        try await session.translate(text).targetText
    }
}
