import SwiftUI

// The left third of the window: a pixel figure standing on its own color, with its name,
// the pace, and the one button that matters.

/// The stage's proportions, in whole pixel-art pixels so the figure stays crisp.
enum StageMetrics {
    /// Room above the figure for the title, the details and the button.
    static let header: CGFloat = 280

    static func width(window: CGFloat) -> CGFloat {
        snapped(min(max(window * 0.36, 304), 448))
    }

    static func figure(stage: CGFloat, height: CGFloat) -> CGFloat {
        max(128, snapped(min(stage, height - header)))
    }

    private static func snapped(_ value: CGFloat) -> CGFloat {
        let n = CGFloat(PixelAvatar.size)
        return (value / n).rounded(.down) * n
    }
}

struct Stage<Details: View, Actions: View, Figure: View>: View {
    let color: Color
    let title: String
    var subtitle: String?
    @ViewBuilder let details: Details
    @ViewBuilder let actions: Actions
    /// Drawn at the given size, standing on the bottom edge.
    @ViewBuilder let figure: (CGFloat) -> Figure

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                color
                figure(StageMetrics.figure(stage: geo.size.width, height: geo.size.height))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.mono(26, .semibold))
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle { Text(subtitle).padding(.top, 4) }
                    HStack(spacing: 20) { details }
                        .font(.mono(14))
                        .monospacedDigit()
                        .padding(.top, 12)
                    HStack(spacing: 10) { actions }
                        .padding(.top, 20)
                }
                .padding(.horizontal, 32)
                .padding(.top, 64)
            }
        }
        .foregroundStyle(Paper.outline)
    }
}

/// The main button: a solid ink capsule.
struct PillButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage).imageScale(.small)
                Text(title)
            }
            .font(.mono(14, .medium))
            .padding(.horizontal, 18)
            .frame(height: 40)
        }
        .buttonStyle(InkButtonStyle(shape: Capsule()))
    }
}

/// White on ink; fades when disabled and darkens nothing else, so it works on any stage color.
struct InkButtonStyle<S: Shape>: ButtonStyle {
    let shape: S
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(Paper.outline, in: shape)
            .contentShape(shape)
            .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.75 : 1)
    }
}

/// “190 wpm”; a click opens the slider.
struct PaceButton: View {
    @Binding var wpm: Double
    let range: ClosedRange<Double>
    @State private var isOpen = false

    var body: some View {
        Button("\(Int(wpm)) wpm") { isOpen = true }
            .buttonStyle(.plain)
            .help("Change the speed")
            .accessibilityLabel("Speed, \(Int(wpm)) words per minute")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                HStack(spacing: 12) {
                    Slider(value: $wpm, in: range, step: 5) { Text("Speed") }
                        .labelsHidden()
                        .accessibilityValue("\(Int(wpm)) words per minute")
                        .frame(width: 180)
                    Text("\(Int(wpm)) wpm").font(.monoBody).monospacedDigit().frame(width: 60, alignment: .trailing)
                }
                .padding(16)
                .paperPopover()
            }
    }
}

/// The text's reading time; a click asks for a new one (Speech Writer ▸ Fit to Time).
struct ReadingTime: View {
    @Environment(SpeechWriter.self) private var writer
    @Environment(\.writerHooks) private var hooks
    let seconds: TimeInterval

    private var canFit: Bool { hooks != nil && writer.unavailableReason(for: .fitToTime(seconds: 0)) == nil }

    var body: some View {
        @Bindable var writer = writer
        Button(TextStats.format(seconds)) { if canFit { writer.isAskingForDuration = true } }
            .buttonStyle(.plain)
            .help(canFit ? "Reading time. Click to fit the text to another time" : "Reading time")
            .accessibilityLabel("Reading time, \(TextStats.format(seconds))")
            .onHover { if $0 && canFit { writer.prewarm() } }
            .popover(isPresented: $writer.isAskingForDuration, arrowEdge: .bottom) {
                FitToTimePopover(currentSeconds: hooks?.passageSeconds() ?? 0, wpm: hooks?.wpm ?? SpeechRate.defaultWPM) {
                    hooks?.run(.fitToTime(seconds: $0))
                }
                .paperPopover()
            }
    }
}
