import SwiftUI
import Observation

/// The editor's selection, kept as UTF-16 offsets so it stays valid when the text is reassigned.
/// Only the editor reads it while rendering, so moving the cursor doesn't redraw the window.
@MainActor
@Observable
final class EditorSelection {
    var offsets: Range<Int>?

    func range(in text: String) -> Range<String.Index>? {
        guard let o = offsets, o.upperBound <= text.utf16.count else { return nil }
        return String.Index(utf16Offset: o.lowerBound, in: text)..<String.Index(utf16Offset: o.upperBound, in: text)
    }

    func set(_ range: Range<String.Index>?, in text: String) {
        offsets = range.map { $0.lowerBound.utf16Offset(in: text)..<$0.upperBound.utf16Offset(in: text) }
    }
}

/// A text editor that reports its selection (macOS 15 and later; before that, Writer works on the whole text).
struct SelectableTextEditor: View {
    @Binding var text: String
    let selection: EditorSelection

    var body: some View {
        if #available(macOS 15, *) {
            TextEditor(text: $text, selection: Binding(
                get: {
                    selection.range(in: text).map {
                        $0.isEmpty ? TextSelection(insertionPoint: $0.lowerBound) : TextSelection(range: $0)
                    }
                },
                set: { new in
                    if case .selection(let r)? = new?.indices { selection.set(r, in: text) } else { selection.offsets = nil }
                }))
        } else {
            TextEditor(text: $text)
        }
    }
}
