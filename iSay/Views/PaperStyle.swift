import SwiftUI

// MARK: - Type

extension Font {
    /// SF Mono: the whole interface is monospaced, like a terminal.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static let monoBody = mono(13)
    static let monoCallout = mono(12)
    static let monoCaption = mono(11)
    static let monoHeadline = mono(13, .semibold)
}

// MARK: - Colors

/// Warm off-white paper with dark ink and hairline rules. The app is always light (see `iSayApp`).
enum Paper {
    static let background = Color(hex: 0xF6F3EE)
    /// The right side of the window, the same as the toolbar above it.
    static let sheet = Color(hex: 0xFFFEFC)
    /// Hairline dividers.
    static let rule = Color(hex: 0xDDD7CD)
    /// Progress tracks and other quiet fills.
    static let track = Color(hex: 0xE4DFD6)
}

extension View {
    /// A 1 pt rule along one edge, in the paper's divider color.
    func hairline(_ edge: VerticalEdge = .top) -> some View {
        overlay(alignment: edge == .top ? .top : .bottom) {
            Rectangle().fill(Paper.rule).frame(height: 1)
        }
    }
}

// MARK: - Glass

extension View {
    /// Liquid Glass buttons on macOS 26; bordered ones before.
    @ViewBuilder func glassButtons() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { buttonStyle(.bordered) }
    }

    /// The tinted Liquid Glass button for the main action; bordered-prominent before macOS 26.
    @ViewBuilder func glassProminentButton() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glassProminent) } else { buttonStyle(.borderedProminent) }
    }
}
