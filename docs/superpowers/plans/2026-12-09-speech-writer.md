# Speech Writer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a Speech Writer to iSay that rewrites text for listening, fits it to a reading time, spells out numbers for the voice and translates between English, Spanish and Italian, with a Before/After preview and undoable Replace.

**Architecture:** A new `iSay/Writer/` folder. Pure helpers (`Chunker`, `TextDiff`, `FitToTime`, `SpokenFormatter`, `VoiceMatcher`) carry the logic and are unit-tested. `SpeechWriter`, an `@Observable` main-actor class, runs one job at a time over a `TextModel` protocol: Apple's on-device model in the app (macOS 26+), a fake in tests. Translation uses Apple's Translation framework, which only hands its session to a view, so the preview sheet drives that step. `ContentView` wires the Writer button, the Edit menu and the sheet to both editors.

**Tech Stack:** Swift 5 mode, SwiftUI, macOS 14+ deployment, FoundationModels (macOS 26+), Translation (macOS 15+), NaturalLanguage, XCTest, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-09-speech-writer-design.md`

---

## Before you start

- Work from the repo root `/Users/andy/Documents/GitHub/iSay`. After adding or removing a source file, run `xcodegen generate`.
- Full test run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test 2>&1 | tail -5`. Before this plan the suite has 24 tests, all passing.
- **No commits.** The owner asked for none unless they ask. Every task ends with a checkpoint instead of `git commit`.
- The SDK is macOS 27.2. Code is checked against macOS 14 availability: everything newer sits behind `#available` or `@available`.
- All code below was type-checked against the current app sources with `swiftc -typecheck -target arm64-apple-macos14.0`, and the logic was run against a fake model. Copy it as written.

## Differences from the spec (decided while planning)

- `WriterAction.translate(to:)` takes a language code (`"en"`, `"es"`, `"it"`), not `Locale.Language`.
- `DraftStore.replaceText(_:with:undoManager:actionName:)` takes the whole new text; the writer already applies the selection.
- No separate "language pack" error: on macOS 15 the Translation framework doesn't say why it failed, so its own message is shown.
- The SDK's `GenerationError` has no timeout case: rate limits and concurrent requests show "Apple Intelligence is busy…"; anything else shows the system message.
- Insertions and deletions are highlighted once the result is complete; while it streams, After is plain text.
- Language detection counts only when `NLLanguageRecognizer` is at least 80% sure; otherwise the text goes to the model as is.

## File map

| File | Responsibility |
|---|---|
| `iSay/Writer/WriterAction.swift` | The four actions, their titles, `WriterError` and its messages |
| `iSay/Writer/Chunker.swift` | Splits a passage into context-sized chunks and joins outputs with the original spacing |
| `iSay/Writer/TextDiff.swift` | Word-level Before/After comparison |
| `iSay/Writer/FitToTime.swift` | Word targets, tolerance, popover default and m:ss parsing |
| `iSay/Writer/SpokenFormatter.swift` | Numbers, money, dates, times, units → words (en/es/it), rules only |
| `iSay/Writer/WriterLanguage.swift` | Detects a text's language |
| `iSay/Writer/VoiceMatcher.swift` | Picks the voice for a language after Translate |
| `iSay/Writer/TextModel.swift` | `TextModel` and `TextTranslator` protocols, `TextModels.system()` |
| `iSay/Writer/FoundationModelsTextModel.swift` | Apple's on-device model behind `TextModel` (macOS 26+) |
| `iSay/Writer/WriterPrompts.swift` | Instructions and prompts for the model |
| `iSay/Writer/SpeechWriter.swift` | `WriterTarget`, `WriterCommit`, `WriterJob`, and the `SpeechWriter` orchestrator |
| `iSay/Writer/EditorSelection.swift` | The editor's selection as UTF-16 offsets; `SelectableTextEditor` |
| `iSay/Writer/WriterButton.swift` | `WriterHooks`, the shared menu items, the ✨ Writer button, the Fit to Time popover |
| `iSay/Writer/WriterPreviewSheet.swift` | The Before/After sheet, the preview speaker, the translation session |
| `iSay/Support/AppActions.swift` | + `writer` hook for the Edit menu, + `undoableReplace` |
| `iSay/Models/Draft.swift` | + undoable `DraftStore.replaceText` |
| `iSay/Views/ContentView.swift`, `ComposeView.swift`, `DraftsView.swift` | Wiring: selection, Writer button, sheet, Replace, voice switch |
| `iSay/App/AppCommands.swift`, `iSay/App/iSayApp.swift` | Edit ▸ Speech Writer; the shared `SpeechWriter` |
| `project.yml` | Weak-link FoundationModels and Translation |
| `iSayTests/WriterTests.swift` | All writer tests |

---

### Task 1: Project setup

**Files:**
- Modify: `project.yml` (target `iSay` → `settings.base`)
- Create folder: `iSay/Writer/`

- [ ] **Step 1: Weak-link the new frameworks**

The app runs on macOS 14, where FoundationModels doesn't exist; a normal link would stop the app from launching there. In `project.yml`, under `targets: iSay: settings: base:`, add after `CODE_SIGN_IDENTITY: "-"`:

```yaml
        OTHER_LDFLAGS: "-weak_framework FoundationModels -weak_framework Translation"
```

- [ ] **Step 2: Create the folder**

Run: `mkdir -p iSay/Writer`

- [ ] **Step 3: Regenerate and build**

Run: `xcodegen generate && xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test 2>&1 | tail -5`
Expected: `** TEST SUCCEEDED **`, 24 tests.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 2: Actions and errors

**Files:**
- Create: `iSay/Writer/WriterAction.swift`
- Create: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `iSayTests/WriterTests.swift` with:

```swift
import XCTest
import SwiftUI
@testable import iSay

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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/WriterActionTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `WriterAction.swift`**

```swift
import Foundation

/// What the speech writer can do to a passage.
enum WriterAction: Hashable {
    case rewriteForListening
    case fitToTime(seconds: Int)
    case spellOut
    case translate(to: String)   // language code: "en", "es" or "it"

    /// The languages the writer understands, in menu order.
    static let languages = ["en", "es", "it"]

    static func languageName(_ code: String) -> String {
        Locale(identifier: "en_US").localizedString(forLanguageCode: code) ?? code
    }

    var title: String {
        switch self {
        case .rewriteForListening: "Rewrite for Listening"
        case .fitToTime: "Fit to Time"
        case .spellOut: "Spell Out for Voice"
        case .translate(let code): "Translate to \(Self.languageName(code))"
        }
    }
}

/// What went wrong, in words for the preview sheet.
enum WriterError: Error, Equatable {
    case declined
    case unsupportedLanguage
    case contextOverflow          // internal: the writer splits the passage and tries again
    case tooLong
    case busy
    case unavailable(String)
    case alreadyInLanguage(String)
    case failed(String)

    var message: String {
        switch self {
        case .declined: "The model declined to rewrite this text."
        case .unsupportedLanguage: "Speech Writer supports English, Spanish and Italian."
        case .contextOverflow, .tooLong: "This passage is too long to process."
        case .busy: "Apple Intelligence is busy. Try again in a moment."
        case .unavailable(let reason): reason
        case .alreadyInLanguage(let name): "The text is already in \(name)."
        case .failed(let message): message
        }
    }
}
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/WriterActionTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 3: Chunker

**Files:**
- Create: `iSay/Writer/Chunker.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/ChunkerTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `Chunker.swift`**

Paragraphs are cut at blank lines; a paragraph over the budget is cut into sentences; neighbours merge while they fit. `join` puts the original whitespace back, so formatting survives.

```swift
import Foundation
import NaturalLanguage

/// A passage split into pieces small enough for the model's context.
struct ChunkPlan: Equatable {
    struct Chunk: Equatable {
        var text: String
        /// The whitespace that followed this chunk in the original text.
        var separator: String
    }

    var leading = ""
    var chunks: [Chunk] = []

    /// Puts the outputs (one per chunk) back together with the original spacing.
    func join(_ outputs: [String]) -> String {
        leading + zip(outputs, chunks).map { $0 + $1.separator }.joined()
    }
}

enum Chunker {
    /// A rough token count: about four characters per token.
    static func tokens(_ text: String) -> Int { (text.count + 3) / 4 }

    /// Splits by paragraphs (blank lines), and a paragraph longer than the budget by sentences.
    /// Neighbouring pieces are merged while they fit in `budgetTokens`.
    static func split(_ text: String, budgetTokens: Int) -> ChunkPlan {
        var plan = ChunkPlan()
        let body = text.drop(while: \.isWhitespace)
        plan.leading = String(text[..<body.startIndex])
        guard !body.isEmpty else { return plan }

        var pieces: [ChunkPlan.Chunk] = []
        for para in paragraphs(String(body)) {
            if tokens(para.text) > budgetTokens {
                var sentences = self.sentences(para.text)
                sentences[sentences.count - 1].separator += para.separator
                pieces += sentences
            } else {
                pieces.append(para)
            }
        }

        var current: ChunkPlan.Chunk?
        for piece in pieces {
            if var c = current {
                let merged = c.text + c.separator + piece.text
                if tokens(merged) <= budgetTokens {
                    c.text = merged
                    c.separator = piece.separator
                    current = c
                    continue
                }
                plan.chunks.append(c)
            }
            current = piece
        }
        if let c = current { plan.chunks.append(c) }
        return plan
    }

    /// Text that starts with a non-space character, cut at blank lines.
    private static func paragraphs(_ text: String) -> [ChunkPlan.Chunk] {
        cut(text, at: try! NSRegularExpression(pattern: "\\s*\\n[ \\t]*\\n\\s*"))
    }

    private static func sentences(_ text: String) -> [ChunkPlan.Chunk] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var result: [ChunkPlan.Chunk] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let s = text[range]
            let core = s.reversed().drop(while: \.isWhitespace).count
            let end = s.index(s.startIndex, offsetBy: core)
            result.append(.init(text: String(s[..<end]), separator: String(s[end...])))
            return true
        }
        if result.isEmpty { result = [.init(text: text, separator: "")] }
        return result
    }

    private static func cut(_ text: String, at regex: NSRegularExpression) -> [ChunkPlan.Chunk] {
        let ns = text as NSString
        var result: [ChunkPlan.Chunk] = []
        var start = 0
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            result.append(.init(text: ns.substring(with: NSRange(location: start, length: m.range.location - start)),
                                separator: ns.substring(with: m.range)))
            start = m.range.location + m.range.length
        }
        let tail = ns.substring(from: start)
        let core = tail.reversed().drop(while: \.isWhitespace).count
        let end = tail.index(tail.startIndex, offsetBy: core)
        result.append(.init(text: String(tail[..<end]), separator: String(tail[end...])))
        return result
    }
}
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/ChunkerTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 4: Word diff

**Files:**
- Create: `iSay/Writer/TextDiff.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/TextDiffTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `TextDiff.swift`**

Tokens keep their trailing whitespace so the columns read naturally; comparison uses the bare words, so spacing changes don't count.

```swift
import Foundation

/// A word-level comparison of two texts, for the Before / After columns.
enum TextDiff {
    struct Token: Equatable {
        let text: String     // the word with the whitespace after it
        let changed: Bool    // removed (in Before) or inserted (in After)
    }

    static func compare(_ before: String, _ after: String) -> (before: [Token], after: [Token]) {
        let a = tokens(before), b = tokens(after)
        let diff = b.map(word).difference(from: a.map(word))
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in diff {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        return (a.enumerated().map { Token(text: $1, changed: removed.contains($0)) },
                b.enumerated().map { Token(text: $1, changed: inserted.contains($0)) })
    }

    /// Words with the whitespace that follows each; leading whitespace is its own token.
    static func tokens(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "^\\s+|\\S+\\s*")
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    private static func word(_ token: String) -> String { token.trimmingCharacters(in: .whitespacesAndNewlines) }
}
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/TextDiffTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 5: Fit to Time arithmetic

**Files:**
- Create: `iSay/Writer/FitToTime.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/FitToTimeTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `FitToTime.swift`**

```swift
import Foundation

/// The arithmetic behind Fit to Time.
enum FitToTime {
    /// How far off the word count may be, as a share of the target.
    static let tolerance = 0.1
    static let maxRetries = 2

    static func targetWords(seconds: Int, wpm: Double) -> Int {
        max(1, Int((Double(seconds) / 60 * wpm).rounded()))
    }

    /// Shares the target between chunks in proportion to their word counts.
    static func split(target: Int, chunkWords: [Int]) -> [Int] {
        let total = max(1, chunkWords.reduce(0, +))
        return chunkWords.map { max(1, Int((Double(target) * Double($0) / Double(total)).rounded())) }
    }

    static func isClose(_ words: Int, to target: Int) -> Bool {
        abs(Double(words - target)) <= Double(target) * tolerance
    }

    /// The popover's starting value: now, rounded down to 15 seconds, at least 0:15.
    static func defaultTarget(currentSeconds: Int) -> Int { max(15, currentSeconds / 15 * 15) }

    /// Reads "m:ss" or plain seconds.
    static func parse(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1: return Int(parts[0]).flatMap { $0 > 0 ? $0 : nil }
        case 2:
            guard let m = Int(parts[0]), let s = Int(parts[1]), m >= 0, (0..<60).contains(s), parts[1].count == 2 else { return nil }
            let total = m * 60 + s
            return total > 0 ? total : nil
        default: return nil
        }
    }
}
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/FitToTimeTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 6: Spoken formatter

**Files:**
- Create: `iSay/Writer/SpokenFormatter.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/SpokenFormatterTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `SpokenFormatter.swift`**

How it works:
- Protected spans (links, e-mail, versions like `2.1.3`, `iOS 26`, codes like `A4`) are found first and copied as they are.
- In the rest, rules run in order: dates → times → money → percent → units → ordinals → plain numbers. Each rule turns its match into words, so later rules no longer see those digits.
- `NumberFormatter.spellOut` does the numbers. Italian output contains soft hyphens (U+00AD), which are removed. `NumberFormatter` has no spelled-out ordinal style, so ordinals are built by hand.
- Spanish agreement: `veintiún kilómetros`, `una milla`, and hours are feminine (`las veintiuna`).
- Known limit: a number followed by a word rather than a unit symbol stays masculine (`1 milla` → `uno milla`). The optional model pass does not fix this; leave it.

```swift
import Foundation

/// Writes numbers, dates, times, money and units as words in the voice's language (en, es or it),
/// so the voice reads them the way a person would. Rules only: no model.
enum SpokenFormatter {
    static func spellOut(_ text: String, language: String) -> String {
        let lang = Language(code: String(language.prefix(2)))
        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        // Parts that must stay as written: links, e-mail, versions, product names, codes.
        var protected: [NSRange] = []
        for p in protectedPatterns {
            for m in p.matches(in: text, range: all) where !protected.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) {
                protected.append(m.range)
            }
        }
        protected.sort { $0.location < $1.location }

        var out = ""
        var cursor = 0
        for r in protected {
            out += lang.apply(ns.substring(with: NSRange(location: cursor, length: r.location - cursor)))
            out += ns.substring(with: r)
            cursor = r.location + r.length
        }
        out += lang.apply(ns.substring(from: cursor))
        return out
    }

    private static let protectedPatterns: [NSRegularExpression] = [
        "\\b(?:https?://|www\\.)\\S+",                 // links
        "[\\w.+-]+@[\\w-]+(?:\\.[\\w-]+)+",            // e-mail
        "\\b\\d+(?:\\.\\d+){2,}\\b",                   // versions: 2.1.3
        "\\b[a-z]+[A-Z][A-Za-z]*\\s+\\d+(?:\\.\\d+)*", // iOS 26, macOS 15.1, iPhone 17
        "\\b[A-Za-z]+\\d[\\w-]*",                      // A4, mp3, H2O
    ].map { try! NSRegularExpression(pattern: $0) }

    /// A noun with its forms; `feminine` picks "una" over "un" in Spanish and Italian.
    struct Noun {
        let one: String, many: String, feminine: Bool
        init(_ one: String, _ many: String, feminine: Bool = false) {
            self.one = one; self.many = many; self.feminine = feminine
        }
    }

    struct Language {
        let code: String
        let locale: Locale
        let number: String          // regex for a number written in this language
        let group: String, decimal: String
        let percent: String
        let dollar: Noun, euro: Noun, cent: Noun, dollarCent: Noun
        let moneyJoin: String
        let units: [(String, Noun)] // longest symbols first

        init(code: String) {
            switch code {
            case "es":
                self.code = "es"; locale = Locale(identifier: "es_ES")
                number = "\\d{1,3}(?:\\.\\d{3})+(?:,\\d+)?|\\d+(?:,\\d+)?"; group = "."; decimal = ","
                percent = "por ciento"
                dollar = Noun("dólar", "dólares"); euro = Noun("euro", "euros")
                cent = Noun("céntimo", "céntimos"); dollarCent = Noun("centavo", "centavos"); moneyJoin = " con "
                units = [("km/h", Noun("kilómetro por hora", "kilómetros por hora")), ("mph", Noun("milla por hora", "millas por hora", feminine: true)),
                         ("km", Noun("kilómetro", "kilómetros")), ("cm", Noun("centímetro", "centímetros")), ("mm", Noun("milímetro", "milímetros")),
                         ("kg", Noun("kilogramo", "kilogramos")), ("ml", Noun("mililitro", "mililitros")),
                         ("°C", Noun("grado Celsius", "grados Celsius")), ("°F", Noun("grado Fahrenheit", "grados Fahrenheit")), ("°", Noun("grado", "grados")),
                         ("m", Noun("metro", "metros")), ("g", Noun("gramo", "gramos")), ("l", Noun("litro", "litros")), ("L", Noun("litro", "litros"))]
            case "it":
                self.code = "it"; locale = Locale(identifier: "it_IT")
                number = "\\d{1,3}(?:\\.\\d{3})+(?:,\\d+)?|\\d+(?:,\\d+)?"; group = "."; decimal = ","
                percent = "per cento"
                dollar = Noun("dollaro", "dollari"); euro = Noun("euro", "euro")
                cent = Noun("centesimo", "centesimi"); dollarCent = cent; moneyJoin = " e "
                units = [("km/h", Noun("chilometro all'ora", "chilometri all'ora")), ("mph", Noun("miglio all'ora", "miglia all'ora")),
                         ("km", Noun("chilometro", "chilometri")), ("cm", Noun("centimetro", "centimetri")), ("mm", Noun("millimetro", "millimetri")),
                         ("kg", Noun("chilogrammo", "chilogrammi")), ("ml", Noun("millilitro", "millilitri")),
                         ("°C", Noun("grado Celsius", "gradi Celsius")), ("°F", Noun("grado Fahrenheit", "gradi Fahrenheit")), ("°", Noun("grado", "gradi")),
                         ("m", Noun("metro", "metri")), ("g", Noun("grammo", "grammi")), ("l", Noun("litro", "litri")), ("L", Noun("litro", "litri"))]
            default:
                self.code = "en"; locale = Locale(identifier: "en_US")
                number = "\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?|\\d+(?:\\.\\d+)?"; group = ","; decimal = "."
                percent = "percent"
                dollar = Noun("dollar", "dollars"); euro = Noun("euro", "euros")
                cent = Noun("cent", "cents"); dollarCent = cent; moneyJoin = " and "
                units = [("km/h", Noun("kilometer per hour", "kilometers per hour")), ("mph", Noun("mile per hour", "miles per hour")),
                         ("km", Noun("kilometer", "kilometers")), ("cm", Noun("centimeter", "centimeters")), ("mm", Noun("millimeter", "millimeters")),
                         ("kg", Noun("kilogram", "kilograms")), ("ml", Noun("milliliter", "milliliters")),
                         ("°C", Noun("degree Celsius", "degrees Celsius")), ("°F", Noun("degree Fahrenheit", "degrees Fahrenheit")), ("°", Noun("degree", "degrees")),
                         ("m", Noun("meter", "meters")), ("g", Noun("gram", "grams")), ("l", Noun("liter", "liters")), ("L", Noun("liter", "liters"))]
            }
        }

        // MARK: Rules, applied in order to text outside the protected parts.

        func apply(_ text: String) -> String {
            guard text.contains(where: \.isNumber) else { return text }
            let n = "(?<![\\w.,])(\(number))"
            let unitAlternatives = units.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
            let ordinal = code == "en" ? "(?<![\\w.,])(\\d+)(st|nd|rd|th)\\b" : "(?<![\\w.,])(\\d+)\\.?([ºª])"
            let rules: [(String, ([String?]) -> String?)] = [
                ("\\b(\\d{4})-(\\d{1,2})-(\\d{1,2})\\b", { g in date(year: g[1], month: g[2], day: g[3]) }),
                ("\\b(\\d{1,2})/(\\d{1,2})/(\\d{4})\\b", { g in
                    code == "en" ? date(year: g[3], month: g[1], day: g[2]) : date(year: g[3], month: g[2], day: g[1]) }),
                ("\\b([01]?\\d|2[0-3]):([0-5]\\d)\\b", { g in time(hour: Int(g[1]!)!, minute: Int(g[2]!)!) }),
                ("([$€])[ \u{00A0}]?" + n, { g in money(g[2]!, currency: g[1]!) }),
                (n + "[ \u{00A0}]?([$€])", { g in money(g[1]!, currency: g[2]!) }),
                (n + "[ \u{00A0}]?%", { g in value(g[1]!).map { "\(spell($0)) \(percent)" } }),
                (n + "[ \u{00A0}]?(\(unitAlternatives))(?![\\w/])", { g in
                    guard let v = value(g[1]!), let noun = units.first(where: { $0.0 == g[2]! })?.1 else { return nil }
                    return count(v, noun) }),
                (ordinal, { g in Int(g[1]!).map { self.ordinal($0, feminine: g[2] == "ª") } }),
                (n + "(?!\\w|[.,]\\d)", { g in value(g[1]!).map(spell) }),
            ]
            var result = text
            for (pattern, make) in rules {
                result = replace(result, pattern: pattern, with: make)
            }
            return result
        }

        private func replace(_ text: String, pattern: String, with make: ([String?]) -> String?) -> String {
            let regex = try! NSRegularExpression(pattern: pattern)
            let ns = NSMutableString(string: text)
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
                let groups = (0..<m.numberOfRanges).map { i -> String? in
                    let r = m.range(at: i)
                    return r.location == NSNotFound ? nil : (text as NSString).substring(with: r)
                }
                if let words = make(groups) { ns.replaceCharacters(in: m.range, with: words) }
            }
            return ns as String
        }

        // MARK: Pieces

        /// "1.000,5" (es/it) or "1,000.5" (en) as a number.
        private func value(_ written: String) -> Double? {
            Double(written.replacingOccurrences(of: group, with: "").replacingOccurrences(of: decimal, with: "."))
        }

        func spell(_ v: Double) -> String {
            let f = NumberFormatter()
            f.locale = locale
            f.numberStyle = .spellOut
            let number: NSNumber = v == v.rounded() && abs(v) < 1e15 ? NSNumber(value: Int(v)) : NSNumber(value: v)
            return (f.string(from: number) ?? "\(v)").replacingOccurrences(of: "\u{00AD}", with: "") // Italian has soft hyphens
        }

        /// "one kilometer", "una milla", "veintiún euros", "tres coma cinco kilómetros".
        private func count(_ v: Double, _ noun: Noun) -> String {
            if v == 1 { return code == "en" ? "one \(noun.one)" : "\(noun.feminine ? "una" : "un") \(noun.one)" }
            return "\(agree(spell(v), feminine: noun.feminine)) \(noun.many)"
        }

        /// Spanish "veintiuno euros" → "veintiún euros", "treinta y uno millas" → "treinta y una millas".
        private func agree(_ words: String, feminine: Bool) -> String {
            guard code == "es", words.hasSuffix("uno") else { return words }
            if feminine { return String(words.dropLast()) + "a" }
            return words.hasSuffix("veintiuno") ? String(words.dropLast(3)) + "ún" : String(words.dropLast())
        }

        private func money(_ written: String, currency: String) -> String? {
            guard let v = value(written) else { return nil }
            let main = currency == "$" ? dollar : euro
            let parts = written.components(separatedBy: decimal)
            guard parts.count == 2, parts[1].count <= 2 else { return count(v, main) }
            let whole = Double(Int(v))
            let cents = Int(parts[1].padding(toLength: 2, withPad: "0", startingAt: 0))!
            let centNoun = currency == "$" ? dollarCent : cent
            if cents == 0 { return count(whole, main) }
            if whole == 0 { return count(Double(cents), centNoun) }
            return count(whole, main) + moneyJoin + count(Double(cents), centNoun)
        }

        private func time(hour: Int, minute: Int) -> String {
            let h = agree(spell(Double(hour)), feminine: true)  // Spanish hours are feminine: "la una", "las veintiuna"
            switch code {
            case "es": return minute == 0 ? "\(h) en punto" : "\(h) y \(spell(Double(minute)))"
            case "it": return minute == 0 ? "\(hour == 1 ? "una" : h) in punto" : "\(hour == 1 ? "una" : h) e \(spell(Double(minute)))"
            default:
                if minute == 0 { return "\(h) o'clock" }
                return minute < 10 ? "\(h) oh \(spell(Double(minute)))" : "\(h) \(spell(Double(minute)))"
            }
        }

        private func date(year: String?, month: String?, day: String?) -> String? {
            guard let y = year.flatMap(Int.init), let m = month.flatMap(Int.init), let d = day.flatMap(Int.init),
                  (1...12).contains(m), (1...31).contains(d) else { return nil }
            let f = DateFormatter()
            f.locale = locale
            let name = f.monthSymbols[m - 1]
            switch code {
            case "es": return "\(d == 1 ? "primero" : spell(Double(d))) de \(name) de \(spell(Double(y)))"
            case "it": return "\(d == 1 ? "primo" : spell(Double(d))) \(name) \(spell(Double(y)))"
            default: return "\(name) \(ordinal(d, feminine: false)), \(spell(Double(y)))"
            }
        }

        func ordinal(_ n: Int, feminine: Bool) -> String {
            switch code {
            case "es":
                guard (1..<100).contains(n) else { return spell(Double(n)) }
                let units = ["primero", "segundo", "tercero", "cuarto", "quinto", "sexto", "séptimo", "octavo", "noveno"]
                let tens = ["décimo", "vigésimo", "trigésimo", "cuadragésimo", "quincuagésimo", "sexagésimo", "septuagésimo", "octogésimo", "nonagésimo"]
                let words = [n / 10 > 0 ? tens[n / 10 - 1] : nil, n % 10 > 0 ? units[n % 10 - 1] : nil].compactMap { $0 }
                return words.map { feminine && $0.hasSuffix("o") ? String($0.dropLast()) + "a" : $0 }.joined(separator: " ")
            case "it":
                let first = ["primo", "secondo", "terzo", "quarto", "quinto", "sesto", "settimo", "ottavo", "nono", "decimo"]
                var word: String
                if (1...10).contains(n) {
                    word = first[n - 1]
                } else {
                    let c = spell(Double(n))
                    if c.hasSuffix("tré") { word = String(c.dropLast()) + "eesimo" }
                    else if c.hasSuffix("sei") { word = c + "esimo" }
                    else { word = String(c.dropLast()) + "esimo" }
                }
                return feminine ? String(word.dropLast()) + "a" : word
            default:
                let c = spell(Double(n))
                let cut = c.lastIndex(where: { $0 == " " || $0 == "-" }).map { c.index(after: $0) } ?? c.startIndex
                let last = String(c[cut...])
                let special = ["one": "first", "two": "second", "three": "third", "five": "fifth",
                               "eight": "eighth", "nine": "ninth", "twelve": "twelfth"]
                let ord = special[last] ?? (last.hasSuffix("y") ? String(last.dropLast()) + "ieth" : last + "th")
                return String(c[..<cut]) + ord
            }
        }
    }
}
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/SpokenFormatterTests 2>&1 | tail -5`
Expected: PASS — all four tests pass (the expected strings were produced on this Mac's ICU data).

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 7: Language detection and voice matching

**Files:**
- Create: `iSay/Writer/WriterLanguage.swift`
- Create: `iSay/Writer/VoiceMatcher.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/VoiceMatcherTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `WriterLanguage.swift`**

```swift
import Foundation
import NaturalLanguage

enum WriterLanguage {
    /// The text's language code ("en", "es", ...) when the recognizer is fairly sure, else nil.
    static func detect(_ text: String) -> String? {
        let r = NLLanguageRecognizer()
        r.processString(text)
        guard let (lang, p) = r.languageHypotheses(withMaximum: 1).first, p >= 0.8 else { return nil }
        return String(lang.rawValue.prefix(2))
    }
}
```

- [ ] **Step 4: Write `VoiceMatcher.swift`**

Matches on `systemName` (the system's own name, e.g. "Eddy"), which is the same across languages. Otherwise it picks the best quality, then the name.

```swift
import Foundation

enum VoiceMatcher {
    /// The same character in another language (Eddy → Eddy), else that language's best voice.
    static func voice(for current: VoiceInfo?, language code: String, in voices: [VoiceInfo]) -> VoiceInfo? {
        let candidates = voices.filter { $0.languageCode == code }
        if let current, let same = candidates.first(where: { $0.systemName == current.systemName }) {
            return same
        }
        return candidates.min {
            $0.quality.rawValue != $1.quality.rawValue ? $0.quality.rawValue > $1.quality.rawValue : $0.name < $1.name
        }
    }
}
```

- [ ] **Step 5: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/VoiceMatcherTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 8: Model layer and prompts

**Files:**
- Create: `iSay/Writer/TextModel.swift`
- Create: `iSay/Writer/FoundationModelsTextModel.swift`
- Create: `iSay/Writer/WriterPrompts.swift`

- [ ] **Step 1: Write `TextModel.swift`**

The protocol is `@MainActor`: `SpeechWriter` and the fake both live on the main actor, and Swift 5 mode keeps it simple.

```swift
import Foundation

enum TextModelAvailability: Equatable {
    case available
    case unavailable(String)   // why, in words for a tooltip
}

/// A language model that rewrites text. The app uses Apple's on-device model; tests use a fake.
@MainActor
protocol TextModel: AnyObject {
    var availability: TextModelAvailability { get }
    /// How many tokens fit in one request: instructions, prompt and answer together.
    var contextTokens: Int { get }
    func prewarm()
    /// Streams the answer; each element is the whole answer so far. Throws `WriterError`.
    func stream(instructions: String, prompt: String) -> AsyncThrowingStream<String, Error>
}

enum TextModels {
    /// Apple's on-device model, or nil before macOS 26.
    @MainActor static func system() -> (any TextModel)? {
        if #available(macOS 26, *) { return FoundationModelsTextModel() }
        return nil
    }
}

/// Turns a long text into translated text, one piece at a time.
@MainActor
protocol TextTranslator {
    func translate(_ text: String) async throws -> String
}
```

- [ ] **Step 2: Write `FoundationModelsTextModel.swift`**

Notes:
- Each request gets a new `LanguageModelSession`. Chunks are independent, and a session's history would use up the small context.
- `snapshot.content` is the whole answer so far, as a `String`.
- `contextSize` is back-deployed to macOS 26 (4096 tokens there).
- Errors become `WriterError`, so the writer and the sheet never import FoundationModels.

```swift
import Foundation
import FoundationModels

/// Apple's on-device language model (Apple Intelligence).
@available(macOS 26, *)
@MainActor
final class FoundationModelsTextModel: TextModel {
    private let model = SystemLanguageModel.default

    var availability: TextModelAvailability {
        switch model.availability {
        case .available: return .available
        case .unavailable(.deviceNotEligible): return .unavailable("This Mac doesn't support Apple Intelligence.")
        case .unavailable(.appleIntelligenceNotEnabled): return .unavailable("Turn on Apple Intelligence in System Settings.")
        case .unavailable(.modelNotReady): return .unavailable("Apple Intelligence is still getting ready.")
        case .unavailable: return .unavailable("Apple Intelligence isn't available.")
        }
    }

    var contextTokens: Int { model.contextSize }

    func prewarm() {
        LanguageModelSession(model: model).prewarm()
    }

    func stream(instructions: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    // A new session per request: chunks are independent, and history would eat the context.
                    let session = LanguageModelSession(model: model, instructions: instructions)
                    for try await snapshot in session.streamResponse(to: prompt) {
                        continuation.yield(snapshot.content)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.writerError(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func writerError(_ error: Error) -> Error {
        guard let e = error as? LanguageModelSession.GenerationError else { return error }
        switch e {
        case .guardrailViolation, .refusal: return WriterError.declined
        case .unsupportedLanguageOrLocale: return WriterError.unsupportedLanguage
        case .exceededContextWindowSize: return WriterError.contextOverflow
        case .rateLimited, .concurrentRequests: return WriterError.busy
        case .assetsUnavailable: return WriterError.unavailable("Apple Intelligence is still getting ready.")
        default: return WriterError.failed(e.localizedDescription)
        }
    }
}
```

- [ ] **Step 3: Write `WriterPrompts.swift`**

```swift
import Foundation

/// What the writer tells the model.
enum WriterPrompts {
    static let common = """
        You edit text that will be read aloud. Reply with the edited text only: no comments, no quotes, no headings. \
        Keep the language of the text. Keep names, numbers and facts. Do not add new claims.
        """

    static let rewrite = common + " " + """
        Rewrite the text so it is easy to follow by ear: sentences of at most 20 words; no parentheses, links, \
        footnotes or list markers (turn lists into sentences); spell out abbreviations that are hard to say. \
        Keep the meaning.
        """

    static let fit = common + " " + """
        Rewrite the text to the requested length. To shorten it, leave out secondary details. \
        To lengthen it, explain what is already said more fully, without new facts.
        """

    static let abbreviations = """
        You prepare text for a speech synthesizer. Reply with the text only. Expand abbreviations and symbols \
        into the words a speaker would say (for example e.g., Dr., etc., &, /). Change nothing else.
        """

    static func text(_ passage: String) -> String { "Text:\n\(passage)" }

    /// `previous` is the word count of the last attempt that missed.
    static func fit(_ passage: String, words: Int, previous: Int?) -> String {
        var p = "Rewrite this text in about \(words) words."
        if let previous {
            p += " A previous attempt had \(previous) words, which is too \(previous > words ? "long" : "short")."
        }
        return p + "\n\n" + text(passage)
    }
}
```

- [ ] **Step 4: Regenerate and build**

This layer is tested through `SpeechWriter` (Task 9) and the integration test (Task 15).

Run: `xcodegen generate && xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build build 2>&1 | tail -3`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 9: SpeechWriter

**Files:**
- Create: `iSay/Writer/SpeechWriter.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
                       "Requires Apple Intelligence (macOS 26 or later).")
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/SpeechWriterTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `SpeechWriter.swift`**

Things to keep:
- `start` → `run` → `generate` runs in a `Task` on the main actor. The sheet watches `job`.
- Streaming: each chunk's partial answer is shown as `plan.join(done + [partial])`.
- After a stream ends, `Task.checkCancellation()` matters. A cancelled stream just ends, and without the check a half answer would count as finished.
- Fit to Time: each chunk gets its share of the words. A miss of more than 10% retries with the count it got, at most twice, and the closest attempt wins.
- Context overflow: the chunk is split into halves (`budget = tokens / 2`), up to two levels deep; after that the error is "too long".
- `translate(using:)` is called by the sheet (Task 13), because Apple only gives a `TranslationSession` to a view. `run()` therefore skips Translate jobs.
- `commit()` is the Replace result: the whole text with the passage replaced. `commit(asNewDraft: true)` gives the result alone.
- `init(model:)` has no default argument: a default would call a main-actor function from a nonisolated context.

```swift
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
            if #available(macOS 15, *) { return nil }
            return "Translation requires macOS 15 or later."
        case .rewriteForListening, .fitToTime:
            guard let model else { return "Requires Apple Intelligence (macOS 26 or later)." }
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
        guard let model else { throw WriterError.unavailable("Requires Apple Intelligence (macOS 26 or later).") }
        do {
            var last = ""
            for try await partial in model.stream(instructions: instructions, prompt: prompt(text)) {
                last = partial
                onPartial(partial)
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
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/SpeechWriterTests 2>&1 | tail -5`
Expected: PASS — all 12 tests pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 10: Undoable replace

**Files:**
- Modify: `iSay/Support/AppActions.swift`
- Modify: `iSay/Models/Draft.swift`
- Modify: `iSay/Views/ComposeView.swift:76-82`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/WriterUndoTests 2>&1 | tail -5`
Expected: FAIL — `replaceText` and `undoableReplace` don't exist yet.

- [ ] **Step 3: Add `undoableReplace` and the Edit-menu hook to `AppActions.swift`**

Replace the end of `struct AppActions`:

```swift
    var duplicateDraft: (() -> Void)?
    var deleteDraft: (() -> Void)?
}
```

with:

```swift
    var duplicateDraft: (() -> Void)?
    var deleteDraft: (() -> Void)?
    /// Edit ▸ Speech Writer; nil when there's no text to work on.
    var writer: WriterHooks?
}

/// Replaces the whole text so that Edit ▸ Undo brings the old text back.
@MainActor
func undoableReplace(_ text: Binding<String>, with new: String, action: String, undoManager: UndoManager?) {
    let old = text.wrappedValue
    guard new != old else { return }
    text.wrappedValue = new
    undoManager?.registerUndo(withTarget: UndoProxy.shared) { _ in
        undoableReplace(text, with: old, action: action, undoManager: undoManager)
    }
    undoManager?.setActionName(action)
}
```

`WriterHooks` comes in Task 12. Until then, comment out the `var writer` line, or do Task 12 Step 1 first.

- [ ] **Step 4: Use it in `ComposeView`**

Replace `ComposeView.replaceText(_:action:)`:

```swift
    /// Replaces the whole text in an undoable way.
    private func replaceText(_ new: String, action: String) {
        let old = text
        guard new != old else { return }
        text = new
        undoManager?.registerUndo(withTarget: UndoProxy.shared) { _ in replaceText(old, action: action) }
        undoManager?.setActionName(action)
    }
```

with:

```swift
    private func replaceText(_ new: String, action: String) {
        undoableReplace($text, with: new, action: action, undoManager: undoManager)
    }
```

- [ ] **Step 5: Add `DraftStore.replaceText` in `Draft.swift`**

Insert before `func delete(_ id: Draft.ID) {`:

```swift
    /// Replaces a draft's text so that Edit ▸ Undo brings the old text back.
    func replaceText(_ id: Draft.ID, with text: String, undoManager: UndoManager?, actionName: String) {
        guard let old = drafts.first(where: { $0.id == id })?.text, old != text else { return }
        update(id, text: text)
        undoManager?.registerUndo(withTarget: self) { store in
            store.replaceText(id, with: old, undoManager: undoManager, actionName: actionName)
        }
        undoManager?.setActionName(actionName)
    }
```

- [ ] **Step 6: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/WriterUndoTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 11: Selection-aware editor

**Files:**
- Create: `iSay/Writer/EditorSelection.swift`
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Write the failing tests**

Append to `iSayTests/WriterTests.swift`:

```swift
@MainActor
final class EditorSelectionTests: XCTestCase {
    func testSelectionIsKeptAsOffsets() {
        let selection = EditorSelection()
        let text = "Hello, world"
        selection.set(text.range(of: "world"), in: text)
        XCTAssertEqual(selection.offsets, 7..<12)
        XCTAssertEqual(selection.range(in: text).map { String(text[$0]) }, "world")
        XCTAssertNil(selection.range(in: "Hi"))   // out of bounds after the text shrank
    }

    func testEmptySelectionMeansTheWholeText() {
        let text = "abc"
        let target = WriterTarget(text: text, range: text.startIndex..<text.startIndex)
        XCTAssertNil(target.range)
        XCTAssertEqual(target.passage, "abc")
        XCTAssertEqual(target.applying("xyz"), "xyz")
    }
}
```

- [ ] **Step 2: Run them and see them fail**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/EditorSelectionTests 2>&1 | tail -5`
Expected: FAIL — build fails: the new types don't exist yet.

- [ ] **Step 3: Write `EditorSelection.swift`**

Why offsets: a `String.Index` belongs to one string value. Every keystroke makes a new value, and Replace makes a new text. UTF-16 offsets checked against the length stay safe.

Why a class: only `SelectableTextEditor` reads `offsets` while rendering, so a cursor move redraws the editor and not the whole window. `ContentView` reads the selection only inside closures that run when an action starts.

```swift
import SwiftUI
import Observation

/// The editor's selection, kept as UTF-16 offsets so it stays valid when the text is reassigned.
/// Only the editor reads it while rendering, so moving the cursor doesn't redraw the window.
@MainActor
@Observable
final class EditorSelection {
    var offsets: Range<Int>?

    func range(in text: String) -> Range<String.Index>? {
        guard let o = offsets, o.upperBound <= text.utf16.count else { return nil }
        return String.Index(utf16Offset: o.lowerBound, in: text)..<String.Index(utf16Offset: o.upperBound, in: text)
    }

    func set(_ range: Range<String.Index>?, in text: String) {
        offsets = range.map { $0.lowerBound.utf16Offset(in: text)..<$0.upperBound.utf16Offset(in: text) }
    }
}

/// A text editor that reports its selection (macOS 15 and later; before that, Writer works on the whole text).
struct SelectableTextEditor: View {
    @Binding var text: String
    let selection: EditorSelection

    var body: some View {
        if #available(macOS 15, *) {
            TextEditor(text: $text, selection: Binding(
                get: {
                    selection.range(in: text).map {
                        $0.isEmpty ? TextSelection(insertionPoint: $0.lowerBound) : TextSelection(range: $0)
                    }
                },
                set: { new in
                    if case .selection(let r)? = new?.indices { selection.set(r, in: text) } else { selection.offsets = nil }
                }))
        } else {
            TextEditor(text: $text)
        }
    }
}
```

- [ ] **Step 4: Regenerate the project and run the tests**

Run: `xcodegen generate` (from the repo root; it picks up new files)

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test -only-testing:iSayTests/EditorSelectionTests 2>&1 | tail -5`
Expected: PASS — all tests in the class pass.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 12: Writer button, menu items and Fit to Time popover

**Files:**
- Create: `iSay/Writer/WriterButton.swift`

- [ ] **Step 1: Write `WriterButton.swift`**

- `WriterHooks` travels by environment to the buttons and by `AppActions` to the Edit menu. It is nil when there is no text or while reading aloud, which disables everything.
- `WriterMenuItems` is shared by the button and the Edit menu. Each item shows its unavailable reason as a tooltip.
- "Fit to Time…" from either place sets `writer.isAskingForDuration`. The visible `WriterButton` shows the popover anchored to itself.
- Hovering the button prewarms the model, once.

```swift
import SwiftUI

/// What the Writer button and the Edit ▸ Speech Writer menu need from the window; nil when there's no text.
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

/// The four actions, shared by the Writer button and the Edit menu.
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

/// The ✨ Writer menu button in the editors.
struct WriterButton: View {
    @Environment(SpeechWriter.self) private var writer
    @Environment(\.writerHooks) private var hooks

    var body: some View {
        @Bindable var writer = writer
        Menu {
            WriterMenuItems(writer: writer, hooks: hooks)
        } label: {
            Label("Writer", systemImage: "sparkles")
        }
        .fixedSize()
        .disabled(hooks == nil)
        .help("Rewrite, fit to time, spell out or translate the selection, or the whole text")
        .onHover { if $0 { writer.prewarm() } }
        .popover(isPresented: $writer.isAskingForDuration, arrowEdge: .bottom) {
            FitToTimePopover(currentSeconds: hooks?.passageSeconds() ?? 0, wpm: hooks?.wpm ?? SpeechRate.defaultWPM) { seconds in
                hooks?.run(.fitToTime(seconds: seconds))
            }
        }
    }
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
            Text("Fit to Time").font(.headline)
            HStack {
                TextField("m:ss", text: $field)
                    .frame(width: 70)
                    .monospacedDigit()
                    .onSubmit(readField)
                Stepper("Duration", value: $seconds, in: 5...3600, step: 5)
                    .labelsHidden()
                    .onChange(of: seconds) { field = TextStats.format(Double(seconds)) }
            }
            Text("Now ≈ \(TextStats.format(Double(currentSeconds))) at \(Int(wpm)) wpm → \(TextStats.format(Double(seconds)))")
                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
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
```

- [ ] **Step 2: Build**

If you commented out `var writer: WriterHooks?` in Task 10, restore it now.

Run: `xcodegen generate && xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build build 2>&1 | tail -3`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 13: Preview sheet

**Files:**
- Create: `iSay/Writer/WriterPreviewSheet.swift`

- [ ] **Step 1: Write `WriterPreviewSheet.swift`**

- Title row; while working, a "Writing… 2 of 5" label and a `MeterBar`.
- Before/After columns. Once done, `TextDiff` strikes removed words and tints inserted ones with the mode accent at 18%.
- Stats row: `142 → 109 words · 0:45 → 0:34 at 190 wpm · target 0:35`.
- Buttons: Listen/Stop, Cancel (Esc), Try Again, As New Draft (Teleprompter only), Replace (↩). While working, only Cancel and a running Listen are active.
- `PreviewSpeaker` has its own `AVSpeechSynthesizer`, so the main reader's highlighting and state stay untouched. A translation is read by the target language's counterpart voice.
- `TranslationRunner` is a no-op before macOS 15. From macOS 15 it opens the `translationTask` for the job's language pair and calls `writer.translate(using:)`. Try Again bumps `job.attempt`, and `.task(id:)` then invalidates the configuration, which reruns the session. An unsupported pair fails before any download prompt.

```swift
import SwiftUI
import AVFoundation
import Translation

/// Before / After for a speech-writer job, with Listen, Try Again and Replace.
struct WriterPreviewSheet: View {
    @Environment(SpeechWriter.self) private var writer
    @Environment(SpeechController.self) private var speech
    @Environment(\.modeTheme) private var theme
    let canMakeDraft: Bool
    let onReplace: (WriterCommit) -> Void
    let onNewDraft: (WriterCommit) -> Void
    @State private var speaker = PreviewSpeaker()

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
                Label(job.action.title, systemImage: "sparkles").font(.headline)
                Spacer()
                if case .working(let step, let count) = job.phase {
                    Text(count > 1 ? "Writing… \(step) of \(count)" : "Writing…").foregroundStyle(.secondary)
                }
            }
            if case .working(let step, let count) = job.phase {
                MeterBar(value: (Double(step) - 0.5) / Double(count))
            }
            HStack(alignment: .top, spacing: 12) {
                let texts = columns(job)
                column("Before", texts.before)
                column("After", texts.after)
            }
            stats(job)
            if case .failed(let error) = job.phase {
                Label(error.message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            if let note = job.note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            buttons(job)
        }
        .padding(20)
        .frame(minWidth: 720, idealWidth: 820, minHeight: 440, idealHeight: 540)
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
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            ScrollView {
                Text(text)
                    .font(.system(size: 15)).lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func stats(_ job: WriterJob) -> some View {
        let before = TextStats(job.target.passage), after = TextStats(job.result)
        var line = "\(before.words) → \(after.words) words · \(TextStats.format(before.duration(atWPM: job.wpm))) → \(TextStats.format(after.duration(atWPM: job.wpm))) at \(Int(job.wpm)) wpm"
        if case .fitToTime(let seconds) = job.action { line += " · target \(TextStats.format(Double(seconds)))" }
        return Text(line).font(.callout).monospacedDigit().foregroundStyle(.secondary)
    }

    private func buttons(_ job: WriterJob) -> some View {
        HStack {
            Button { speaker.toggle(listenUtterance(job)) } label: {
                Label(speaker.isSpeaking ? "Stop" : "Listen", systemImage: speaker.isSpeaking ? "stop.fill" : "play.fill")
            }
            .disabled(job.result.isEmpty || (job.isWorking && !speaker.isSpeaking))
            Spacer()
            Button("Cancel", role: .cancel) { writer.cancel() }
                .keyboardShortcut(.cancelAction)
            Button("Try Again") { speaker.stop(); writer.retry() }
                .disabled(job.isWorking)
            if canMakeDraft {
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
        if #available(macOS 15, *) {
            content.modifier(SessionModifier(writer: writer))
        } else {
            content
        }
    }

    @available(macOS 15, *)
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

@available(macOS 15, *)
private struct SessionTranslator: TextTranslator {
    let session: TranslationSession

    func translate(_ text: String) async throws -> String {
        try await session.translate(text).targetText
    }
}
```

- [ ] **Step 2: Build**

Run: `xcodegen generate && xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build build 2>&1 | tail -3`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 14: Wire it into the app

**Files:**
- Modify: `iSay/Views/ContentView.swift`
- Modify: `iSay/Views/ComposeView.swift`
- Modify: `iSay/Views/DraftsView.swift`
- Modify: `iSay/App/AppCommands.swift`
- Modify: `iSay/App/iSayApp.swift`

- [ ] **Step 1: Create the shared writer in `iSayApp.swift`**

Add `@State private var writer: SpeechWriter` under `@State private var prompter: PrompterController`. In `init()`, after `_prompter = …`, add:

```swift
        _writer = State(initialValue: SpeechWriter(model: TextModels.system()))
```

In the `WindowGroup`, add `.environment(writer)` after `.environment(prompter)`. Change `.commands { AppCommands(speech: speech) }` to:

```swift
        .commands { AppCommands(speech: speech, writer: writer) }
```

- [ ] **Step 2: Add Edit ▸ Speech Writer in `AppCommands.swift`**

Add `let writer: SpeechWriter` under `let speech: SpeechController`. Insert before `CommandGroup(before: .sidebar) {`:

```swift
        CommandGroup(after: .textEditing) {
            Menu("Speech Writer") {
                WriterMenuItems(writer: writer, hooks: actions?.writer)
            }
            .disabled(actions?.writer == nil)
        }
```

- [ ] **Step 3: Selection and Writer button in `ComposeView.swift`**

Add `let selection: EditorSelection` under `@Binding var favorites: Set<String>`. In `editor`, replace `TextEditor(text: $text)` with `SelectableTextEditor(text: $text, selection: selection)`; the modifiers stay. In `footer`, insert `WriterButton()` between the Clear button's `.disabled(text.isEmpty)` and `Spacer()`.

- [ ] **Step 4: Selection and Writer button in `DraftsView.swift`**

In `DraftEditorView`, add `let selection: EditorSelection` under `@Environment(\.openWindow) private var openWindow`. Replace the editor's opening:

```swift
                TextEditor(text: Binding(
                    get: { store.selected?.text ?? "" },
                    set: { store.update(draft.id, text: $0) }))
```

with:

```swift
                SelectableTextEditor(text: Binding(
                    get: { store.selected?.text ?? "" },
                    set: { store.update(draft.id, text: $0) }), selection: selection)
```

In `header(_:)`, insert `WriterButton()` right after `Spacer()`, before the first `stat`.

- [ ] **Step 5: State and views in `ContentView.swift`**

Under `@Environment(\.undoManager) private var undoManager` add:

```swift
    @Environment(SpeechWriter.self) private var writer
    @State private var selection = EditorSelection()
```

Pass the selection on: `ComposeView(text: $text, favorites: favoritesBinding, selection: selection)` and `DraftEditorView(selection: selection)`.

Replace `.onChange(of: mode) { speech.stop() }` with:

```swift
        .onChange(of: mode) {
            speech.stop()
            selection.offsets = nil
        }
        .onChange(of: store.selectedID) { selection.offsets = nil }
        .environment(\.writerHooks, writerHooks)
        .sheet(isPresented: Binding(get: { writer.job != nil }, set: { if !$0 { writer.cancel() } })) {
            WriterPreviewSheet(canMakeDraft: mode == .prompter, onReplace: commitWriter, onNewDraft: { commit in
                store.add(text: commit.text)
                if let code = commit.language { switchVoice(to: code) }
            })
            .environment(\.modeTheme, theme)
            .tint(theme.accent)
        }
```

- [ ] **Step 6: Actions and helpers in `ContentView.swift`**

In `actions`, change the last argument line to end with a comma, `deleteDraft: … : nil,`, and add `writer: writerHooks`. After the closing brace of `actions`, add:

```swift
    // MARK: Speech Writer

    private var writerWPM: Double { mode == .voices ? speech.wpm : prompter.wpm }

    /// nil when there's nothing to work on, or while reading aloud.
    private var writerHooks: WriterHooks? {
        let hasPassage = mode == .voices ? hasText : TextStats(store.selected?.text ?? "").words > 0
        guard hasPassage, speech.state == .idle else { return nil }
        let wpm = writerWPM
        return WriterHooks(
            run: { runWriter($0) },
            passageSeconds: { writerTarget().map { Int(TextStats($0.passage).duration(atWPM: wpm).rounded()) } ?? 0 },
            wpm: wpm)
    }

    /// The selection in the visible editor, or its whole text. Read only when an action runs.
    private func writerTarget() -> WriterTarget? {
        let current = mode == .voices ? text : (store.selected?.text ?? "")
        let target = WriterTarget(text: current, range: selection.range(in: current))
        return target.passage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : target
    }

    private func runWriter(_ action: WriterAction) {
        guard let target = writerTarget() else { return }
        speech.stop()
        writer.start(action, target: target, voiceLanguage: speech.selectedVoice?.language ?? "en-US", wpm: writerWPM)
    }

    private func commitWriter(_ commit: WriterCommit) {
        switch mode {
        case .voices:
            undoableReplace($text, with: commit.text, action: commit.actionName, undoManager: undoManager)
        case .prompter:
            if let id = store.selectedID {
                store.replaceText(id, with: commit.text, undoManager: undoManager, actionName: commit.actionName)
            }
        }
        selection.offsets = nil
        if let code = commit.language { switchVoice(to: code) }
    }

    /// After Translate: the same character in the new language, shown even if that language was turned off.
    private func switchVoice(to code: String) {
        guard let voice = VoiceMatcher.voice(for: speech.selectedVoice, language: code, in: speech.allVoices) else { return }
        if !speech.enabledLanguages.isEmpty { speech.enabledLanguages.insert(voice.language) }
        speech.selectedVoiceID = voice.id
    }
```

- [ ] **Step 7: Run the whole suite**

Run: `xcodegen generate && xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test 2>&1 | tail -5`
Expected: `** TEST SUCCEEDED **`, 24 old tests plus the new ones (the integration test from Task 15 isn't there yet).

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

### Task 15: Integration test and live check

**Files:**
- Modify: `iSayTests/WriterTests.swift`

- [ ] **Step 1: Add the real-model test**

Append:

```swift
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
```

It skips itself when Apple Intelligence is off or the Mac can't run it.

- [ ] **Step 2: Run the whole suite**

Run: `xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test 2>&1 | grep -E "Executed|SKIP|error"`
Expected: all tests pass. `FoundationModelsIntegrationTests` passes, or is reported as skipped.

- [ ] **Step 3: Launch and check by hand**

Run: `open build/Build/Products/Debug/iSay.app`

Check each of these and note any that fail:
1. Voices: the ✨ Writer button sits in the footer after Clear. Edit ▸ Speech Writer shows the same four items.
2. Select one sentence → Rewrite for Listening. The sheet streams After, then highlights changes. Replace changes only that sentence; ⌘Z brings it back with "Undo Rewrite for Listening".
3. Fit to Time…: the popover shows "Now ≈ m:ss at N wpm → m:ss", the stepper moves by 5 s, Fit runs, and the stats show the target.
4. Spell Out with `It costs $12.50 on 2026-12-09.` gives words, and Listen reads the result.
5. Translate To ▸ Italian: the result is Italian. Replace switches to an Italian voice (Eddy → Eddy if installed); with Italian turned off in Settings ▸ Languages, Italian is turned on.
6. Teleprompter: the button sits in the draft header. As New Draft creates and selects a new draft. Replace + ⌘Z works on the draft.
7. Esc closes the sheet and stops generation. Try Again re-runs.
8. With Apple Intelligence off: Rewrite and Fit are disabled and their tooltips give the reason; Spell Out works and shows the note "Abbreviations need Apple Intelligence."
9. While reading aloud, the Writer button and the menu are disabled.

- [ ] **Checkpoint (no commit).** The owner asked for no commits unless they ask. Leave the changes uncommitted and go on.

## Spec coverage

| Spec section | Task |
|---|---|
| Four actions, titles, scope | 2, 9 |
| Writer button, Edit ▸ Speech Writer, selection or whole text | 11, 12, 14 |
| Fit to Time popover (m:ss, 5 s step, default rounded down to 15 s) | 5, 12 |
| Preview sheet: streaming, diff, stats, buttons, Listen | 4, 13 |
| Translate + voice switch + turning the language on | 7, 13, 14 |
| FM unavailable: tooltips, rule-only Spell Out, Translate on macOS 15 | 9, 12 |
| `TextModel`, FM implementation, prewarm | 8, 12 |
| Chunker, overflow split | 3, 9 |
| SpokenFormatter en/es/it and what it leaves alone | 6 |
| Fit to Time loop (10%, two retries, best attempt) | 5, 9 |
| Language detection, unsupported language | 7, 9 |
| Errors in the sheet | 2, 8, 9, 13 |
| Undo: Voices and drafts; As New Draft | 10, 14 |
| Tests: unit, real FM (skippable), live check | 2–11, 15 |
| macOS 14 minimum, `#available` gating, weak linking | 1, 8, 11, 13 |
