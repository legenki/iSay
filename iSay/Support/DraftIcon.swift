import CoreGraphics
import Foundation

/// The mascot of a teleprompter draft: a little radio or television with a face, on a tile shaped
/// and colored like the voice avatars (16 × 16, pixel-rounded corners, the same palette and eyes).
///
/// The seed is the draft's id, so renaming or editing a draft keeps its mascot.
struct DraftIcon {
    static let size = PixelAvatar.size

    enum Frame: Int, CaseIterable { case idle, blink }

    enum Model: CaseIterable {
        case classicTV, portableTV, roundTV, tableRadio, cathedralRadio, pocketRadio
    }

    let model: Model
    let background: UInt32
    let casing: UInt32
    let screen: UInt32
    let accent: UInt32

    private static let outline: UInt32 = 0x2A2233
    private static let cream: UInt32 = 0xF3EDE1

    init(seed: String) {
        var rng = SeededGenerator(seed: UInt64(Palette.hash(seed)))
        model = Model.allCases[rng.next(Model.allCases.count)]
        let pairs = Palette.voicePairs
        let i = Palette.index(for: seed)
        // Other colors of the palette, never the tile's own.
        let j = (i + 1 + rng.next(pairs.count - 1)) % pairs.count
        var k = (j + 2) % pairs.count
        if k == i { k = (k + 1) % pairs.count }
        background = PixelAvatar.mix(pairs[i].1, 0xFFFFFF, 0.12)
        casing = pairs[j].0
        screen = PixelAvatar.mix(pairs[k].1, 0xFFFFFF, 0.65)
        accent = PixelAvatar.mix(pairs[k].0, 0xFFFFFF, 0.1)
    }

    /// 0xRRGGBB per pixel, nil in the rounded corners.
    func rgb(_ frame: Frame = .idle) -> [UInt32?] {
        let n = Self.size
        var px = [UInt32?](repeating: background, count: n * n)
        // Every mascot stands on the bottom edge.
        let rows = model.art, top = n - rows.count
        for (y, row) in rows.enumerated() {
            for (x, cell) in row.enumerated() where cell != "." {
                px[(top + y) * n + x] = color(cell, frame)
            }
        }
        for (x, y) in [(0, 0), (1, 0), (0, 1), (n - 1, 0), (n - 2, 0), (n - 1, 1),
                       (0, n - 1), (1, n - 1), (0, n - 2), (n - 1, n - 1), (n - 2, n - 1), (n - 1, n - 2)] {
            px[y * n + x] = nil
        }
        return px
    }

    private func color(_ cell: Character, _ frame: Frame) -> UInt32 {
        switch cell {
        case "#": casing
        case "+": PixelAvatar.mix(casing, 0xFFFFFF, 0.3)
        case "-": PixelAvatar.mix(casing, Self.outline, 0.25)
        case "G": PixelAvatar.mix(casing, Self.outline, 0.55)
        case "S": screen
        case "s": PixelAvatar.mix(screen, Self.outline, 0.12)
        case "R": PixelAvatar.mix(screen, 0xD98078, 0.5)
        case "M": PixelAvatar.mix(0xC48474, Self.outline, 0.2)
        case "K": Self.cream
        case "C": accent
        // An eye is two pixels tall; closed, only the lower one stays dark.
        case "E" where frame == .blink: model == .tableRadio ? Self.cream : screen
        default: Self.outline
        }
    }

    func cgImage(_ frame: Frame = .idle) -> CGImage? {
        let n = Self.size
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        for (i, c) in rgb(frame).enumerated() {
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

private extension DraftIcon.Model {
    /// O outline, # casing (+ lit, - shaded), S screen (s shaded), E and e an eye, M mouth, R blush,
    /// G grille, K knob, C accent.
    var art: [String] {
        switch self {
        case .classicTV: [
            "....O......O....",
            ".....O....O.....",
            "......O..O......",
            "...OOOOOOOOOO...",
            "..O++++++++++O..",
            "..O#SSSSSS#K#O..",
            "..O#SESSES###O..",
            "..O#SeSSeS#K#O..",
            "..O#RSMMSR###O..",
            "..O#ssssss#G#O..",
            "..O----------O..",
            "...OOOOOOOOOO...",
            "....O......O....",
        ]
        case .portableTV: [
            "......OOOO......",
            "......O..O......",
            "...OOOOOOOOOO...",
            "..O++++++++++O..",
            "..O#SSSSSSSS#O..",
            "..O#SSESSESS#O..",
            "..O#SSeSSeSS#O..",
            "..O#SRSMMSRS#O..",
            "..O#ssssssss#O..",
            "..O#K#K##GGG#O..",
            "..O----------O..",
            "...OOOOOOOOOO...",
            "....O......O....",
        ]
        case .roundTV: [
            ".......CC.......",
            ".......OO.......",
            ".....OOOOOO.....",
            "...OO++++++OO...",
            "..O##SSSSSS##O..",
            "..O#SSESSESS#O..",
            "..O#SSeSSeSS#O..",
            "..O#SRSMMSRS#O..",
            "..O##ssssss##O..",
            "...OO------OO...",
            ".....OOOOOO.....",
            "......O##O......",
            "....OOOOOOOO....",
        ]
        case .tableRadio: [
            "............C...",
            "............O...",
            "............O...",
            "...OOOOOOOOOO...",
            "..O++++++++++O..",
            "..O#SSSSSCSS#O..",
            "..O##########O..",
            "..O#KE####EK#O..",
            "..O#Ke####eK#O..",
            "..O###GGGG###O..",
            "..O----------O..",
            "...OOOOOOOOOO...",
            "....O......O....",
        ]
        case .cathedralRadio: [
            "......OOOO......",
            "....OO++++OO....",
            "...O+#SSSS#+O...",
            "...O#SSSSSS#O...",
            "...O#SESSES#O...",
            "...O#SeSSeS#O...",
            "...O#RSMMSR#O...",
            "...O########O...",
            "...O#GG##GG#O...",
            "...O#K#CC#K#O...",
            "...O--------O...",
            "..OOOOOOOOOOOO..",
        ]
        case .pocketRadio: [
            "...........C....",
            "...........O....",
            "...........O....",
            "....OOOOOOOO....",
            "...O++++++++O...",
            "...O#SSSSSS#O...",
            "...O#SESSES#O...",
            "...O#SeSSeS#O...",
            "...O#RSMMSR#O...",
            "...O########O...",
            "...O#G#G#GK#O...",
            "...O#G#G#G##O...",
            "...O--------O...",
            "....OOOOOOOO....",
        ]
        }
    }
}
