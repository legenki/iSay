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

    func testPatternIsMirroredLeftToRight() {
        let px = DraftIcon(seed: "mirror me").rgb()
        for y in 0..<16 { for x in 0..<16 { XCTAssertEqual(px[y * 16 + x], px[y * 16 + (15 - x)], "\(x),\(y)") } }
    }

    func testUsesTwoColorsFromTheAvatarPalette() {
        let icon = DraftIcon(seed: "colors")
        let used = Set(icon.rgb().compactMap { $0 })
        XCTAssertEqual(used, [icon.background, icon.ink])
    }

    func testDifferentSeedsLookDifferent() {
        let pictures = Set((0..<20).map { DraftIcon(seed: "seed \($0)").rgb().map { $0 ?? 1 } })
        XCTAssertGreaterThan(pictures.count, 15)
    }
}
