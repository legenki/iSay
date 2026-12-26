import XCTest
import SwiftUI
@testable import iSay

// MARK: - Task 2: actions and errors

final class WriterActionTests: XCTestCase {
    func testTitles() {
        XCTAssertEqual(WriterAction.rewriteForListening.title, "Rewrite for Listening")
        XCTAssertEqual(WriterAction.fitToTime(seconds: 45).title, "Fit to Time")
        XCTAssertEqual(WriterAction.translate(to: "it").title, "Translate to Italian")
        XCTAssertEqual(WriterAction.languages.map(WriterAction.languageName), ["English", "Spanish", "Italian"])
    }

    func testErrorMessages() {
        XCTAssertEqual(WriterError.unsupportedLanguage.message, "Speech Writer supports English, Spanish and Italian.")
        XCTAssertEqual(WriterError.contextOverflow.message, WriterError.tooLong.message)
        XCTAssertEqual(WriterError.alreadyInLanguage("Italian").message, "The text is already in Italian.")
    }
}

// MARK: - Task 3: chunker

final class ChunkerTests: XCTestCase {
    func testJoinRestoresOriginalSpacing() {
        let text = "\n\nOne.\n\nTwo two.  \n\n\nThree. Four four four four four four. Five.\n"
        let plan = Chunker.split(text, budgetTokens: 4)
        XCTAssertEqual(plan.join(plan.chunks.map(\.text)), text)
    }

    func testSmallParagraphsAreMerged() {
        XCTAssertEqual(Chunker.split("A.\n\nB.", budgetTokens: 100).chunks.map(\.text), ["A.\n\nB."])
    }

    func testLongParagraphIsSplitBySentences() {
        let plan = Chunker.split("Three. Four four four four four four. Five.", budgetTokens: 4)
        XCTAssertEqual(plan.chunks.map(\.text), ["Three.", "Four four four four four four.", "Five."])
    }

    func testBlankTextHasNoChunks() {
        let plan = Chunker.split("  \n", budgetTokens: 10)
        XCTAssertEqual(plan.chunks, [])
        XCTAssertEqual(plan.join([]), "  \n")
    }
}

// MARK: - Task 4: diff

final class TextDiffTests: XCTestCase {
    func testMarksRemovedAndInsertedWords() {
        let d = TextDiff.compare("The quick brown fox", "The slow brown fox jumps")
        XCTAssertEqual(d.before.filter(\.changed).map(\.text), ["quick "])
        XCTAssertEqual(d.after.filter(\.changed).map(\.text), ["slow ", "jumps"])
        XCTAssertEqual(d.after.map(\.text).joined(), "The slow brown fox jumps")
    }

    func testWhitespaceChangesAreNotChanges() {
        let d = TextDiff.compare("a  b\n", "a b")
        XCTAssertFalse(d.before.contains(where: \.changed))
        XCTAssertFalse(d.after.contains(where: \.changed))
    }

    func testEmptyBefore() {
        let d = TextDiff.compare("", "Hi")
        XCTAssertEqual(d.before, [])
        XCTAssertEqual(d.after, [TextDiff.Token(text: "Hi", changed: true)])
    }
}

// MARK: - Task 5: fit to time

final class FitToTimeTests: XCTestCase {
    func testTargetWords() {
        XCTAssertEqual(FitToTime.targetWords(seconds: 45, wpm: 180), 135)
        XCTAssertEqual(FitToTime.targetWords(seconds: 0, wpm: 180), 1)
    }

    func testSplitSharesTheTargetByWords() {
        XCTAssertEqual(FitToTime.split(target: 110, chunkWords: [100, 40]), [79, 31])
    }

    func testCloseMeansWithinTenPercent() {
        XCTAssertTrue(FitToTime.isClose(110, to: 100))
        XCTAssertTrue(FitToTime.isClose(90, to: 100))
        XCTAssertFalse(FitToTime.isClose(111, to: 100))
    }

    func testDefaultTargetRoundsDownToFifteenSeconds() {
        XCTAssertEqual(FitToTime.defaultTarget(currentSeconds: 58), 45)
        XCTAssertEqual(FitToTime.defaultTarget(currentSeconds: 60), 60)
        XCTAssertEqual(FitToTime.defaultTarget(currentSeconds: 10), 15)
    }

    func testParse() {
        XCTAssertEqual(FitToTime.parse("0:45"), 45)
        XCTAssertEqual(FitToTime.parse("1:05"), 65)
        XCTAssertEqual(FitToTime.parse(" 90 "), 90)
        XCTAssertNil(FitToTime.parse("1:5"))
        XCTAssertNil(FitToTime.parse("1:75"))
        XCTAssertNil(FitToTime.parse("0:00"))
        XCTAssertNil(FitToTime.parse("abc"))
    }
}

// MARK: - Task 6: spoken formatter

final class SpokenFormatterTests: XCTestCase {
    private func check(_ text: String, _ language: String, _ expected: String, line: UInt = #line) {
        XCTAssertEqual(SpokenFormatter.spellOut(text, language: language), expected, line: line)
    }

    func testEnglish() {
        check("It costs $12.50.", "en-US", "It costs twelve dollars and fifty cents.")
        check("Up 15% since 2020.", "en-US", "Up fifteen percent since two thousand twenty.")
        check("Meet at 9:05 on 2026-12-09.", "en-US", "Meet at nine oh five on December ninth, two thousand twenty-six.")
        check("At 14:00 and 12/31/2025.", "en-US", "At fourteen o'clock and December thirty-first, two thousand twenty-five.")
        check("Run 5 km in 21st place, 3.5 kg, 30°C, 1 mph, 1,000 fans.", "en-US",
              "Run five kilometers in twenty-first place, three point five kilograms, thirty degrees Celsius, one mile per hour, one thousand fans.")
    }

    func testSpanish() {
        check("Cuesta 12,50 € y sube un 15 %.", "es-ES", "Cuesta doce euros con cincuenta céntimos y sube un quince por ciento.")
        check("A las 21:00, 1ª fila, 1 mph, 21 km, 1.000 personas, 3,5 l.", "es-ES",
              "A las veintiuna en punto, primera fila, una milla por hora, veintiún kilómetros, mil personas, tres coma cinco litros.")
        check("El 1/12/2026 y el 23º día.", "es-ES", "El primero de diciembre de dos mil veintiséis y el vigésimo tercero día.")
    }

    func testItalian() {
        check("Costa 1 € e 3,5 km alle 14:30 del 9/12/2026.", "it-IT",
              "Costa un euro e tre virgola cinque chilometri alle quattordici e trenta del nove dicembre duemilaventisei.")
        check("Il 23º giorno, la 1ª volta, 21 kg, $5.", "it-IT", "Il ventitreesimo giorno, la prima volta, ventuno chilogrammi, cinque dollari.")
    }

    func testLeavesCodesLinksAndVersionsAlone() {
        let text = "Update to iOS 26 or 2.1.3, see https://a.com/1 or me@x.com, A4 paper, 4K."
        check(text, "en-US", text)
    }
}

// MARK: - Task 7: language and voices

final class VoiceMatcherTests: XCTestCase {
    private let voices = [
        VoiceInfo(id: "eddy-en", name: "Eddy", language: "en-US"),
        VoiceInfo(id: "eddy-it", name: "Eddy", language: "it-IT"),
        VoiceInfo(id: "alice", name: "Alice", language: "it-IT", quality: .enhanced),
    ]

    func testSameCharacterInTheOtherLanguage() {
        XCTAssertEqual(VoiceMatcher.voice(for: voices[0], language: "it", in: voices)?.id, "eddy-it")
    }

    func testBestVoiceWhenTheCharacterIsMissing() {
        let samantha = VoiceInfo(id: "sam", name: "Samantha", language: "en-US")
        XCTAssertEqual(VoiceMatcher.voice(for: samantha, language: "it", in: voices)?.id, "alice")
    }

    func testNoVoiceForTheLanguage() {
        XCTAssertNil(VoiceMatcher.voice(for: voices[0], language: "es", in: voices))
    }

    func testDetectsLanguage() {
        XCTAssertEqual(WriterLanguage.detect("The weather is lovely today and we are going to the park."), "en")
        XCTAssertEqual(WriterLanguage.detect("Hoy hace muy buen tiempo y vamos al parque con los niños."), "es")
    }
}

// MARK: - Task 9: speech writer

@MainActor
final class FakeTextModel: TextModel {
    var availability: TextModelAvailability = .available
    var contextTokens = 4096
    /// Answers in order; with none left, "ok".
    var replies: [Result<String, WriterError>] = []
    private(set) var prompts: [String] = []

    func prewarm() {}

    func stream(instructions: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        prompts.append(prompt)
        let reply = replies.isEmpty ? .success("ok") : replies.removeFirst()
        return AsyncThrowingStream { continuation in
            switch reply {
            case .success(let text):
                continuation.yield(String(text.prefix(text.count / 2)))
                continuation.yield(text)
                continuation.finish()
            case .failure(let error):
                continuation.finish(throwing: error)
            }
        }
    }
}

@MainActor
private struct FakeTranslator: TextTranslator {
    func translate(_ text: String) async throws -> String { "[it] " + text }
}

/// `n` English words, so language detection sees English.
private func words(_ n: Int) -> String {
    (0..<n).map { ["the", "quick", "brown", "fox", "jumps", "over", "a", "lazy", "dog"][$0 % 9] }.joined(separator: " ")
}

final class RepetitionTests: XCTestCase {
    func testSpotsASentenceSaidThreeTimesInARow() {
        XCTAssertTrue(Repetition.isLooping("Intro here. Puoi aggiungere un pulsante. Puoi aggiungere un pulsante. puoi aggiungere un pulsante."))
    }

    func testSpotsARepeatedPairOfSentences() {
        XCTAssertTrue(Repetition.isLooping("Hi. You can edit it. It saves. You can edit it. It saves. You can edit it. It saves."))
    }

    func testIgnoresNormalText() {
        XCTAssertFalse(Repetition.isLooping("Yes. Yes. Then we go. Up: bigger font. Down: smaller font."))
        XCTAssertFalse(Repetition.isLooping(words(60)))
    }
}

@MainActor
final class SpeechWriterTests: XCTestCase {
    private func run(_ writer: SpeechWriter, _ action: WriterAction, _ target: WriterTarget, wpm: Double = 120) async {
        writer.start(action, target: target, voiceLanguage: "en-US", wpm: wpm)
        await writer.finished()
    }

    func testRewriteReplacesOnlyTheSelection() async {
        let model = FakeTextModel()
        model.replies = [.success("Short and clear.")]
        let writer = SpeechWriter(model: model)
        let text = "Keep this. (Rewrite this, see ref. 3.) Keep too."
        await run(writer, .rewriteForListening, WriterTarget(text: text, range: text.range(of: "(Rewrite this, see ref. 3.)")))
        XCTAssertEqual(writer.job?.phase, .done)
        XCTAssertEqual(writer.commit(), WriterCommit(text: "Keep this. Short and clear. Keep too.",
                                                     actionName: "Rewrite for Listening", language: nil))
        XCTAssertNil(writer.job)
    }

    func testStopsWhenTheModelRepeatsItself() async {
        let model = FakeTextModel()
        model.replies = [.success("Edit the text. You can save it. You can save it. You can save it.")]
        let writer = SpeechWriter(model: model)
        await run(writer, .rewriteForListening, WriterTarget(text: "You can edit the text. It even saves it for you."))
        XCTAssertEqual(writer.job?.phase, .failed(.repeating))
    }

    func testFitRetriesWithTheCountItGot() async {
        let model = FakeTextModel()
        model.replies = [.success(words(150)), .success(words(118))]   // 60 s at 120 wpm = 120 words
        let writer = SpeechWriter(model: model)
        await run(writer, .fitToTime(seconds: 60), WriterTarget(text: words(200)))
        XCTAssertEqual(writer.job?.phase, .done)
        XCTAssertEqual(TextStats(writer.job!.result).words, 118)
        XCTAssertEqual(model.prompts.count, 2)
        XCTAssertTrue(model.prompts[1].contains("A previous attempt had 150 words, which is too long."))
    }

    func testFitGivesUpAfterTwoRetriesWithTheClosest() async {
        let model = FakeTextModel()
        model.replies = [.success(words(200)), .success(words(90)), .success(words(160))]
        let writer = SpeechWriter(model: model)
        await run(writer, .fitToTime(seconds: 60), WriterTarget(text: words(200)))
        XCTAssertEqual(model.prompts.count, 3)
        XCTAssertEqual(TextStats(writer.job!.result).words, 90)
    }

    func testContextOverflowSplitsAndRetries() async {
        let model = FakeTextModel()
        model.replies = [.failure(.contextOverflow), .success("A."), .success("B.")]
        let writer = SpeechWriter(model: model)
        await run(writer, .rewriteForListening, WriterTarget(text: "First sentence here. Second sentence here."))
        XCTAssertEqual(writer.job?.phase, .done)
        XCTAssertEqual(writer.job?.result, "A. B.")
    }

    func testRefusalIsShown() async {
        let model = FakeTextModel()
        model.replies = [.failure(.declined)]
        let writer = SpeechWriter(model: model)
        await run(writer, .rewriteForListening, WriterTarget(text: "Hello there, my friend."))
        XCTAssertEqual(writer.job?.phase, .failed(.declined))
    }

    func testUnsupportedLanguageNeverReachesTheModel() async {
        let model = FakeTextModel()
        let writer = SpeechWriter(model: model)
        await run(writer, .rewriteForListening, WriterTarget(text: "Это русский текст для проверки языка."))
        XCTAssertEqual(writer.job?.phase, .failed(.unsupportedLanguage))
        XCTAssertEqual(model.prompts, [])
    }

    func testSpellOutWorksWithoutTheModel() async {
        let writer = SpeechWriter(model: nil)
        await run(writer, .spellOut, WriterTarget(text: "Dr. Smith paid $5."))
        XCTAssertEqual(writer.job?.phase, .done)
        XCTAssertEqual(writer.job?.result, "Dr. Smith paid five dollars.")
        XCTAssertEqual(writer.job?.note, "Abbreviations need Apple Intelligence.")
    }

    func testUnavailableReasons() {
        XCTAssertEqual(SpeechWriter(model: nil).unavailableReason(for: .rewriteForListening),
                       "Requires Apple Intelligence (\(Device.intelligenceSystem) or later).")
        XCTAssertNil(SpeechWriter(model: nil).unavailableReason(for: .spellOut))
        let model = FakeTextModel()
        model.availability = .unavailable("Turn on Apple Intelligence in System Settings.")
        XCTAssertEqual(SpeechWriter(model: model).unavailableReason(for: .fitToTime(seconds: 30)),
                       "Turn on Apple Intelligence in System Settings.")
    }

    func testCancelClosesTheJob() async {
        let writer = SpeechWriter(model: FakeTextModel())
        writer.start(.rewriteForListening, target: WriterTarget(text: "Hello there, my friend."), voiceLanguage: "en-US", wpm: 180)
        writer.cancel()
        await writer.finished()
        XCTAssertNil(writer.job)
    }

    func testTranslateCommitsTheLanguage() async {
        let writer = SpeechWriter(model: nil)
        let text = "The weather is lovely today and we are going to the park."
        writer.start(.translate(to: "it"), target: WriterTarget(text: text), voiceLanguage: "en-US", wpm: 180)
        await writer.translate(using: FakeTranslator())
        XCTAssertEqual(writer.job?.phase, .done)
        XCTAssertEqual(writer.commit(asNewDraft: true), WriterCommit(text: "[it] " + text, actionName: "Translate to Italian", language: "it"))
    }

    func testTranslateToTheSameLanguageFails() async {
        let writer = SpeechWriter(model: nil)
        writer.start(.translate(to: "en"), target: WriterTarget(text: "The weather is lovely today and we are going to the park."),
                     voiceLanguage: "en-US", wpm: 180)
        await writer.translate(using: FakeTranslator())
        XCTAssertEqual(writer.job?.phase, .failed(.alreadyInLanguage("English")))
    }

    func testTryAgainCountsAttempts() async {
        let writer = SpeechWriter(model: FakeTextModel())
        await run(writer, .rewriteForListening, WriterTarget(text: "Hello there, my friend."))
        writer.retry()
        XCTAssertEqual(writer.job?.attempt, 1)
        await writer.finished()
        XCTAssertEqual(writer.job?.phase, .done)
    }
}

// MARK: - Task 10: undo

@MainActor
final class WriterUndoTests: XCTestCase {
    private func undoManager() -> UndoManager {
        let undo = UndoManager()
        undo.groupsByEvent = false
        return undo
    }

    func testDraftReplaceIsUndoable() {
        let store = DraftStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json"))
        let id = store.add(text: "Old").id
        let undo = undoManager()
        undo.beginUndoGrouping()
        store.replaceText(id, with: "New", undoManager: undo, actionName: "Rewrite for Listening")
        undo.endUndoGrouping()
        XCTAssertEqual(store.selected?.text, "New")
        XCTAssertEqual(undo.undoActionName, "Rewrite for Listening")
        undo.undo()
        XCTAssertEqual(store.selected?.text, "Old")
        undo.redo()
        XCTAssertEqual(store.selected?.text, "New")
    }

    func testBindingReplaceIsUndoable() {
        var value = "Old"
        let binding = Binding(get: { value }, set: { value = $0 })
        let undo = undoManager()
        undo.beginUndoGrouping()
        undoableReplace(binding, with: "New", action: "Spell Out for Voice", undoManager: undo)
        undo.endUndoGrouping()
        XCTAssertEqual(value, "New")
        undo.undo()
        XCTAssertEqual(value, "Old")
    }
}

// MARK: - Task 11: selection

@MainActor
final class EditorSelectionTests: XCTestCase {
    #if os(macOS)
    func testSelectionFollowsTheEditor() {
        let selection = EditorSelection()
        let editor = NSTextView()
        editor.string = "Привет 👋🏽, world"
        editor.setSelectedRange((editor.string as NSString).range(of: "world"))
        selection.follow(editor)
        XCTAssertEqual(selection.range(in: editor.string).map { String(editor.string[$0]) }, "world")
        XCTAssertNil(selection.range(in: "Hi"))   // out of bounds after the text shrank

        editor.selectAll(nil)
        selection.follow(editor)
        XCTAssertEqual(selection.range(in: editor.string).map { String(editor.string[$0]) }, editor.string)
    }

    func testSelectionIgnoresTextFieldsAndReadOnlyText() {
        let selection = EditorSelection()
        selection.offsets = 1..<2
        let field = NSTextView()
        field.string = "0:15"
        field.isFieldEditor = true
        selection.follow(field)
        let readOnly = NSTextView()
        readOnly.isEditable = false
        selection.follow(readOnly)
        XCTAssertEqual(selection.offsets, 1..<2)
    }
    #else
    func testSelectionIsReadFromTheEditor() {
        let selection = EditorSelection()
        let window = UIWindow(), editor = UITextView()
        window.addSubview(editor)
        editor.text = "Привет 👋🏽, world"
        selection.follow(editor)
        editor.selectedRange = (editor.text as NSString).range(of: "world")
        XCTAssertEqual(selection.range(in: editor.text).map { String(editor.text[$0]) }, "world")
        XCTAssertNil(selection.range(in: "Hi"), "another text")
    }
    #endif

    func testEmptySelectionMeansTheWholeText() {
        let text = "abc"
        let target = WriterTarget(text: text, range: text.startIndex..<text.startIndex)
        XCTAssertNil(target.range)
        XCTAssertEqual(target.passage, "abc")
        XCTAssertEqual(target.applying("xyz"), "xyz")
    }
}
// MARK: - Task 15: the real model (skipped without Apple Intelligence)

@MainActor
final class FoundationModelsIntegrationTests: XCTestCase {
    func testRewritesEnglishInEnglish() async throws {
        guard let model = TextModels.system(), model.availability == .available else {
            throw XCTSkip("Apple Intelligence is not available on this Mac.")
        }
        let writer = SpeechWriter(model: model)
        writer.start(.rewriteForListening,
                     target: WriterTarget(text: "The meeting (see the attached agenda, ref. 12) starts at noon in room 4B."),
                     voiceLanguage: "en-US", wpm: 180)
        await writer.finished()
        XCTAssertEqual(writer.job?.phase, .done)
        let result = try XCTUnwrap(writer.job?.result)
        XCTAssertFalse(result.isEmpty)
        XCTAssertEqual(WriterLanguage.detect(result), "en")
    }
}
