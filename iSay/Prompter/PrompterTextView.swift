import SwiftUI

/// Where the script's lines are, for highlighting the line to read and for keeping the place
/// when the text is laid out again.
@MainActor
final class PrompterLayout {
    struct Line: Equatable { let top: CGFloat, height: CGFloat }

    fileprivate(set) var lines: [Line] = []
    /// How far the text has scrolled; kept current by the controller.
    var position: CGFloat = 0
    /// The same place in the text after a new layout, until the controller takes it.
    fileprivate var movedPosition: CGFloat?

    func takeMovedPosition() -> CGFloat? {
        defer { movedPosition = nil }
        return movedPosition
    }

    /// How strongly a line shows: 1 for the line at the reading position, `past` above it and
    /// `next` below. Lines trade places over a short stretch, so whole lines fade, never half of one.
    static func emphasis(of line: Line, at position: CGFloat, past: Double, next: Double) -> Double {
        guard line.height > 0 else { return next }
        let d = Double((position - line.top) / line.height)   // 0 when it arrives, 1 when it's read
        func ramp(_ x: Double) -> Double { min(1, max(0, (x + 0.12) / 0.24)) }
        return next + (1 - next) * ramp(d) - (1 - past) * ramp(d - 1)
    }
}

/// The teleprompter's text, drawn with TextKit so line positions are exact.
struct PrompterTextView {
    let text: String
    let fontSize: CGFloat
    var monoFont = true
    let color: PlatformColor
    let width: CGFloat
    let layout: PrompterLayout
    /// How far the text has scrolled. The iPad draws only the part around it.
    var position: CGFloat = 0
    let onHeight: (CGFloat) -> Void

    @MainActor
    private func configure(_ typesetter: PrompterTypesetter) -> Bool {
        let height = typesetter.configure(text: text, fontSize: fontSize, monoFont: monoFont, color: color,
                                          width: width, layout: layout)
        guard let height else { return false }
        DispatchQueue.main.async { onHeight(height) }
        return true
    }
}

#if os(macOS)
extension PrompterTextView: NSViewRepresentable {
    func makeNSView(context: Context) -> PrompterTextNSView { PrompterTextNSView() }

    func updateNSView(_ view: PrompterTextNSView, context: Context) {
        if configure(view.typesetter) {
            view.invalidateIntrinsicContentSize()
            view.needsDisplay = true
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PrompterTextNSView, context: Context) -> CGSize? {
        CGSize(width: width, height: nsView.typesetter.contentHeight)
    }
}

final class PrompterTextNSView: NSView {
    let typesetter = PrompterTypesetter()

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { typesetter.size }
    override func draw(_ dirtyRect: NSRect) { typesetter.draw(dirtyRect) }
}
#else
extension PrompterTextView: UIViewRepresentable {
    func makeUIView(context: Context) -> PrompterTextUIView { PrompterTextUIView() }

    func updateUIView(_ view: PrompterTextUIView, context: Context) {
        let changed = configure(view.typesetter)
        view.show(around: position, redraw: changed)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PrompterTextUIView, context: Context) -> CGSize? {
        CGSize(width: width, height: uiView.typesetter.contentHeight)
    }
}

/// A long script is taller than the largest layer iOS can draw, so it is cut into slices, and only
/// the ones near the reading line exist.
final class PrompterTextUIView: UIView {
    let typesetter = PrompterTypesetter()
    private var slices: [Int: Slice] = [:]
    private static let sliceHeight: CGFloat = 600
    /// More than the tallest iPad, in case the window grows.
    private static let reach: CGFloat = 1500

    /// The slices that have to exist when the text is scrolled to `position`.
    static func visible(at position: CGFloat, contentHeight: CGFloat) -> Range<Int> {
        guard contentHeight > 0 else { return 0..<0 }
        let count = Int((contentHeight / sliceHeight).rounded(.up))
        let first = min(max(0, Int((position - reach) / sliceHeight)), count - 1)
        let last = min(max(first, Int((position + reach) / sliceHeight)), count - 1)
        return first..<(last + 1)
    }

    func show(around position: CGFloat, redraw: Bool) {
        let size = typesetter.size
        let wanted = Self.visible(at: position, contentHeight: size.height)
        for (index, slice) in slices where !wanted.contains(index) {
            slice.removeFromSuperview()
            slices[index] = nil
        }
        for index in wanted {
            let top = CGFloat(index) * Self.sliceHeight
            let frame = CGRect(x: 0, y: top, width: size.width, height: min(Self.sliceHeight, size.height - top))
            if let slice = slices[index] {
                if redraw { slice.frame = frame; slice.setNeedsDisplay() }
            } else {
                let slice = Slice(frame: frame, typesetter: typesetter)
                addSubview(slice)
                slices[index] = slice
            }
        }
        if redraw { invalidateIntrinsicContentSize() }
    }

    override var intrinsicContentSize: CGSize { typesetter.size }

    private final class Slice: UIView {
        private let typesetter: PrompterTypesetter

        init(frame: CGRect, typesetter: PrompterTypesetter) {
            self.typesetter = typesetter
            super.init(frame: frame)
            isOpaque = false
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError() }

        override func draw(_ rect: CGRect) {
            UIGraphicsGetCurrentContext()?.translateBy(x: 0, y: -frame.minY)
            typesetter.draw(rect.offsetBy(dx: 0, dy: frame.minY))
        }
    }
}
#endif

/// Lays the script out and draws parts of it.
@MainActor
final class PrompterTypesetter {
    private let storage = NSTextStorage()
    private let layoutManager = NSLayoutManager()
    private let container = NSTextContainer()
    private var key = ""
    private(set) var contentHeight: CGFloat = 0
    private typealias Place = (character: Int, fraction: CGFloat)
    /// The place kept by the last layout, and where it put it.
    private var anchor: (place: Place, position: CGFloat)?

    var size: CGSize { CGSize(width: container.size.width, height: contentHeight) }

    init() {
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
    }

    /// Applies the content; returns the new height when the layout changed.
    func configure(text: String, fontSize: CGFloat, monoFont: Bool = true, color: PlatformColor, width: CGFloat,
                   layout: PrompterLayout) -> CGFloat? {
        let newKey = "\(text.hashValue)|\(fontSize)|\(monoFont)|\(color)|\(width)"
        guard newKey != key else { return nil }
        key = newKey
        // The first character of the line being read, and how far into that line the scroll is.
        // Kept until the text scrolls, so turning the iPad there and back ends on the same line.
        let place: Place? = if storage.string != text { nil }
            else if let anchor, anchor.position == layout.position { anchor.place }
            else { self.place(at: layout.position) }

        let style = NSMutableParagraphStyle()
        style.lineSpacing = fontSize * 0.3
        storage.setAttributedString(NSAttributedString(string: text, attributes: [
            .font: monoFont ? PlatformFont.monospacedSystemFont(ofSize: fontSize, weight: .medium) : PlatformFont.systemFont(ofSize: fontSize, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: style,
        ]))
        container.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        contentHeight = ceil(layoutManager.usedRect(for: container).height)

        var lines: [PrompterLayout.Line] = []
        layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: container)) { rect, _, _, _, _ in
            lines.append(.init(top: rect.minY, height: rect.height))
        }
        layout.lines = lines
        layout.movedPosition = place.map { place in
            let rect = lineRect(at: place.character)
            return rect.minY + place.fraction * rect.height
        }
        // Turning the iPad lays the text out several times before the controller hears of it.
        anchor = nil
        if let place, let moved = layout.movedPosition {
            layout.position = moved
            anchor = (place, moved)
        }
        return contentHeight
    }

    func draw(_ rect: CGRect) {
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect, in: container)
        layoutManager.drawBackground(forGlyphRange: glyphs, at: .zero)
        layoutManager.drawGlyphs(forGlyphRange: glyphs, at: .zero)
    }

    private func place(at y: CGFloat) -> Place? {
        guard storage.length > 0, y < contentHeight else { return nil }
        let glyph = layoutManager.glyphIndex(for: CGPoint(x: 1, y: max(0, y) + 1), in: container)
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        let rect = lineRect(at: character)
        return (character, rect.height > 0 ? min(1, max(0, (y - rect.minY) / rect.height)) : 0)
    }

    private func lineRect(at character: Int) -> CGRect {
        layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: character), effectiveRange: nil)
    }
}
