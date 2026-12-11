import XCTest
@testable import iSay

@MainActor
final class PrompterTests: XCTestCase {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("drafts-\(UUID().uuidString).json")
    }

    func testDraftTitleUsesFirstNonEmptyLine() {
        XCTAssertEqual(Draft(text: "\n\n  Привет мир  \nвторая").title, "Привет мир")
        XCTAssertEqual(Draft(text: "   ").title, "Untitled")
        XCTAssertEqual(Draft(text: String(repeating: "а", count: 80)).title.count, 48)
    }

    func testDraftStoreSeedsWelcomeAndRoundTrips() throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = DraftStore(url: url)
        XCTAssertEqual(store.drafts.count, 1, "empty store starts with a welcome draft")
        let d = store.add(text: "Речь на конференции")
        store.update(d.id, text: "Речь на конференции, версия 2")
        store.saveNow()

        let reloaded = DraftStore(url: url)
        XCTAssertEqual(reloaded.drafts.count, 2)
        XCTAssertTrue(reloaded.drafts.contains { $0.text == "Речь на конференции, версия 2" })

        reloaded.delete(d.id)
        XCTAssertEqual(reloaded.drafts.count, 1)
    }

    func testScrollSpeedMatchesReadingPace() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        p.load(Array(repeating: "слово", count: 120).joined(separator: " "))
        p.contentHeight = 1200
        p.wpm = 120                    // 120 words at 120 wpm → 60 s for 1200 pt
        XCTAssertEqual(p.pointsPerSecond, 20, accuracy: 0.001)
        XCTAssertEqual(p.remaining, 60, accuracy: 0.001)
    }

    func testPositionIsKeptWhenFontSizeChangesLayout() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        p.load("a b c")
        p.contentHeight = 1000
        p.offset = 250
        p.contentHeight = 2000
        XCTAssertEqual(p.offset, 500, accuracy: 0.001)
        XCTAssertEqual(p.progress, 0.25, accuracy: 0.001)
    }

    func testJumpIsClamped() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        p.load("a b c")
        p.contentHeight = 300
        p.jump(lines: -5)
        XCTAssertEqual(p.offset, 0)
        p.jump(lines: 100)
        XCTAssertEqual(p.offset, 300)
    }

    func testRemoteRoutingRequiresToken() {
        let t = "abc12345"
        XCTAssertEqual(RemoteServer.route(for: "GET /abc12345/ HTTP/1.1\r\nHost: x\r\n\r\n", token: t), .page)
        XCTAssertEqual(RemoteServer.route(for: "GET /abc12345/cmd/toggle HTTP/1.1\r\n\r\n", token: t), .command("toggle"))
        XCTAssertEqual(RemoteServer.route(for: "GET /abc12345/cmd/rm-rf HTTP/1.1\r\n\r\n", token: t), .notFound)
        XCTAssertEqual(RemoteServer.route(for: "GET /wrong/cmd/toggle HTTP/1.1\r\n\r\n", token: t), .forbidden)
        XCTAssertEqual(RemoteServer.route(for: "GET / HTTP/1.1\r\n\r\n", token: t), .forbidden)
    }

    /// The app sandbox only allows incoming connections, so here we check the server starts and builds a LAN URL;
    /// actual HTTP traffic is checked against the running app.
    func testRemoteServerStartsWithTokenURL() async throws {
        let server = RemoteServer(token: "tok12345")
        let url: URL? = await withCheckedContinuation { c in server.start { c.resume(returning: $0) } }
        defer { server.stop() }
        let u = try XCTUnwrap(url)
        XCTAssertEqual(u.path, "/tok12345")
        XCTAssertNotNil(u.port)
    }

    func testQRCodeImage() {
        XCTAssertNotNil(QRCode.image(for: "http://192.168.1.2:5000/abc/"))
    }
}

@MainActor
final class VoicePrompterTests: XCTestCase {
    func testTextLayoutFindsLinesAndCharacters() {
        let view = PrompterTextNSView()
        let text = "первая строка\nвторая строка\nтретья строка"
        let height = view.configure(text: text, fontSize: 40, color: .white, width: 2000,
                                    highlight: nil, highlightColor: .clear)
        XCTAssertNotNil(height)
        let ns = text as NSString
        let y1 = view.lineTop(for: ns.range(of: "первая"))!
        let y2 = view.lineTop(for: ns.range(of: "вторая"))!
        let y3 = view.lineTop(for: ns.range(of: "третья"))!
        XCTAssertEqual(y1, 0, accuracy: 0.5)
        XCTAssertGreaterThan(y2, y1)
        XCTAssertEqual(y3 - y2, y2 - y1, accuracy: 0.5, "lines are evenly spaced")
        XCTAssertEqual(view.characterIndex(atY: y2), ns.range(of: "вторая").location)
        XCTAssertNil(view.configure(text: text, fontSize: 40, color: .white, width: 2000,
                                    highlight: NSRange(location: 0, length: 6), highlightColor: .red),
                     "highlight alone doesn't relayout")
    }

    func testVoiceModeUsesVoicePace() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let speech = SpeechController(defaults: defaults)
        let p = PrompterController(speech: speech, defaults: defaults)
        p.voiceMode = true
        speech.wpm = 200
        XCTAssertEqual(p.effectiveWPM, 200)
        p.faster()
        XCTAssertEqual(speech.wpm, 210)
        XCTAssertEqual(p.wpm, 210, "pace is remembered for the next start")
        p.voiceMode = false
        XCTAssertEqual(p.effectiveWPM, 210)
        XCTAssertFalse(PrompterController(defaults: defaults).isVoiced, "no voice without a speech engine")
    }

    func testPauseResumeAndCloseControlTheVoice() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let speech = SpeechController(defaults: defaults)
        let p = PrompterController(speech: speech, defaults: defaults)
        p.voiceMode = true
        p.countdownEnabled = false
        p.load("Первая фраза для проверки. Вторая фраза для проверки.")
        p.contentHeight = 200

        p.begin()
        XCTAssertEqual(p.phase, .running)
        XCTAssertEqual(speech.state, .speaking)
        XCTAssertEqual(speech.spokenText, p.text)

        p.togglePause()
        XCTAssertEqual(p.phase, .paused)
        XCTAssertEqual(speech.state, .paused)

        p.togglePause()
        XCTAssertEqual(p.phase, .running)
        XCTAssertEqual(speech.state, .speaking)

        p.close()
        XCTAssertEqual(p.phase, .idle)
        XCTAssertEqual(speech.state, .idle)
    }
}
