import Foundation
import Observation

/// The passage the writer works on: a selection inside `text`, or all of it.
struct WriterTarget: Equatable {
    let text: String
    let range: Range<String.Index>?

    init(text: String, range: Range<String.Index>? = nil) {
        self.text = text
        // An empty selection means "the whole text".
        self.range = range.flatMap { $0.isEmpty ? nil : $0 }
    }

    var passage: String { range.map { String(text[$0]) } ?? text }

    /// The whole text with the passage replaced.
    func applying(_ result: String) -> String {
        guard let range else { return result }
        var t = text
        t.replaceSubrange(range, with: result)
        return t
    }
}

/// What Replace hands back to the editor.
struct WriterCommit: Equatable {
    let text: String          // the whole new text, or the result alone for a new draft
    let actionName: String    // for Edit ▸ Undo
    let language: String?     // after Translate: switch the voice to this language
}

struct WriterJob {
    enum Phase: Equatable {
        case working(step: Int, of: Int)
        case done
        case failed(WriterError)
    }

    let action: WriterAction
    let target: WriterTarget
    let voiceLanguage: String
    let wpm: Double
    var phase: Phase = .working(step: 1, of: 1)
    var result = ""
    /// Shown under the stats, e.g. when Spell Out ran without the model.
    var note: String?
    /// Goes up on Try Again; Translate restarts its session when it changes.
    var attempt = 0

    var isWorking: Bool { if case .working = phase { true } else { false } }
}

/// Runs one speech-writer job at a time and streams its result for the preview sheet.
@MainActor
@Observable
final class SpeechWriter {
    private(set) var job: WriterJob?
    /// The Fit to Time popover is open.
    var isAskingForDuration = false

    @ObservationIgnored let model: (any TextModel)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var didPrewarm = false

    init(model: (any TextModel)?) {
        self.model = model
    }

    /// Why an action can't run now, for a tooltip; nil when it can.
    func unavailableReason(for action: WriterAction) -> String? {
        switch action {
        case .spellOut:
            return nil
        case .translate:
            if #available(macOS 15, iOS 18, *) { return nil }
            return "Translation requires \(Device.translationSystem) or later."
        case .rewriteForListening, .fitToTime:
            guard let model else { return "Requires Apple Intelligence (\(Device.intelligenceSystem) or later)." }
            if case .unavailable(let reason) = model.availability { return reason }
            return nil
        }
    }

    /// Loads the model ahead of the first request.
    func prewarm() {
        guard !didPrewarm, let model, model.availability == .available else { return }
        didPrewarm = true
        model.prewarm()
    }

    func start(_ action: WriterAction, target: WriterTarget, voiceLanguage: String, wpm: Double) {
        isAskingForDuration = false
        job = WriterJob(action: action, target: target, voiceLanguage: voiceLanguage, wpm: wpm)
        run()
    }

    func retry() {
        guard var j = job else { return }
        j.phase = .working(step: 1, of: 1)
        j.result = ""
        j.note = nil
        j.attempt += 1
        job = j
        run()
    }

    /// Stops the job and closes the sheet.
    func cancel() {
        task?.cancel()
        task = nil
        job = nil
    }

    /// The finished result, and closes the sheet. Replace gets the whole text with the passage
    /// replaced; As New Draft (`asNewDraft`) gets the result alone.
    func commit(asNewDraft: Bool = false) -> WriterCommit? {
        guard let job, job.phase == .done else { return nil }
        let language: String? = if case .translate(let code) = job.action { code } else { nil }
        let text = asNewDraft ? job.result : job.target.applying(job.result)
        let commit = WriterCommit(text: text, actionName: job.action.title, language: language)
        cancel()
        return commit
    }

    func fail(_ error: WriterError) {
        job?.phase = .failed(error)
    }

    /// Waits for the running job (tests).
    func finished() async {
        await task?.value
    }

    // MARK: Running

    private func run() {
        task?.cancel()
        guard let job else { return }
        if case .translate = job.action { return }  // the sheet calls translate(using:): it owns the session
        task = Task { await generate(job) }
    }

    private func generate(_ job: WriterJob) async {
        do {
            let result: String
            switch job.action {
            case .rewriteForListening:
                try checkLanguage(job.target.passage)
                result = try await process(job.target.passage, instructions: WriterPrompts.rewrite) { WriterPrompts.text($0) }
            case .fitToTime(let seconds):
                try checkLanguage(job.target.passage)
                result = try await fit(job.target.passage, words: FitToTime.targetWords(seconds: seconds, wpm: job.wpm))
            case .spellOut:
                let formatted = SpokenFormatter.spellOut(job.target.passage, language: job.voiceLanguage)
                if let model, model.availability == .available {
                    result = try await process(formatted, instructions: WriterPrompts.abbreviations) { WriterPrompts.text($0) }
                } else {
                    result = formatted
                    self.job?.note = "Abbreviations need Apple Intelligence."
                }
            case .translate:
                return
            }
            try Task.checkCancellation()
            self.job?.result = result
            self.job?.phase = .done
        } catch is CancellationError {
        } catch let error as WriterError {
            fail(error == .contextOverflow ? .tooLong : error)
        } catch {
            fail(.failed(error.localizedDescription))
        }
    }

    private func checkLanguage(_ text: String) throws {
        if let code = WriterLanguage.detect(text), !WriterAction.languages.contains(code) {
            throw WriterError.unsupportedLanguage
        }
    }

    private var budget: Int { max(64, (model?.contextTokens ?? 4096) / 3) }

    /// Runs the model over each chunk in turn, showing the result as it streams.
    private func process(_ text: String, instructions: String, prompt: @escaping (String) -> String) async throws -> String {
        let plan = Chunker.split(text, budgetTokens: budget)
        var outputs: [String] = []
        for (i, chunk) in plan.chunks.enumerated() {
            job?.phase = .working(step: i + 1, of: plan.chunks.count)
            let done = outputs
            outputs.append(try await stream(chunk.text, instructions: instructions, prompt: prompt) { partial in
                self.job?.result = plan.join(done + [partial])
            })
        }
        return plan.join(outputs)
    }

    /// Fit to Time: each chunk gets its share of the words; a miss of more than 10% is retried
    /// with the count it got, at most twice, and the closest attempt wins.
    private func fit(_ text: String, words target: Int) async throws -> String {
        let plan = Chunker.split(text, budgetTokens: budget)
        let targets = FitToTime.split(target: target, chunkWords: plan.chunks.map { TextStats($0.text).words })
        var outputs: [String] = []
        for (i, chunk) in plan.chunks.enumerated() {
            job?.phase = .working(step: i + 1, of: plan.chunks.count)
            let done = outputs
            let chunkWords = max(1, TextStats(chunk.text).words)
            var best: (text: String, miss: Int)?
            var previous: Int?
            for _ in 0...FitToTime.maxRetries {
                let goal = targets[i]
                let tried = previous
                let out = try await stream(chunk.text, instructions: WriterPrompts.fit, prompt: { part in
                    // A part of a chunk that had to be split gets its share of the goal.
                    let share = max(1, Int((Double(goal) * Double(TextStats(part).words) / Double(chunkWords)).rounded()))
                    return WriterPrompts.fit(part, words: share, previous: tried)
                }) { partial in
                    self.job?.result = plan.join(done + [partial])
                }
                let words = TextStats(out).words
                if best == nil || abs(words - goal) < best!.miss { best = (out, abs(words - goal)) }
                if FitToTime.isClose(words, to: goal) { break }
                previous = words
            }
            outputs.append(best!.text)
        }
        return plan.join(outputs)
    }

    /// One request; if the text overflows the context, splits it in two and tries again (twice at most).
    private func stream(_ text: String, instructions: String, prompt: @escaping (String) -> String,
                        depth: Int = 0, onPartial: @escaping (String) -> Void) async throws -> String {
        guard let model else { throw WriterError.unavailable("Requires Apple Intelligence (\(Device.intelligenceSystem) or later).") }
        do {
            var last = ""
            for try await partial in model.stream(instructions: instructions, prompt: prompt(text)) {
                last = partial
                onPartial(partial)
                if Repetition.isLooping(partial) { throw WriterError.repeating }
            }
            try Task.checkCancellation()
            return last.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch WriterError.contextOverflow where depth < 2 {
            let halves = Chunker.split(text, budgetTokens: max(1, Chunker.tokens(text) / 2))
            guard halves.chunks.count > 1 else { throw WriterError.tooLong }
            var outputs: [String] = []
            for chunk in halves.chunks {
                let done = outputs
                outputs.append(try await stream(chunk.text, instructions: instructions, prompt: prompt, depth: depth + 1) { partial in
                    onPartial(halves.join(done + [partial]))
                })
            }
            return halves.join(outputs).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    // MARK: Translate

    /// Translates the passage piece by piece. The preview sheet calls this with Apple's translation session.
    func translate(using translator: any TextTranslator) async {
        guard let job, case .translate(let code) = job.action else { return }
        if WriterLanguage.detect(job.target.passage) == code {
            fail(.alreadyInLanguage(WriterAction.languageName(code)))
            return
        }
        let plan = Chunker.split(job.target.passage, budgetTokens: 1000)
        var outputs: [String] = []
        do {
            for (i, chunk) in plan.chunks.enumerated() {
                self.job?.phase = .working(step: i + 1, of: plan.chunks.count)
                outputs.append(try await translator.translate(chunk.text))
                self.job?.result = plan.join(outputs)
            }
            self.job?.phase = .done
        } catch is CancellationError {
        } catch let error as WriterError {
            fail(error)
        } catch {
            fail(.failed(error.localizedDescription))
        }
    }
}
