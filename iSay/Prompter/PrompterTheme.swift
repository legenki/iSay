import SwiftUI

enum PrompterTheme: String, CaseIterable, Identifiable {
    case night, paper, contrast

    var id: String { rawValue }
    var title: String {
        switch self {
        case .night: "Night"
        case .paper: "Paper"
        case .contrast: "High Contrast"
        }
    }
    var background: Color {
        switch self {
        case .night: Color(hex: 0x1F1A17)
        case .paper: Color(hex: 0xF3EDE1)
        case .contrast: .black
        }
    }
    var foreground: Color {
        switch self {
        case .night: Color(hex: 0xEDE6D6)
        case .paper: Color(hex: 0x2B2622)
        case .contrast: .white
        }
    }
    var band: Color {
        switch self {
        case .night: Color(hex: 0xA99BC4)
        case .paper: Color(hex: 0x7D6E99)
        case .contrast: Color(hex: 0xD9B08C)
        }
    }
    var colorScheme: ColorScheme { self == .paper ? .light : .dark }
}
