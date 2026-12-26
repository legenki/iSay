import SwiftUI
import Observation

/// What is selected in the editor, as UTF-16 offsets so it can be checked against any text.
/// It only follows the editor and never sets its selection: a two-way binding would hand back
/// an outdated selection, or indices of another text, while the text is changing.
@MainActor
@Observable
final class EditorSelection {
    var offsets: Range<Int>?

    func range(in text: String) -> Range<String.Index>? {
        #if os(iOS)
        if let editor, editor.window != nil, editor.text == text { offsets = Range(editor.selectedRange) }
        #endif
        guard let o = offsets, o.upperBound <= text.utf16.count else { return nil }
        return String.Index(utf16Offset: o.lowerBound, in: text)..<String.Index(utf16Offset: o.upperBound, in: text)
    }

    #if os(macOS)
    /// Takes the selection of the main editor; text fields, read-only text and sheets don't count.
    func follow(_ view: NSTextView) {
        guard !view.isFieldEditor, view.isEditable, view.window?.sheetParent == nil else { return }
        offsets = Range(view.selectedRange())
    }
    #else
    /// iOS doesn't tell when a selection changes, so the editor is asked when an action needs it.
    @ObservationIgnored private weak var editor: UITextView?

    func follow(_ view: UITextView) {
        guard view.isEditable else { return }
        editor = view
    }
    #endif
}

/// A text editor that reports its selection.
struct SelectableTextEditor: View {
    @Binding var text: String
    let selection: EditorSelection

    var body: some View {
        TextEditor(text: $text)
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSTextView.didChangeSelectionNotification)) { note in
                if let view = note.object as? NSTextView { selection.follow(view) }
            }
            #else
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { note in
                if let view = note.object as? UITextView { selection.follow(view) }
            }
            #endif
    }
}
