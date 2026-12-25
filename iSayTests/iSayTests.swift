import XCTest
import AVFoundation
@testable import iSay

final class iSayTests: XCTestCase {
    func testSayCommandQuotesApostrophes() {
        let cmd = SayCommand.make(text: "It's fine", voiceName: "Milena", wpm: 190.4)
        XCTAssertEqual(cmd, "say -v 'Milena' -r 190 'It'\\''s fine'")
    }

    func testSayCommandWithoutVoice() {
        XCTAssertEqual(SayCommand.make(text: "hi", voiceName: nil, wpm: 200), "say -r 200 'hi'")
    }

    func testRateMappingHitsTablePointsAndClamps() {
        XCTAssertEqual(SpeechRate.utteranceRate(forWPM: 130), 0, accuracy: 0.0001)
        XCTAssertEqual(SpeechRate.utteranceRate(forWPM: 250), 0.5, accuracy: 0.0001)
        XCTAssertEqual(SpeechRate.utteranceRate(forWPM: 50), 0, accuracy: 0.0001)
        XCTAssertEqual(SpeechRate.utteranceRate(forWPM: 10_000), 0.7, accuracy: 0.0001)
    }

    func testRateMappingIsMonotonic() {
        var last: Float = -1
        for wpm in stride(from: 130.0, through: 360.0, by: 5) {
            let r = SpeechRate.utteranceRate(forWPM: wpm)
            XCTAssertGreaterThanOrEqual(r, last)
            last = r
        }
    }

    func testTextStats() {
        let s = TextStats("Привет, мир! Это тест.")
        XCTAssertEqual(s.words, 4)
        XCTAssertEqual(s.duration(atWPM: 120), 2, accuracy: 0.001)
        XCTAssertEqual(TextStats.format(75), "1:15")
        XCTAssertEqual(TextStats("   ").words, 0)
    }

    func testPaletteIsDeterministic() {
        XCTAssertEqual(Palette.index(for: "Milena"), Palette.index(for: "Milena"))
        XCTAssertTrue((0..<Palette.voicePairs.count).contains(Palette.index(for: "Samantha")))
    }

    /// The Save panel takes the file's extension from the content type.
    func testExportFormatsSaveWithTheirOwnExtension() {
        for format in ExportFormat.allCases {
            let ext = format.contentType.preferredFilenameExtension ?? ""
            XCTAssertEqual(ext == "aif" ? "aiff" : ext, format.fileExtension)
        }
    }

    func testExportWritesPlayableFiles() async throws {
        for format in ExportFormat.allCases {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("isay-test.\(format.fileExtension)")
            let u = AVSpeechUtterance(string: "Hello from iSay export test.")
            u.voice = AVSpeechSynthesisVoice(language: "en-US")
            try await AudioExporter().export(u, format: format, to: url)
            let file = try AVAudioFile(forReading: url)
            XCTAssertGreaterThan(Double(file.length) / file.fileFormat.sampleRate, 0.5, "\(format)")
            try? FileManager.default.removeItem(at: url)
        }
    }

    @MainActor
    func testEnabledLanguagesFilterVoicesAndKeepSelectionVisible() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let speech = SpeechController(defaults: defaults)
        let langs: Set<String> = ["en-US", "es-ES", "it-IT"]
        try XCTSkipIf(!langs.isSubset(of: Set(speech.allVoices.map(\.language))), "voices not installed")

        speech.selectedVoiceID = speech.allVoices.first { $0.language == "ru-RU" }?.id
        speech.enabledLanguages = langs
        XCTAssertFalse(speech.voices.isEmpty)
        XCTAssertTrue(speech.voices.allSatisfy { langs.contains($0.language) })
        XCTAssertFalse(speech.voices.contains { $0.language == "es-MX" }, "Mexican Spanish is a different locale")
        let selected = try XCTUnwrap(speech.selectedVoice)
        XCTAssertTrue(langs.contains(selected.language), "selection moves to a shown voice")

        XCTAssertEqual(SpeechController(defaults: defaults).enabledLanguages, langs, "setting is saved")
        speech.enabledLanguages = []
        XCTAssertEqual(speech.voices.count, speech.allVoices.count)
    }

    func testDuplicateVoicesKeepBestOne() {
        let voices = [
            VoiceInfo(id: "com.apple.voice.super-compact.en-US.Samantha", name: "Samantha", language: "en-US"),
            VoiceInfo(id: "com.apple.voice.compact.en-US.Samantha", name: "Samantha", language: "en-US"),
            VoiceInfo(id: "com.apple.eloquence.en-US.Eddy", name: "Eddy", language: "en-US"),
            VoiceInfo(id: "com.apple.eloquence.it-IT.Eddy", name: "Eddy", language: "it-IT"),
        ]
        let kept = Set(VoiceInfo.unique(voices).map(\.id))
        XCTAssertEqual(kept, ["com.apple.voice.compact.en-US.Samantha",
                              "com.apple.eloquence.en-US.Eddy", "com.apple.eloquence.it-IT.Eddy"])
    }

    func testSiriAndNeuralVoicesGetRealNames() {
        XCTAssertEqual(VoiceInfo.displayName(identifier: "com.apple.siri.natural.Luisa", systemName: "Voce 2"), "Luisa (Siri)")
        XCTAssertEqual(VoiceInfo.displayName(identifier: "com.apple.siri.natural.it-IT-D", systemName: "Voce 4"), "Siri 4")
        XCTAssertEqual(VoiceInfo.displayName(identifier: "com.apple.ttsbundle.gryphon-neural_Francesca_it-IT_premium", systemName: "Voce 2"), "Francesca")
        XCTAssertEqual(VoiceInfo.displayName(identifier: "com.apple.voice.compact.it-IT.Alice", systemName: "Alice"), "Alice")
    }

    func testPixelAvatarLayersAreSixteenWide() {
        for layer in PixelAvatar.Layers.all {
            XCTAssertLessThanOrEqual(layer.count, PixelAvatar.size)
            for row in layer { XCTAssertEqual(row.count, PixelAvatar.size, row) }
        }
    }

    func testPixelAvatarIsStableAndTalks() {
        let a = PixelAvatar(name: "Samantha", gender: .female)
        let b = PixelAvatar(name: "Samantha", gender: .female)
        XCTAssertEqual(a.pixels(.idle), b.pixels(.idle), "same name, same character")
        XCTAssertEqual(a.colors, b.colors)
        let frames = PixelAvatar.Frame.allCases.map { a.pixels($0) }
        XCTAssertEqual(Set(frames.map { $0.map(\.rawValue) }).count, frames.count, "every frame differs")
        XCTAssertEqual(a.pixels(.idle).count, 256)
        XCTAssertNotNil(a.cgImage(.open))
        XCTAssertEqual(PixelAvatar(name: "Grandpa", gender: .unknown).traits.hair, .bald)
    }

    func testDifferentVoicesLookDifferent() {
        let names = ["Alex", "Eddy", "Flo", "Fred", "Grandma", "Grandpa", "Junior", "Kathy",
                     "Ralph", "Reed", "Rocko", "Samantha", "Sandy", "Shelley", "Alice", "Mónica"]
        let looks = Set(names.map { PixelAvatar(name: $0, gender: .unknown).pixels(.idle).map(\.rawValue) + [UInt8(Palette.index(for: $0))] })
        XCTAssertEqual(looks.count, names.count)
    }
}

final class ShelfTests: XCTestCase {
    func testCapacityCountsWholeTiles() {
        XCTAssertEqual(Shelf.capacity(width: 48), 1)
        XCTAssertEqual(Shelf.capacity(width: 107), 1)
        XCTAssertEqual(Shelf.capacity(width: 108), 2)
        XCTAssertEqual(Shelf.capacity(width: 0), 1)
    }

    func testGuestTakesTheLastPlaceOnly() {
        XCTAssertEqual(Shelf.visible([1, 2, 3, 4, 5], capacity: 3, guest: 5), [1, 2, 5])
        XCTAssertEqual(Shelf.visible([1, 2, 3, 4, 5], capacity: 3, guest: 2), [1, 2, 3])
        XCTAssertEqual(Shelf.visible([1, 2, 3], capacity: 2, guest: 9), [1, 2], "a voice that was removed is ignored")
        XCTAssertEqual(Shelf.visible([Int](), capacity: 3, guest: nil), [])
    }

    func testFavoritesThenPreferredLanguageComeFirst() {
        let voices = [("a", "it-IT"), ("b", "en-GB"), ("c", "en-US"), ("d", "es-ES")]
            .map { VoiceInfo(id: $0.0, name: $0.0, language: $0.1) }
        XCTAssertEqual(Shelf.rank(voices, favorites: ["d"], language: "en-US").map(\.id), ["d", "c", "b", "a"])
    }

    func testFigureStaysOnThePixelGrid() {
        for w in stride(from: 900.0, through: 2000, by: 37) {
            let stage = StageMetrics.width(window: w)
            XCTAssertEqual(stage.truncatingRemainder(dividingBy: 16), 0)
            for h in stride(from: 540.0, through: 1200, by: 53) {
                let size = StageMetrics.figure(stage: stage, height: h)
                XCTAssertEqual(size.truncatingRemainder(dividingBy: 16), 0)
                XCTAssertLessThanOrEqual(size, stage)
                XCTAssertLessThanOrEqual(size, h - StageMetrics.header)
            }
        }
    }
}
