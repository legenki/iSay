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

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                figure
                Rectangle().fill(isSelected ? Paper.outline : .clear).frame(width: Shelf.tile, height: 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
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

/// The right side of the window: the two modes, the text, the shelf.
struct Page<Content: View, ShelfContent: View>: View {
    @Binding var mode: AppMode
    @ViewBuilder let content: Content
    /// Built for the available width.
    @ViewBuilder let shelf: (CGFloat) -> ShelfContent

    static var margin: CGFloat { 56 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                ForEach(AppMode.allCases, id: \.self) { m in
                    Button { mode = m } label: {
                        // The bold title reserves the width, so switching doesn't nudge the other one.
                        Text(m.title).fontWeight(.semibold).hidden()
                            .overlay { Text(m.title).fontWeight(m == mode ? .semibold : .regular) }
                            .foregroundStyle(m == mode ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(m == .voices ? "Voices (⌘1)" : "Teleprompter (⌘2)")
                    .accessibilityAddTraits(m == mode ? .isSelected : [])
                }
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 34)

            content.frame(maxWidth: .infinity, maxHeight: .infinity)

            GeometryReader { geo in
                HStack(alignment: .top, spacing: Shelf.spacing) { shelf(geo.size.width) }
            }
            .frame(height: Shelf.height)
            .padding(.horizontal, Self.margin)
            .padding(.top, 16).padding(.bottom, 24)
        }
        .background(Paper.sheet)
    }
}

/// The text being edited, set the same way in both modes.
struct ScriptEditor: View {
    @Binding var text: String
    let selection: EditorSelection
    let placeholder: String

    /// Lines stay readable in a wide window: about 80 characters.
    static let maxWidth: CGFloat = 900

    var body: some View {
        SelectableTextEditor(text: $text, selection: selection)
            .font(.mono(16))
            .lineSpacing(9)
            .scrollContentBackground(.hidden)
            // TextEditor insets its text by 5 pt.
            .scrollIndicators(.never)
            .padding(.horizontal, 51).padding(.top, 24)
            .frame(maxWidth: ScriptEditor.maxWidth)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.mono(16))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 56).padding(.top, 24)
                        .allowsHitTesting(false)
                }
            }
    }
}
