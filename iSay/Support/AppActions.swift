import SwiftUI
import UniformTypeIdentifiers

/// An error shown to the user in an alert: what failed, and why.
struct AppError: Error, Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
}

/// Commands the menu bar sends to the frontmost main window.
struct AppActions {
    var mode: AppMode
    var setMode: (AppMode) -> Void
    var newDraft: () -> Void
    var openFile: () -> Void
    /// Reads the text aloud (Voices) or starts the teleprompter (Prompter); nil when there's no text.
    var primary: (() -> Void)?
    var exportAudio: (() -> Void)?
    /// Mac only: the iPad has no Terminal.
    var copySayCommand: (() -> Void)?
    var duplicateDraft: (() -> Void)?
    var deleteDraft: (() -> Void)?
    /// Edit ▸ Speech Writer; nil when there's no text to work on.
    var writer: WriterHooks?
}

/// Replaces the whole text so that Edit ▸ Undo brings the old text back.
@MainActor
func undoableReplace(_ text: Binding<String>, with new: String, action: String, undoManager: UndoManager?) {
    let old = text.wrappedValue
    guard new != old else { return }
    text.wrappedValue = new
    undoManager?.registerUndo(withTarget: UndoProxy.shared) { _ in
        undoableReplace(text, with: old, action: action, undoManager: undoManager)
    }
    undoManager?.setActionName(action)
}

private struct AppActionsKey: FocusedValueKey { typealias Value = AppActions }

extension FocusedValues {
    var appActions: AppActions? {
        get { self[AppActionsKey.self] }
        set { self[AppActionsKey.self] = newValue }
    }
}

/// Reads plain-text and RTF files.
enum TextFile {
    static let types: [UTType] = [.plainText, .rtf, .text]

    static func read(_ url: URL) -> Result<String, AppError> {
        // Files picked on the iPad live outside the app until it asks for them.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if url.pathExtension.lowercased() == "rtf",
           let attr = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
            return .success(attr.string)
        }
        if let s = try? String(contentsOf: url, encoding: .utf8) { return .success(s) }
        return .failure(AppError(title: "Couldn’t Open File",
                                 message: "“\(url.lastPathComponent)” isn’t UTF-8 text or RTF."))
    }
}

#if os(macOS)
/// Opens a plain-text or RTF file and returns its text.
@MainActor
enum TextFilePanel {
    static func run() -> Result<String, AppError>? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = TextFile.types
        panel.allowsMultipleSelection = false
        panel.message = "Choose a text file"
        panel.prompt = "Open"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return TextFile.read(url)
    }
}

/// The standard Save panel with a File Format pop-up, as Apple's apps do for “Export…”.
@MainActor
enum AudioExportPanel {
    static func run(text: String, speech: SpeechController) {
        let defaults = UserDefaults.standard
        var format = ExportFormat(rawValue: defaults.string(forKey: "exportFormat") ?? "") ?? .m4a

        let panel = NSSavePanel()
        panel.title = "Export Audio"
        panel.prompt = "Export"
        panel.allowedContentTypes = [format.contentType]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = ExportFormat.fileName(for: text, voice: speech.selectedVoice?.name)

        let accessory = FormatAccessory(selected: format) { new in
            format = new
            panel.allowedContentTypes = [new.contentType]
        }
        panel.accessoryView = accessory.view

        guard panel.runModal() == .OK, let url = panel.url else { return }
        defaults.set(format.rawValue, forKey: "exportFormat")
        Task { await speech.export(text, format: format, to: url) }
    }

    private final class FormatAccessory: NSObject {
        let view: NSView
        private let popup: NSPopUpButton
        private let onChange: (ExportFormat) -> Void

        init(selected: ExportFormat, onChange: @escaping (ExportFormat) -> Void) {
            self.onChange = onChange
            popup = NSPopUpButton(frame: .zero, pullsDown: false)
            popup.addItems(withTitles: ExportFormat.allCases.map(\.title))
            popup.selectItem(at: ExportFormat.allCases.firstIndex(of: selected) ?? 0)
            let label = NSTextField(labelWithString: "Format:")
            let stack = NSStackView(views: [label, popup])
            stack.orientation = .horizontal
            stack.spacing = 8
            stack.edgeInsets = NSEdgeInsets(top: 10, left: 20, bottom: 10, right: 20)
            view = stack
            super.init()
            popup.target = self
            popup.action = #selector(changed)
            objc_setAssociatedObject(view, "accessory", self, .OBJC_ASSOCIATION_RETAIN)
        }

        @objc private func changed() { onChange(ExportFormat.allCases[popup.indexOfSelectedItem]) }
    }
}

extension SayCommand {
    @MainActor
    static func copy(text: String, speech: SpeechController) {
        let cmd = make(text: text, voiceName: speech.selectedVoice?.systemName, wpm: speech.wpm)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
    }
}

#endif

/// Target object for closure-based undo registration.
final class UndoProxy: NSObject {
    static let shared = UndoProxy()
}
