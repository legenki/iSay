import SwiftUI

/// Teleprompter: the draft's mascot on the stage, its script, and the other drafts on the shelf.
struct TeleprompterView: View {
    @Environment(DraftStore.self) private var store
    @Environment(PrompterController.self) private var prompter
    @Environment(\.undoManager) private var undoManager
    let selection: EditorSelection
    let place: StagePlace
    let start: () -> Void
    @State private var showsAll = false

    var body: some View {
        StageAndPage(place: place) { stage } page: {
            Page(selected: store.selectedID) { script } shelf: { shelf(width: $0) }
        }
    }

    @ViewBuilder private var stage: some View {
        if let draft = store.selected {
            let stats = TextStats(draft.text)
            Stage(id: draft.id, color: Color(hex: draft.color), title: draft.title) {
                PaceButton(wpm: Bindable(prompter).wpm, range: PrompterController.wpmRange)
                ReadingTime(seconds: stats.duration(atWPM: prompter.wpm))
            } actions: {
                PillButton(title: "Start", systemImage: "play.fill", action: start)
                    .disabled(stats.words == 0)
                    .help("Start the teleprompter (⌘↩)")
            } figure: { size in
                DraftIconView(draft: draft, size: size, blinks: true)
            }
        } else {
            Paper.background
        }
    }

    @ViewBuilder private var script: some View {
        if let draft = store.selected {
            ScriptEditor(text: Binding(get: { store.selected?.text ?? "" }, set: { store.update(draft.id, text: $0) }),
                         selection: selection, placeholder: "Your script…")
                .id(draft.id)
        } else {
            ContentUnavailableView {
                Text("No Drafts")
            } actions: {
                Button("New Draft") { store.add() }
            }
        }
    }

    /// Newest first by creation, not by edit, so typing never reshuffles the shelf.
    @ViewBuilder private func shelf(width: CGFloat) -> some View {
        let drafts = Array(store.drafts.reversed())
        let capacity = Shelf.capacity(width: width) - 1   // New Draft
        let all = drafts.count <= capacity
        let shown = Shelf.visible(drafts.map(\.id), capacity: all ? capacity : capacity - 1, guest: store.selectedID)
        ForEach(shown, id: \.self) { id in
            if let draft = drafts.first(where: { $0.id == id }) {
                ShelfItem(title: draft.title, isSelected: id == store.selectedID) { store.selectedID = id } figure: {
                    DraftIconView(draft: draft, size: Shelf.tile)
                }
                .contextMenu { DraftMenuItems(draft: draft) }
            }
        }
        if !all {
            ShelfButton(title: "All Drafts", systemImage: "ellipsis") { showsAll = true }
                .popover(isPresented: $showsAll, arrowEdge: .popoverAbove) { DraftPicker().paperPopover() }
        }
        ShelfButton(title: "New Draft (⌘N)", systemImage: "plus") { store.add() }
    }
}

/// The context menu of a draft, on the shelf and in the list.
struct DraftMenuItems: View {
    @Environment(DraftStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    let draft: Draft

    var body: some View {
        Button("Duplicate") { store.duplicate(draft.id) }
        Divider()
        Button("Delete", role: .destructive) { store.delete(draft.id, undoManager: undoManager) }
    }
}

/// Every draft, most recently edited first, with search. Opens when the shelf is full.
struct DraftPicker: View {
    @Environment(DraftStore.self) private var store
    @Environment(PrompterController.self) private var prompter
    @State private var query = ""

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            PickerSearchField(prompt: "Search drafts", query: $query)
            List(filtered, selection: $store.selectedID) { draft in
                HStack(spacing: 10) {
                    DraftIconView(draft: draft, size: 32)
                    Text(draft.title).font(.mono(13, .medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(TextStats.format(TextStats(draft.text).duration(atWPM: prompter.wpm)))
                        .font(.monoCaption).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .contextMenu { DraftMenuItems(draft: draft) }
                .listRowSeparator(.hidden)
            }
            .scrollContentBackground(.hidden)
            .pickerList()
            .overlay { if filtered.isEmpty { ContentUnavailableView.search(text: query) } }
        }
        .frame(width: 320, height: 440)
    }

    private var filtered: [Draft] {
        query.isEmpty ? store.sorted : store.sorted.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }
}
