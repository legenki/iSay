import SwiftUI

enum PrompterTheme: String, CaseIterable, Identifiable {
    /// The color of the draft's own icon.
    case draft, night, paper, contrast

    var id: String { rawValue }
    var title: String {
        switch self {
        case .draft: "Draft Color"
        case .night: "Night"
        case .paper: "Paper"
        case .contrast: "High Contrast"
        }
    }

    /// The theme's colors; `tile` is the draft's color (0xRRGGBB).
    func colors(tile: UInt32) -> PrompterColors {
        switch self {
        case .draft: PrompterColors(background: Color(hex: tile), foreground: Paper.outline, highlight: .white.opacity(0.45), scheme: .light)
        case .night: PrompterColors(background: Color(hex: 0x1F1A17), foreground: Color(hex: 0xEDE6D6), highlight: Color(hex: 0xA99BC4).opacity(0.35), scheme: .dark)
        case .paper: PrompterColors(background: Color(hex: 0xF3EDE1), foreground: Color(hex: 0x2B2622), highlight: Color(hex: 0x7D6E99).opacity(0.28), scheme: .light)
        case .contrast: PrompterColors(background: .black, foreground: .white, highlight: Color(hex: 0xD9B08C).opacity(0.4), scheme: .dark)
        }
    }
}

struct PrompterColors {
    let background: Color
    let foreground: Color
    /// Behind the word being spoken.
    let highlight: Color
    let scheme: ColorScheme
}
