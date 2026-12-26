import Foundation
import Observation

struct Draft: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var updated = Date()

    var title: String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        guard !line.isEmpty else { return "Untitled" }
        return line.count > 48 ? String(line.prefix(47)) + "…" : line
    }
}

/// Teleprompter scripts, saved as JSON in the app's Application Support folder.
@MainActor
@Observable
final class DraftStore {
    private(set) var drafts: [Draft] = []
    var selectedID: Draft.ID?

    @ObservationIgnored private let url: URL
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(url: URL = DraftStore.defaultURL) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([Draft].self, from: data) {
            drafts = saved
        }
        if drafts.isEmpty {
            drafts = [Draft(text: Self.welcome)]
        }
        selectedID = drafts.first?.id
    }

    nonisolated static var defaultURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iSay", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("drafts.json")
    }

    var selected: Draft? { drafts.first { $0.id == selectedID } }

    /// Drafts, most recently edited first.
    var sorted: [Draft] { drafts.sorted { $0.updated > $1.updated } }

    @discardableResult
    func add(text: String = "") -> Draft {
        let draft = Draft(text: text)
        drafts.append(draft)
        selectedID = draft.id
        scheduleSave()
        return draft
    }

    func update(_ id: Draft.ID, text: String) {
        guard let i = drafts.firstIndex(where: { $0.id == id }), drafts[i].text != text else { return }
        drafts[i].text = text
        drafts[i].updated = Date()
        scheduleSave()
    }

    /// Replaces a draft's text so that Edit ▸ Undo brings the old text back.
    func replaceText(_ id: Draft.ID, with text: String, undoManager: UndoManager?, actionName: String) {
        guard let old = drafts.first(where: { $0.id == id })?.text, old != text else { return }
        update(id, text: text)
        undoManager?.registerUndo(withTarget: self) { store in
            store.replaceText(id, with: old, undoManager: undoManager, actionName: actionName)
        }
        undoManager?.setActionName(actionName)
    }

    func delete(_ id: Draft.ID) {
        drafts.removeAll { $0.id == id }
        if selectedID == id { selectedID = sorted.first?.id }
        scheduleSave()
    }

    /// Deletes a draft so that Edit ▸ Undo brings it back.
    func delete(_ id: Draft.ID, undoManager: UndoManager?) {
        guard let draft = drafts.first(where: { $0.id == id }) else { return }
        delete(id)
        undoManager?.registerUndo(withTarget: self) { store in
            store.restore(draft, undoManager: undoManager)
        }
        undoManager?.setActionName("Delete Draft")
    }

    func restore(_ draft: Draft, undoManager: UndoManager?) {
        guard !drafts.contains(where: { $0.id == draft.id }) else { return }
        drafts.append(draft)
        selectedID = draft.id
        scheduleSave()
        undoManager?.registerUndo(withTarget: self) { store in
            store.delete(draft.id, undoManager: undoManager)
        }
        undoManager?.setActionName("Delete Draft")
    }

    func duplicate(_ id: Draft.ID) {
        guard let d = drafts.first(where: { $0.id == id }) else { return }
        add(text: d.text)
    }

    func saveNow() {
        saveTask?.cancel()
        do {
            let data = try JSONEncoder().encode(drafts)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("iSay: could not save drafts: \(error)")
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    static let welcome = """
    Welcome to the iSay Teleprompter

    This is a draft: type or paste your script here. Everything saves automatically.

    Press Start, and after a 3-2-1 countdown the text scrolls up at your speaking pace. The line to read is always the bright one.

    \(controls)
    """

    #if os(macOS)
    private static let controls = """
    Space pauses. Left and right arrows change the speed, up and down change the font size. M mirrors the text for a beam-splitter rig, Esc exits.

    Want to control it from your phone? Start, then choose Teleprompter ▸ Phone Remote… and scan the QR code.
    """
    #else
    private static let controls = """
    Tap the text to pause, drag it to move. On pause you can change the speed and the font size, mirror the text for a beam-splitter rig, or leave.

    Want to control it from your phone? Pause, then choose … ▸ Phone Remote… and scan the QR code.
    """
    #endif
}
