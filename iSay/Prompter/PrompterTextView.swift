import SwiftUI
import AppKit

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
struct PrompterTextView: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    var monoFont = true
    let color: NSColor
    let width: CGFloat
    let layout: PrompterLayout
    let onHeight: (CGFloat) -> Void

    func makeNSView(context: Context) -> PrompterTextNSView { PrompterTextNSView() }

    func updateNSView(_ view: PrompterTextNSView, context: Context) {
        let height = view.configure(text: text, fontSize: fontSize, monoFont: monoFont, color: color,
                                    width: width, layout: layout)
        if let height { DispatchQueue.main.async { onHeight(height) } }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PrompterTextNSView, context: Context) -> CGSize? {
        CGSize(width: width, height: nsView.contentHeight)
    }
}

final class PrompterTextNSView: NSView {
    private let storage = NSTextStorage()
    private let layoutManager = NSLayoutManager()
    private let container = NSTextContainer()
    private var key = ""
    private(set) var contentHeight: CGFloat = 0

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Applies the content; returns the new height when the layout changed.
    func configure(text: String, fontSize: CGFloat, monoFont: Bool = true, color: NSColor, width: CGFloat,
                   layout: PrompterLayout) -> CGFloat? {
        let newKey = "\(text.hashValue)|\(fontSize)|\(monoFont)|\(color)|\(width)"
        guard newKey != key else { return nil }
        key = newKey
        // The first character of the line being read, and how far into that line the scroll is.
        let place = storage.string == text ? self.place(at: layout.position) : nil

        let style = NSMutableParagraphStyle()
        style.lineSpacing = fontSize * 0.3
        storage.setAttributedString(NSAttributedString(string: text, attributes: [
            .font: monoFont ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .medium) : NSFont.systemFont(ofSize: fontSize, weight: .medium),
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
        invalidateIntrinsicContentSize()
        needsDisplay = true
        return contentHeight
    }

    override var intrinsicContentSize: NSSize { NSSize(width: container.size.width, height: contentHeight) }

    override func draw(_ dirtyRect: NSRect) {
        let glyphs = layoutManager.glyphRange(forBoundingRect: dirtyRect, in: container)
        layoutManager.drawBackground(forGlyphRange: glyphs, at: .zero)
        layoutManager.drawGlyphs(forGlyphRange: glyphs, at: .zero)
    }

    private func place(at y: CGFloat) -> (character: Int, fraction: CGFloat)? {
        guard storage.length > 0, y < contentHeight else { return nil }
        let glyph = layoutManager.glyphIndex(for: CGPoint(x: 1, y: max(0, y) + 1), in: container)
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        let rect = lineRect(at: character)
        return (character, rect.height > 0 ? min(1, max(0, (y - rect.minY) / rect.height)) : 0)
    }

    private func lineRect(at character: Int) -> NSRect {
        layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: character), effectiveRange: nil)
    }
}
