import SwiftUI

// The left third of the window (on an upright iPad, a band on top): a pixel figure standing on its own color, with its name,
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

    /// The figure at the right end of a band.
    static func figure(band: CGSize) -> CGFloat {
        max(96, snapped(min(band.height - 48, band.width * 0.42)))
    }

    private static func snapped(_ value: CGFloat) -> CGFloat {
        let n = CGFloat(PixelAvatar.size)
        return (value / n).rounded(.down) * n
    }
}

/// Where the stage is: beside the page, or above it in a window that is taller than wide.
enum StagePlace: Equatable {
    case side(width: CGFloat), top(height: CGFloat)

    init(window: CGSize) {
        #if os(iOS)
        if window.width < max(window.height, 700) {
            self = .top(height: min(max(window.height * 0.28, 256), 336))
            return
        }
        #endif
        self = .side(width: StageMetrics.width(window: window.width))
    }

    var width: CGFloat? { if case .side(let width) = self { width } else { nil } }
    var height: CGFloat? { if case .top(let height) = self { height } else { nil } }
}

/// The stage and the page. Turning the iPad moves them without losing the text being edited.
struct StageAndPage<StageContent: View, PageContent: View>: View {
    let place: StagePlace
    @ViewBuilder let stage: StageContent
    @ViewBuilder let page: PageContent

    var body: some View {
        let layout = place.width != nil ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            stage
                .frame(width: place.width, height: place.height)
                #if os(iOS)
                // The keyboard shortens the page; the figure stays as it is.
                .ignoresSafeArea(.keyboard, edges: .bottom)
                #endif
            page
        }
    }
}

struct Stage<ID: Hashable, Details: View, Actions: View, Figure: View>: View {
    /// Who is on the stage; a new one fades in with its color and steps up.
    let id: ID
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
                let isBand = geo.size.width > geo.size.height
                let size = isBand ? StageMetrics.figure(band: geo.size)
                    : StageMetrics.figure(stage: geo.size.width, height: geo.size.height)
                ZStack(alignment: isBand ? .bottomTrailing : .bottom) {
                    color
                    RisingFigure(size: size) { figure(size) }.padding(.trailing, isBand ? 16 : 0)
                }
                .clipped()
                .id(id)
                .transition(.opacity)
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
                .padding(.leading, 32)
                .padding(.trailing, isBand ? size + 24 : 32)
                .padding(.top, 64)
            }
        }
        .foregroundStyle(Paper.outline)
        .motion(Motion.fade, value: id)
    }
}

/// The main button: a solid ink capsule.
struct PillButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    #if os(macOS)
    static let height: CGFloat = 40
    #else
    static let height: CGFloat = 44
    #endif

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage).imageScale(.small)
                    .contentTransition(.symbolEffect(.replace))
                Text(title).contentTransition(.opacity)
            }
            .font(.mono(14, .medium))
            .padding(.horizontal, 18)
            .frame(height: Self.height)
        }
        .buttonStyle(InkButtonStyle(shape: Capsule()))
    }
}

/// White on ink; fades when disabled and darkens nothing else, so it works on any stage color.
struct InkButtonStyle<S: Shape>: ButtonStyle {
    let shape: S
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(Paper.outline, in: shape)
            .contentShape(shape)
            .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// “190 wpm”; a click opens the slider.
struct PaceButton: View {
    @Binding var wpm: Double
    let range: ClosedRange<Double>
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            Text("\(Int(wpm)) wpm")
                .contentTransition(.numericText(value: wpm))
                .motion(Motion.fade, value: Int(wpm))
                .touchTarget()
        }
            .buttonStyle(.plain)
            .help("Change the speed")
            .accessibilityLabel("Speed, \(Int(wpm)) words per minute")
            .popover(isPresented: $isOpen, arrowEdge: .popoverBelow) {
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
        Button { if canFit { writer.isAskingForDuration = true } } label: {
            Text(TextStats.format(seconds)).touchTarget()
        }
            .buttonStyle(.plain)
            .help(canFit ? "Reading time. Click to fit the text to another time" : "Reading time")
            .accessibilityLabel("Reading time, \(TextStats.format(seconds))")
            .onHover { if $0 && canFit { writer.prewarm() } }
            .popover(isPresented: $writer.isAskingForDuration, arrowEdge: .popoverBelow) {
                FitToTimePopover(currentSeconds: hooks?.passageSeconds() ?? 0, wpm: hooks?.wpm ?? SpeechRate.defaultWPM) {
                    hooks?.run(.fitToTime(seconds: $0))
                }
                .paperPopover()
            }
    }
}
