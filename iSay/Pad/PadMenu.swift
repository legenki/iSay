#if os(iOS)
import SwiftUI

/// What the Mac keeps in its menu bar, behind one button at the end of the mode bar.
struct PadMenu: View {
    @Environment(SpeechWriter.self) private var writer
    @Environment(\.undoManager) private var undoManager
    let actions: AppActions
    /// nil when there's nothing to export.
    let export: ((ExportFormat) -> Void)?
    @State private var showsSettings = false

    var body: some View {
        Menu {
            Section {
                Button("New Draft", systemImage: "plus", action: actions.newDraft)
                Button("Open Text File…", systemImage: "folder", action: actions.openFile)
                if let export {
                    Menu("Export Audio", systemImage: "square.and.arrow.up") {
                        ForEach(ExportFormat.allCases) { format in Button(format.title) { export(format) } }
                    }
                }
            }
            Section {
                Menu("Speech Writer", systemImage: "sparkles") {
                    WriterMenuItems(writer: writer, hooks: actions.writer)
                }
                .disabled(actions.writer == nil)
                Button("Undo", systemImage: "arrow.uturn.backward") { undoManager?.undo() }
                    .disabled(undoManager?.canUndo != true)
            }
            if actions.mode == .prompter {
                Section {
                    Button("Duplicate Draft", systemImage: "plus.square.on.square") { actions.duplicateDraft?() }
                        .disabled(actions.duplicateDraft == nil)
                    Button("Delete Draft", systemImage: "trash", role: .destructive) { actions.deleteDraft?() }
                        .disabled(actions.deleteDraft == nil)
                }
            }
            Section {
                Button("Settings", systemImage: "gearshape") { showsSettings = true }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Paper.outline)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More")
        .sheet(isPresented: $showsSettings) {
            NavigationStack {
                SettingsView()
                    .navigationTitle("Settings")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showsSettings = false } }
                    }
            }
            .font(.monoBody)
        }
    }
}

/// A finished file on its way out of the app.
struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }

    /// Where to render the audio; the name is what the other app will see.
    static func url(for text: String, voice: String?, format: ExportFormat) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(ExportFormat.fileName(for: text, voice: voice))
            .appendingPathExtension(format.fileExtension)
    }
}

/// The system share sheet: Save to Files, AirDrop and the rest.
struct ShareSheet: UIViewControllerRepresentable {
    let file: SharedFile

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
