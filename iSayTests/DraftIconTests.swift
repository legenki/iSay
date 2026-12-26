import XCTest
@testable import iSay

final class DraftIconTests: XCTestCase {
    private let corners = [(0, 0), (1, 0), (0, 1), (15, 0), (14, 0), (15, 1),
                           (0, 15), (1, 15), (0, 14), (15, 15), (14, 15), (15, 14)]

    func testSameSeedSamePicture() {
        XCTAssertEqual(DraftIcon(seed: "abc").rgb(), DraftIcon(seed: "abc").rgb())
    }

    func testHasTheAvatarSizeAndRoundedCorners() {
        let px = DraftIcon(seed: "draft").rgb()
        XCTAssertEqual(px.count, PixelAvatar.size * PixelAvatar.size)
        for (x, y) in corners { XCTAssertNil(px[y * 16 + x], "corner \(x),\(y)") }
        XCTAssertNotNil(px[8 * 16])   // left edge, mid-height: background, not clear
    }

    func testBlinkClosesBothEyesOnEveryModel() {
        var seen = Set<DraftIcon.Model>()
        for n in 0..<60 {
            let icon = DraftIcon(seed: "seed \(n)")
            seen.insert(icon.model)
            let open = icon.rgb(), closed = icon.rgb(.blink)
            let changed = open.indices.filter { open[$0] != closed[$0] }
            XCTAssertEqual(changed.count, 2, "\(icon.model)")
            XCTAssertTrue(changed.allSatisfy { open[$0] == 0x2A2233 })
        }
        XCTAssertEqual(seen.count, DraftIcon.Model.allCases.count)
    }

    func testMascotStandsOnTheEdgeWithRoomAroundIt() {
        for n in 0..<60 {
            let icon = DraftIcon(seed: "seed \(n)")
            let px = icon.rgb()
            XCTAssertNotEqual(icon.casing, icon.background)
            XCTAssertTrue((0..<16).contains { px[15 * 16 + $0] == 0x2A2233 }, "\(icon.model) stands")
            for y in 1..<15 { for x in [0, 15] { if let c = px[y * 16 + x] { XCTAssertEqual(c, icon.background) } } }
        }
    }

    func testDifferentSeedsLookDifferent() {
        let pictures = Set((0..<20).map { DraftIcon(seed: "seed \($0)").rgb().map { $0 ?? 1 } })
        XCTAssertGreaterThan(pictures.count, 15)
    }
}
