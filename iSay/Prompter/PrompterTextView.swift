import SwiftUI
import AppKit

/// Knows where each part of the laid-out text is, so scrolling can follow the spoken word.
@MainActor
final class PrompterLayout {
    fileprivate weak var view: PrompterTextNSView?

    /// Top of the line that contains `range`, in points from the top of the text.
    func y(for range: NSRange) -> CGFloat? { view?.lineTop(for: range) }

    /// Character index of the text at a vertical position.
    func characterIndex(atY y: CGFloat) -> Int? { view?.characterIndex(atY: y) }
}

/// The teleprompter's text, drawn with TextKit so word positions are exact.
struct PrompterTextView: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    var monoFont = true
    let color: NSColor
    let width: CGFloat
    let highlight: NSRange?
    let highlightColor: NSColor
    let layout: PrompterLayout
    let onHeight: (CGFloat) -> Void

    func makeNSView(context: Context) -> PrompterTextNSView {
        let view = PrompterTextNSView()
        layout.view = view
        return view
    }

    func updateNSView(_ view: PrompterTextNSView, context: Context) {
        layout.view = view
        let height = view.configure(text: text, fontSize: fontSize, monoFont: monoFont, color: color, width: width,
                                    highlight: highlight, highlightColor: highlightColor)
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
    private var highlight: NSRange?
    private var highlightColor = NSColor.clear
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
                   highlight: NSRange?, highlightColor: NSColor) -> CGFloat? {
        var relaid: CGFloat?
        let newKey = "\(text.hashValue)|\(fontSize)|\(monoFont)|\(color)|\(width)"
        if newKey != key {
            key = newKey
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
            invalidateIntrinsicContentSize()
            relaid = contentHeight
            needsDisplay = true
        }
        if highlight != self.highlight || highlightColor != self.highlightColor {
            self.highlight = highlight
            self.highlightColor = highlightColor
            needsDisplay = true
        }
        return relaid
    }

    override var intrinsicContentSize: NSSize { NSSize(width: container.size.width, height: contentHeight) }

    override func draw(_ dirtyRect: NSRect) {
        if let range = validRange(highlight) {
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                                  in: container) { rect, _ in
                let font = (self.storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)
                let h = (font?.ascender ?? rect.height) - (font?.descender ?? 0)
                let r = NSRect(x: rect.minX - 6, y: rect.minY - 2, width: rect.width + 12, height: h + 6)
                self.highlightColor.setFill()
                NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8).fill()
            }
        }
        let glyphs = layoutManager.glyphRange(forBoundingRect: dirtyRect, in: container)
        layoutManager.drawBackground(forGlyphRange: glyphs, at: .zero)
        layoutManager.drawGlyphs(forGlyphRange: glyphs, at: .zero)
    }

    func lineTop(for range: NSRange) -> CGFloat? {
        guard let range = validRange(range) else { return nil }
        let glyph = layoutManager.glyphIndexForCharacter(at: range.location)
        return layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
    }

    func characterIndex(atY y: CGFloat) -> Int? {
        guard storage.length > 0 else { return nil }
        let glyph = layoutManager.glyphIndex(for: CGPoint(x: 1, y: max(0, y) + 1), in: container)
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    private func validRange(_ range: NSRange?) -> NSRange? {
        guard let range, range.location != NSNotFound, NSMaxRange(range) <= storage.length, range.length > 0 else { return nil }
        return range
    }
}
