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
        XCTAssertEqual(RemoteServer.route(for: "GET /abc12345/state HTTP/1.1\r\n\r\n", token: t), .state)
        XCTAssertEqual(RemoteServer.route(for: "GET /wrong/state HTTP/1.1\r\n\r\n", token: t), .forbidden)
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

    func testRemoteStateDescribesThePrompter() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let draft = Draft(text: "Привет\n" + String(repeating: "слово ", count: 139))
        p.present(draft.text, title: draft.title, color: 0xBC8E7D, mascot: draft.mascotPNGs)
        p.wpm = 140
        p.contentHeight = 1000
        p.offset = 250
        XCTAssertEqual(p.remoteState.title, "Привет")
        XCTAssertEqual(p.remoteState.color, "#BC8E7D")
        XCTAssertEqual(p.remoteState.mascot.count, 2)
        XCTAssertEqual(p.remoteState.phase, "idle")
        XCTAssertEqual(p.remoteState.left, 45)
        XCTAssertEqual(p.remoteState.progress, 0.25, accuracy: 0.001)
        p.handle("mirror")
        p.handle("faster")
        XCTAssertTrue(p.remoteState.mirror)
        XCTAssertEqual(p.remoteState.wpm, 150)
    }

    func testRestartCountsDownAtOnceAndPairingStopsIt() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        defer { p.close() }
        p.present("один два три")
        p.handle("restart")
        XCTAssertEqual(p.remoteState.phase, "countdown")
        p.showsRemote = true
        XCTAssertEqual(p.phase, .idle)
    }

    func testPlaceSurvivesSeveralLayoutsInARow() {
        let view = PrompterTypesetter()
        let layout = PrompterLayout()
        let text = (1...60).map { "Sentence number \($0) of the script." }.joined(separator: " ")
        func configure(_ width: CGFloat) {
            _ = view.configure(text: text, fontSize: 40, color: .black, width: width, layout: layout)
        }
        configure(700)
        layout.position = layout.lines[8].top + 5
        let start = layout.position
        // The controller takes the new place only after the last layout.
        configure(1100)
        configure(500)
        configure(700)
        XCTAssertEqual(layout.takeMovedPosition() ?? 0, start, accuracy: 0.5)
    }

    func testLeavingTheScreenPausesTheScript() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        defer { p.close() }
        p.countdownEnabled = false
        p.present("один два три")
        p.contentHeight = 1000
        p.begin()
        p.suspend()
        XCTAssertEqual(p.phase, .paused)
        p.resume()
        XCTAssertEqual(p.phase, .paused, "it goes on when the reader says so")
    }

    func testDraggingTheTextStaysInsideIt() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        p.load("один два три")
        p.contentHeight = 300
        p.scroll(to: -40)
        XCTAssertEqual(p.offset, 0)
        p.scroll(to: 120)
        XCTAssertEqual(p.offset, 120)
        p.scroll(to: 900)
        XCTAssertEqual(p.offset, 300)
    }

    func testTheScriptWaitsWhileThePhoneIsConnected() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        defer { p.close() }
        p.countdownEnabled = false
        p.present("один два три")
        p.contentHeight = 1000
        p.begin()
        XCTAssertEqual(p.phase, .running)
        p.showsRemote = true
        XCTAssertEqual(p.phase, .paused)
        p.remote.onOpen?()
        XCTAssertFalse(p.showsRemote, "the code goes away once the phone is there")
        XCTAssertEqual(p.phase, .paused, "and the script starts from the phone")
    }

    func testQRCodeImage() {
        XCTAssertNotNil(QRCode.image(for: "http://192.168.1.2:5000/abc/"))
    }
}

@MainActor
final class PrompterLayoutTests: XCTestCase {
    private let text = "первая строка\nвторая строка\nтретья строка"

    func testLinesAreEvenlySpaced() {
        let layout = PrompterLayout(), view = PrompterTypesetter()
        XCTAssertNotNil(view.configure(text: text, fontSize: 40, color: .white, width: 2000, layout: layout))
        XCTAssertEqual(layout.lines.count, 3)
        XCTAssertEqual(layout.lines[0].top, 0, accuracy: 0.5)
        XCTAssertEqual(layout.lines[2].top - layout.lines[1].top, layout.lines[1].top - layout.lines[0].top, accuracy: 0.5)
        XCTAssertNil(view.configure(text: text, fontSize: 40, color: .white, width: 2000, layout: layout), "nothing changed")
    }

    /// Bigger text wraps differently, so the same share of the height would be another line.
    func testTheLineBeingReadStaysWhenTheTextIsLaidOutAgain() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let view = PrompterTypesetter()
        let script = String(repeating: "слово ", count: 60) + "\nконец\n" + String(repeating: "a\n", count: 20)
        p.load(script)
        p.contentHeight = view.configure(text: script, fontSize: 30, color: .white, width: 600, layout: p.layout)!
        let end = p.layout.lines.count - 21   // "конец", counted from the bottom
        p.offset = p.layout.lines[end].top
        p.contentHeight = view.configure(text: script, fontSize: 60, color: .white, width: 600, layout: p.layout)!
        XCTAssertEqual(p.offset, p.layout.lines[p.layout.lines.count - 21].top, accuracy: 0.5)
    }

    func testOnlyTheLineAtTheReadingPositionIsBright() {
        let lines = (0..<3).map { PrompterLayout.Line(top: CGFloat($0) * 50, height: 50) }
        let shown = lines.map { PrompterLayout.emphasis(of: $0, at: 75, past: 0.3, next: 0.6) }
        XCTAssertEqual(shown[0], 0.3, accuracy: 0.001)
        XCTAssertEqual(shown[1], 1, accuracy: 0.001)
        XCTAssertEqual(shown[2], 0.6, accuracy: 0.001)
    }

    func testPaceAndPause() {
        let p = PrompterController(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        p.countdownEnabled = false
        p.load("a b c")
        p.contentHeight = 300
        p.wpm = 295
        p.faster()
        XCTAssertEqual(p.wpm, 300)
        p.begin()
        XCTAssertEqual(p.phase, .running)
        p.togglePause()
        XCTAssertEqual(p.phase, .paused)
        p.close()
        XCTAssertEqual(p.phase, .idle)
    }

    #if os(iOS)
    func testOnlyThePartAroundTheReadingLineIsDrawn() {
        XCTAssertEqual(PrompterTextUIView.visible(at: 0, contentHeight: 0), 0..<0)
        XCTAssertEqual(PrompterTextUIView.visible(at: 0, contentHeight: 500), 0..<1)
        XCTAssertEqual(PrompterTextUIView.visible(at: 6000, contentHeight: 30_000), 7..<13)
        XCTAssertEqual(PrompterTextUIView.visible(at: 30_000, contentHeight: 30_000), 47..<50)
    }
    #endif
}
