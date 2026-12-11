import AppKit
import CoreGraphics

/// The pixel icon of a teleprompter draft: a generated symbol on a tile shaped and colored like
/// the voice avatars (16 × 16, pixel-rounded corners, the same palette).
///
/// The symbol is a mirrored 5 × 5 pattern from minidenticons (MIT, Laurent Payot), as the
/// enigma-terminal sigils draw it; here each of its cells is 2 × 2 pixels, centered on the tile.
/// The seed is the draft's id, so renaming or editing a draft keeps its icon.
struct DraftIcon {
    static let size = PixelAvatar.size
    let background: UInt32
    let ink: UInt32
    /// Cells of the 5 × 5 pattern as (column, row).
    let cells: [(x: Int, y: Int)]

    init(seed: String) {
        let value = Self.hash(seed)
        var cells: [(x: Int, y: Int)] = []
        for index in 0..<25 where value & (1 << UInt32(index % 15)) != 0 {
            cells.append((index > 14 ? 7 - index / 5 : index / 5, index % 5))
        }
        self.cells = cells.isEmpty ? [(2, 2)] : cells

        let pairs = Palette.voicePairs
        let i = Palette.index(for: seed)
        background = PixelAvatar.mix(pairs[i].1, 0xFFFFFF, 0.12)
        // Another color of the palette, never the tile's own, darkened toward the avatar outline so it reads on the tile.
        let j = (i + 1 + Int(value % UInt32(pairs.count - 1))) % pairs.count
        ink = PixelAvatar.mix(pairs[j].0, 0x2A2233, 0.4)
    }

    /// minidenticons' hash, with JavaScript's int32 arithmetic.
    private static func hash(_ seed: String) -> UInt32 {
        var hash: Int64 = 5
        for unit in seed.utf16 {
            hash = Int64(Int32(truncatingIfNeeded: hash) ^ Int32(unit)) * -5
        }
        return UInt32(truncatingIfNeeded: hash) >> 2
    }

    /// 0xRRGGBB per pixel, nil in the rounded corners.
    func rgb() -> [UInt32?] {
        let n = Self.size
        var px = [UInt32?](repeating: background, count: n * n)
        for cell in cells {
            for dy in 0..<2 { for dx in 0..<2 { px[(3 + cell.y * 2 + dy) * n + 3 + cell.x * 2 + dx] = ink } }
        }
        for (x, y) in [(0, 0), (1, 0), (0, 1), (n - 1, 0), (n - 2, 0), (n - 1, 1),
                       (0, n - 1), (1, n - 1), (0, n - 2), (n - 1, n - 1), (n - 2, n - 1), (n - 1, n - 2)] {
            px[y * n + x] = nil
        }
        return px
    }

    func cgImage() -> CGImage? {
        let n = Self.size
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        for (i, c) in rgb().enumerated() {
            guard let c else { continue }
            bytes[i * 4] = UInt8((c >> 16) & 0xFF)
            bytes[i * 4 + 1] = UInt8((c >> 8) & 0xFF)
            bytes[i * 4 + 2] = UInt8(c & 0xFF)
            bytes[i * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
