import SwiftUI

/// The row of small pixel figures under the text.
enum Shelf {
    static let tile: CGFloat = 48
    static let spacing: CGFloat = 12
    static let height: CGFloat = 57

    /// How many tiles fit in `width`.
    static func capacity(width: CGFloat) -> Int { max(1, Int((width + spacing) / (tile + spacing))) }

    /// What the shelf shows: `ranked` cut to `capacity`. A guest that didn't make the cut (a voice
    /// picked from the full list) takes the last place, so choosing never reshuffles the rest.
    static func visible<ID: Equatable>(_ ranked: [ID], capacity: Int, guest: ID?) -> [ID] {
        var shown = Array(ranked.prefix(max(1, capacity)))
        if let guest, ranked.contains(guest), !shown.contains(guest) { shown[shown.count - 1] = guest }
        return shown
    }

    /// Favorites first, then voices of the preferred language, then the rest; better quality first.
    static func rank(_ voices: [VoiceInfo], favorites: Set<String>, language: String) -> [VoiceInfo] {
        func group(_ v: VoiceInfo) -> Int {
            if favorites.contains(v.id) { return 0 }
            if v.language == language { return 1 }
            return language.hasPrefix(v.languageCode) ? 2 : 3
        }
        return voices.enumerated().sorted { a, b in
            let (ga, gb) = (group(a.element), group(b.element))
            if ga != gb { return ga < gb }
            let (qa, qb) = (a.element.quality.rawValue, b.element.quality.rawValue)
            if ga != 0, qa != qb { return qa > qb }
            return a.offset < b.offset
        }.map(\.element)
    }
}

/// One figure on the shelf, underlined when it is on the stage.
struct ShelfItem<Figure: View>: View {
    let title: String
    let isSelected: Bool
    let select: () -> Void
    @ViewBuilder let figure: Figure
    @Environment(\.shelfMark) private var mark

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                figure.modifier(PixelLift(size: Shelf.tile))
                ZStack {
                    Color.clear
                    // The one mark of the shelf, which slides to whoever is chosen.
                    if isSelected {
                        if let mark {
                            Rectangle().fill(Paper.outline).matchedGeometryEffect(id: "mark", in: mark)
                        } else {
                            Rectangle().fill(Paper.outline)
                        }
                    }
                }
                .frame(width: Shelf.tile, height: 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Under the pointer a figure stands one of its own pixels higher.
private struct PixelLift: ViewModifier {
    let size: CGFloat
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // The hover area stays put, so the figure can't slip away from the pointer.
        ZStack {
            Color.clear
            content.offset(y: isHovered && !reduceMotion ? -size / CGFloat(PixelAvatar.size) : 0)
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }
}

extension EnvironmentValues {
    /// Where the shelf's selection mark slides.
    @Entry var shelfMark: Namespace.ID?
}

/// A quiet square at the end of the shelf: more, or a new draft.
struct ShelfButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: Shelf.tile, height: Shelf.tile)
                .background(Paper.background, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}

extension View {
    /// The page's one column, in the middle of a wide window: the switch, the text and the shelf
    /// share its edges. Lines stay readable, about 80 characters.
    func pageColumn() -> some View {
        frame(maxWidth: 900, alignment: .leading).frame(maxWidth: .infinity)
    }
}

/// The right side of the window: the text and the shelf, with room on top for the `ModeBar`.
struct Page<Content: View, ShelfContent: View>: View {
    /// Who is chosen on the shelf.
    let selected: AnyHashable?
    @ViewBuilder let content: Content
    /// Built for the available width.
    @ViewBuilder let shelf: (CGFloat) -> ShelfContent
    @Namespace private var mark
    @Environment(\.pageMargin) private var margin
    @Environment(\.barInset) private var barInset

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The text scrolls under the bar and blurs there.
                .safeAreaInset(edge: .top, spacing: 12) { Color.clear.frame(height: barInset + ModeBarMetrics.height) }

            GeometryReader { geo in
                HStack(alignment: .top, spacing: Shelf.spacing) { shelf(geo.size.width) }
                    .environment(\.shelfMark, mark)
                    .motion(Motion.move, value: selected)
            }
            .frame(height: Shelf.height)
            .padding(.horizontal, margin)
            .pageColumn()
            .padding(.top, 16).padding(.bottom, 24)
        }
        .background(Paper.sheet)
    }
}

/// The glass strip with the mode switch. There is one for both modes, above them, so it holds
/// still while they change.
struct ModeBar<Accessory: View>: View {
    @Binding var mode: AppMode
    /// The color of the stage next to it.
    let stage: Color
    /// At the other end of the bar; the iPad's menu.
    @ViewBuilder let accessory: Accessory
    @Environment(\.pageMargin) private var margin
    @Environment(\.barInset) private var barInset

    var body: some View {
        HStack(spacing: 0) {
            ModeSwitch(mode: $mode, stage: stage)
            Spacer(minLength: 0)
            accessory
        }
            .padding(.horizontal, margin)
            .pageColumn()
            .frame(height: ModeBarMetrics.height)
            .padding(.top, barInset)
            .background { GlassBar() }
    }
}

enum ModeBarMetrics {
    #if os(macOS)
    static let height: CGFloat = 52
    static let segment = CGSize(width: 109, height: 28)
    #else
    static let height: CGFloat = 60
    static let segment = CGSize(width: 116, height: 38)
    #endif
}

/// The glass behind the mode switch: the text shows through it, blurred.
private struct GlassBar: View {
    var body: some View {
        if #available(macOS 26, iOS 26, *) {
            LiquidGlassBar()
        } else {
            Rectangle().fill(.ultraThinMaterial).overlay(alignment: .bottom) { BarRule() }
        }
    }
}

@available(macOS 26, iOS 26, *)
private struct LiquidGlassBar: View {
    #if os(macOS)
    @Environment(\.appearsActive) private var appearsActive
    #else
    private let appearsActive = true
    #endif

    var body: some View {
        if appearsActive {
            Color.clear.glassEffect(.regular.tint(Paper.sheet.opacity(0.35)), in: Rectangle())
        } else {
            // Behind another app's window, glass turns into a gray slab; plain paper is quieter.
            Paper.sheet.overlay(alignment: .bottom) { BarRule() }
        }
    }
}

private struct BarRule: View {
    var body: some View { Paper.rule.opacity(0.5).frame(height: 1) }
}

/// Voices | Teleprompter, drawn like the system's segmented control and in the system font.
/// The system's own jumps from one segment to the other; here the capsule slides.
/// It is glass in the color of the stage, so it changes with the voice or the draft.
struct ModeSwitch: View {
    @Binding var mode: AppMode
    let stage: Color
    private let segment = ModeBarMetrics.segment
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    private var isActive: Bool { activeState != .inactive }
    #else
    private let isActive = true
    #endif

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppMode.allCases, id: \.self) { m in
                Button { mode = m } label: {
                    Text(m.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Paper.outline.opacity(m == mode ? 1 : 0.6))
                        .frame(width: segment.width, height: segment.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // ⌘1 and ⌘2 do this from the keyboard; no focus ring on the capsule.
                .focusable(false)
                .help(m == .voices ? "Voices (⌘1)" : "Teleprompter (⌘2)")
                .accessibilityAddTraits(m == mode ? .isSelected : [])
            }
        }
        .background(alignment: .leading) {
            thumb
                .frame(width: segment.width, height: segment.height)
                .offset(x: CGFloat(AppMode.allCases.firstIndex(of: mode) ?? 0) * segment.width)
        }
        .background(stage.opacity(0.22), in: Capsule())
        .motion(Motion.move, value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mode")
    }

    /// Liquid Glass; a plain color on older systems and in windows behind, where glass goes gray.
    @ViewBuilder private var thumb: some View {
        if #available(macOS 26, iOS 26, *), isActive {
            Color.clear.glassEffect(.regular.tint(stage.opacity(0.75)), in: Capsule())
        } else {
            Capsule().fill(stage)
        }
    }
}

/// The text being edited, set the same way in both modes.
struct ScriptEditor: View {
    @Binding var text: String
    let selection: EditorSelection
    let placeholder: String
    @FocusState private var isFocused: Bool
    @Environment(\.pageMargin) private var margin
    /// Above the first line, inside the system's editor.
    #if os(macOS)
    static let topInset: CGFloat = 0
    #else
    static let topInset: CGFloat = 8
    #endif

    var body: some View {
        SelectableTextEditor(text: $text, selection: selection)
            // Ready to type; otherwise the window focuses its first button and rings it.
            .focused($isFocused)
            #if os(macOS)
            .onAppear { isFocused = true }
            #else
            // On the iPad that would bring up the keyboard unasked.
            .scrollDismissesKeyboard(.interactively)
            #endif
            .font(.mono(16))
            .lineSpacing(9)
            .scrollContentBackground(.hidden)
            // TextEditor insets its text by 5 pt.
            .scrollIndicators(.never)
            .padding(.horizontal, margin - 5)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.mono(16))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, margin)
                        .padding(.top, Self.topInset)
                        .allowsHitTesting(false)
                }
            }
            .pageColumn()
    }
}
