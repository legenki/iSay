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
        case .draft: PrompterColors(background: Color(hex: tile), foreground: Paper.outline, scheme: .light)
        case .night: PrompterColors(background: Color(hex: 0x1F1A17), foreground: Color(hex: 0xEDE6D6), scheme: .dark)
        case .paper: PrompterColors(background: Color(hex: 0xF3EDE1), foreground: Color(hex: 0x2B2622), scheme: .light)
        case .contrast: PrompterColors(background: .black, foreground: .white, scheme: .dark)
        }
    }
}

struct PrompterColors {
    let background: Color
    let foreground: Color
    let scheme: ColorScheme
}
