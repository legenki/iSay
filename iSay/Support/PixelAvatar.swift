import CoreGraphics
import Foundation

/// A 16×16 pixel-art portrait of a voice, with talking and blinking frames.
///
/// The portrait is generated from the voice name, so a voice always looks the same
/// (in every language) and new voices get a character without any artwork.
/// The same generator feeds the Figma "Pixel Avatars" page.
struct PixelAvatar {
    static let size = 16

    enum Frame: Int, CaseIterable {
        case idle, half, open, wide, blink
        var name: String { ["Idle", "Talk 1", "Talk 2", "Talk 3", "Blink"][rawValue] }
    }

    /// The mouth sequence played while a voice speaks, one step per `talkStep` seconds.
    static let talkCycle: [Frame] = [.half, .open, .wide, .open, .half, .idle, .open, .wide, .half, .idle]
    static let talkStep: TimeInterval = 0.11

    enum Gender { case female, male, unknown }

    enum Role: UInt8, CaseIterable {
        case clear, background, outline, skin, skinShade, hair, hairLight, eye, mouth, tongue, lip,
             shirt, shirtShade, blush, accent, accentShade, glasses
    }

    enum Hair: String, CaseIterable { case short, spiky, curly, cap, bald, long, bob, bun }
    enum FacialHair { case none, mustache, beard }

    struct Traits: Equatable {
        var gender: Gender
        var hair: Hair
        var hairColor: UInt32
        var skin: UInt32
        var glasses = false
        var facialHair: FacialHair = .none
        var earrings = false
        var blush = false
    }

    let name: String
    let traits: Traits
    /// 0xRRGGBB per role, indexed by `Role.rawValue`.
    let colors: [UInt32]
    private let base: [Role]

    init(name: String, gender: Gender) {
        self.name = name
        let traits = Self.traits(name: name, gender: gender)
        self.traits = traits
        colors = Self.colors(name: name, traits: traits)
        base = Self.compose(traits)
    }

    // MARK: - Pixels

    /// Roles of all 256 pixels, row by row from the top.
    func pixels(_ frame: Frame) -> [Role] {
        var p = base
        func set(_ x: Int, _ y: Int, _ r: Role) { p[y * Self.size + x] = r }
        if frame == .blink {
            for x in [6, 9] { set(x, 8, .eye) }   // the row above keeps skin (or the glasses rim)
        } else {
            for x in [6, 9] { set(x, 7, .eye); set(x, 8, .eye) }
        }
        switch frame {
        case .idle, .blink:
            set(7, 10, .lip); set(8, 10, .lip)
        case .half:
            set(7, 10, .mouth); set(8, 10, .mouth)
        case .open:
            set(7, 10, .mouth); set(8, 10, .mouth); set(7, 11, .tongue); set(8, 11, .tongue)
        case .wide:
            for x in 6...9 { set(x, 10, .mouth) }
            set(7, 11, .tongue); set(8, 11, .tongue)
        }
        return p
    }

    /// 0xRRGGBB per pixel, nil where the sprite is transparent (its pixel-rounded corners).
    func rgb(_ frame: Frame) -> [UInt32?] {
        pixels(frame).map { $0 == .clear ? nil : colors[Int($0.rawValue)] }
    }

    func cgImage(_ frame: Frame) -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: Self.size * Self.size * 4)
        for (i, c) in rgb(frame).enumerated() {
            guard let c else { continue }
            bytes[i * 4] = UInt8((c >> 16) & 0xFF)
            bytes[i * 4 + 1] = UInt8((c >> 8) & 0xFF)
            bytes[i * 4 + 2] = UInt8(c & 0xFF)
            bytes[i * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: Self.size, height: Self.size, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: Self.size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    // MARK: - Character

    private static let knownGenders: [String: Gender] = [
        "Eddy": .male, "Flo": .female, "Grandma": .female, "Grandpa": .male, "Reed": .male,
        "Rocko": .male, "Sandy": .female, "Shelley": .female, "Junior": .male, "Fred": .male,
        "Ralph": .male, "Kathy": .female, "Albert": .male,
    ]

    static let skinTones: [UInt32] = [0xF6D3BA, 0xEDBE9C, 0xD39C76, 0xA9714F, 0x744A35]
    static let hairColors: [UInt32] = [0x2E2433, 0x4E3427, 0x7A4E30, 0xD8A85A, 0xA8442E, 0x6B4A7A]
    static let gray: UInt32 = 0xBEB8C6

    static func traits(name: String, gender: Gender) -> Traits {
        var rng = SeededGenerator(seed: UInt64(Palette.hash(name)))
        let gender = knownGenders[name] ?? (gender == .unknown ? (rng.chance(0.5) ? .female : .male) : gender)
        let female = gender == .female
        let pool: [Hair] = female ? [.long, .bob, .curly, .bun, .long] : [.short, .spiky, .curly, .cap, .short, .bald]
        var t = Traits(gender: gender,
                       hair: pool[rng.next(pool.count)],
                       hairColor: hairColors[rng.next(hairColors.count)],
                       skin: skinTones[rng.next(skinTones.count)])
        t.glasses = rng.chance(0.25)
        if female {
            t.earrings = rng.chance(0.45)
        } else {
            let roll = rng.next(10)
            t.facialHair = roll < 2 ? .mustache : roll < 4 ? .beard : .none
        }
        t.blush = female || rng.chance(0.3)
        if t.hair == .bald, t.hairColor == hairColors[3] { t.hairColor = hairColors[1] }

        switch name {
        case "Grandma":
            t.hair = .bun; t.hairColor = gray; t.glasses = true
        case "Grandpa":
            t.hair = .bald; t.hairColor = gray; t.glasses = true; t.facialHair = .beard
        case "Junior":
            t.hair = .spiky; t.facialHair = .none; t.glasses = false; t.blush = true
        case "Fred":
            t.hair = .short; t.facialHair = .mustache
        case "Rocko":
            t.hair = .cap; t.facialHair = .beard
        default: break
        }
        return t
    }

    private static func colors(name: String, traits t: Traits) -> [UInt32] {
        let i = Palette.index(for: name)
        let pairs = Palette.voicePairs
        let bg = mix(pairs[i].1, 0xFFFFFF, 0.12)
        let shirt = pairs[(i + 3) % pairs.count].0
        let accent = pairs[(i + 5) % pairs.count].0
        var c = [UInt32](repeating: 0, count: Role.allCases.count)
        func set(_ r: Role, _ v: UInt32) { c[Int(r.rawValue)] = v }
        set(.background, bg)
        set(.outline, 0x2A2233)
        set(.skin, t.skin)
        set(.skinShade, mix(t.skin, 0x5A3040, 0.22))
        set(.hair, t.hairColor)
        set(.hairLight, mix(t.hairColor, 0xFFFFFF, 0.3))
        set(.eye, 0x1E1A24)
        set(.mouth, 0x5B2333)
        set(.tongue, 0xD9707C)
        set(.lip, mix(t.skin, 0x8A3A48, 0.45))
        set(.shirt, shirt)
        set(.shirtShade, mix(shirt, 0x1E1A24, 0.25))
        set(.blush, mix(t.skin, 0xE0707A, 0.4))
        set(.accent, t.earrings ? 0xE3B654 : accent)
        set(.accentShade, mix(accent, 0x1E1A24, 0.25))
        let rims: [UInt32] = [0x8A5A34, 0xB0484A, 0x3C4A7A, 0xC9A04E]
        set(.glasses, rims[Int(Palette.hash(name + "rims") % UInt32(rims.count))])
        return c
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) }
        var out: UInt32 = 0
        for s: UInt32 in [16, 8, 0] {
            let v = ch(a, s) * (1 - t) + ch(b, s) * t
            out |= UInt32(v.rounded()) << s
        }
        return out
    }

    // MARK: - Layers

    private static func compose(_ t: Traits) -> [Role] {
        var p = [Role](repeating: .background, count: size * size)
        func apply(_ layer: [String]) {
            for (y, row) in layer.enumerated() {
                for (x, ch) in row.enumerated() {
                    if let r = roleForChar[ch] { p[y * size + x] = r }
                }
            }
        }
        apply(Layers.base)
        apply(Layers.hair[t.hair]!)
        switch t.facialHair {
        case .none: break
        case .mustache: apply(Layers.mustache)
        case .beard: apply(Layers.beard); apply(Layers.mustache)
        }
        if t.glasses { apply(Layers.glasses) }
        if t.earrings { apply(Layers.earrings) }
        if t.blush { p[9 * size + 5] = .blush; p[9 * size + 10] = .blush }
        // Pixel-rounded corners.
        for (x, y) in [(0, 0), (1, 0), (0, 1), (15, 0), (14, 0), (15, 1),
                       (0, 15), (1, 15), (0, 14), (15, 15), (14, 15), (15, 14)] {
            p[y * size + x] = .clear
        }
        return p
    }

    static let roleForChar: [Character: Role] = [
        "O": .outline, "S": .skin, "s": .skinShade, "H": .hair, "h": .hairLight,
        "C": .shirt, "c": .shirtShade, "A": .accent, "a": .accentShade, "G": .glasses,
        "B": .background,
    ]

    /// Character grids, 16 × 16. "." keeps whatever is underneath.
    enum Layers {
        static let base = [
            "................",
            "................",
            "................",
            ".....OOOOOO.....",
            "....OSSSSSSO....",
            "...OSSSSSSSSO...",
            "...OSSSSSSSSO...",
            "..OSSSSSSSSSSO..",
            "..OsSSSSSSSSsO..",
            "...OSSSSSSSsO...",
            "...OSSSSSSSsO...",
            "....OSSSSSsO....",
            ".....OssssO.....",
            "...OOCCssCCOO...",
            "..OcCCCCCCCCcO..",
            ".OcCCCCCCCCCCcO.",
        ]

        static let hair: [Hair: [String]] = [
            .short: [
                "................",
                "................",
                ".....OOOOOO.....",
                "....OHHHHhHO....",
                "...OHHHHHHhHO...",
                "...OHHHHHHHHO...",
                "...OH......HO...",
            ],
            .spiky: [
                "....O.O.O.O.....",
                "...OHOHOHOhO....",
                "...OHHHHHHhHO...",
                "...OHHHHHHHHO...",
                "...OHHHHHHHHO...",
                "...OHHHHHHHHO...",
                "...OH......HO...",
            ],
            .curly: [
                "................",
                ".....OOOOOO.....",
                "...OOHHhHHHOO...",
                "..OHHHHHHHhHHO..",
                "..OHhHHHHHHHHO..",
                "..OHHHHHHHHHHO..",
                "..OHHH.HH.HHHO..",
                "..OHH......HHO..",
                "..OHH......HHO..",
                "...OH......HO...",
            ],
            .cap: [
                "................",
                "................",
                ".....OOOOOO.....",
                "....OAAAAAAO....",
                "...OAAAAAAAAO...",
                "...OAAAAAAAAOOO.",
                "...OaaaaaaaaaaaO",
                "...OH......HOOO.",
            ],
            .bald: [
                "................",
                "................",
                "................",
                "................",
                "................",
                "..OH........HO..",
                "..OHH......HHO..",
                "..OHH......HHO..",
                "..OH........HO..",
            ],
            .long: [
                "................",
                "................",
                ".....OOOOOO.....",
                "....OHHHHHhO....",
                "...OHHHHHHHhO...",
                "..OHHHHHHHHHHO..",
                "..OHHH....HHHO..",
                "..OH........HO..",
                "..OH........HO..",
                "..OH........HO..",
                "..OHH......HHO..",
                "..OHHH....HHHO..",
                "..OHHHO..OHHHO..",
                "..OHHO....OHHO..",
                "..OOO......OOO..",
            ],
            .bob: [
                "................",
                "................",
                ".....OOOOOO.....",
                "....OHHHHHhO....",
                "...OHHHHHHHhO...",
                "..OHHHHHHHHHHO..",
                "..OHHHHH...HHO..",
                "..OHH......HHO..",
                "..OHH......HHO..",
                "..OHH......HHO..",
                "..OOO......OOO..",
            ],
            .bun: [
                "......OOOO......",
                ".....OHHhHO.....",
                "....OOHHHHOO....",
                "....OHHHHHhO....",
                "...OHHHHHHHHO...",
                "...OHHH..HHHO...",
                "...OH......HO...",
            ],
        ]

        static let mustache = [
            "................", "................", "................", "................",
            "................", "................", "................", "................",
            "................",
            "......HHHH......",
        ]

        static let beard = [
            "................", "................", "................", "................",
            "................", "................", "................", "................",
            "................",
            "...OH......HO...",
            "....HH....HH....",
            "....OHH..HHO....",
            ".....OHHHHO.....",
            "......OOOO......",
        ]

        static let glasses = [
            "................", "................", "................", "................",
            "................", "................",
            "................",
            "....GG.GG.GG....",
            ".....G.GG.G.....",
        ]

        static let earrings = [
            "................", "................", "................", "................",
            "................", "................", "................", "................",
            "................",
            "...A........A...",
        ]

        static var all: [[String]] { [base, mustache, beard, glasses, earrings] + Hair.allCases.map { hair[$0]! } }
    }
}

/// SplitMix64: small, stable across launches and OS versions (unlike `Hasher`).
struct SeededGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func nextUInt64() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func next(_ n: Int) -> Int { Int(nextUInt64() % UInt64(n)) }
    mutating func chance(_ p: Double) -> Bool { Double(nextUInt64() % 10_000) / 10_000 < p }
}
