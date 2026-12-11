import SwiftUI

// MARK: - Mode themes

/// The accent of a mode: ink blue for Voices, amber for Teleprompter.
/// Switching modes recolors the tint, badges and progress.
struct ModeTheme: Equatable {
    let accent: Color

    static let voices = ModeTheme(accent: Color(hex: 0x2F5BA6))
    static let prompter = ModeTheme(accent: Color(hex: 0xB0662C))

    static func of(_ mode: AppMode) -> ModeTheme { mode == .voices ? .voices : .prompter }
}

private struct ModeThemeKey: EnvironmentKey {
    static let defaultValue = ModeTheme.voices
}

extension EnvironmentValues {
    var modeTheme: ModeTheme {
        get { self[ModeThemeKey.self] }
        set { self[ModeThemeKey.self] = newValue }
    }
}

// MARK: - Pieces

/// A small uppercase status label, e.g. "HD" or "SPEAKING", in the mode color.
struct StatusLabel: View {
    let text: String
    var color: Color

    var body: some View {
        Text(text.uppercased())
            .font(.mono(10, .semibold))
            .tracking(0.5)
            .foregroundStyle(color)
    }
}

/// A flat progress bar: a quiet track filled with the mode color.
struct MeterBar: View {
    @Environment(\.modeTheme) private var theme
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Paper.track)
                Rectangle().fill(theme.accent)
                    .frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}
