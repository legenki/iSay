import SwiftUI

/// Calm, muted colors used for voice orbs and accents (matches the Figma design).
enum Palette {
    static let accent = Color(hex: 0x7D6E99)
    static let accentDark = Color(hex: 0x5F5278)

    static let voicePairs: [(UInt32, UInt32)] = [
        (0x8C7BA8, 0xB39DB5), // lavender
        (0xC98B7A, 0xD9B08C), // terracotta
        (0x6F8FA8, 0x8DB3B0), // steel blue
        (0x7A9A7E, 0xA9BC8A), // sage
        (0xC9A36A, 0xC48474), // ochre
        (0x7D8FB3, 0x9A93B8), // slate
        (0xC28A9A, 0xD1A88F), // dusty rose
    ]

    /// Stable index for a voice name (FNV-1a), so a voice keeps its color between launches.
    static func index(for name: String) -> Int {
        Int(hash(name) % UInt32(voicePairs.count))
    }

    static func hash(_ name: String) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        for byte in name.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return hash
    }

    static func gradient(for name: String) -> LinearGradient {
        let pair = voicePairs[index(for: name)]
        return LinearGradient(colors: [Color(hex: pair.0), Color(hex: pair.1)],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func color(for name: String) -> Color {
        Color(hex: voicePairs[index(for: name)].0)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
