import SwiftUI

@main
struct iSayApp: App {
    @State private var speech: SpeechController
    @State private var drafts = DraftStore()
    @State private var prompter: PrompterController
    @State private var writer: SpeechWriter

    init() {
        // The paper look is light only. The teleprompter still follows its own reading theme.
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        let speech = SpeechController()
        _speech = State(initialValue: speech)
        _prompter = State(initialValue: PrompterController())
        _writer = State(initialValue: SpeechWriter(model: TextModels.system()))
        // One window with modes; tabs would only duplicate it.
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        WindowGroup("iSay") {
            ContentView()
                .environment(speech)
                .environment(drafts)
                .environment(prompter)
                .environment(writer)
                .environment(\.locale, .ui)
                .font(.monoBody)
                .frame(minWidth: 900, minHeight: 540)
                .roomyTitleBar()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 720)
        .commands { AppCommands(speech: speech, writer: writer, prompter: prompter) }

        Settings {
            SettingsView()
                .environment(speech)
                .environment(prompter)
                .environment(\.locale, .ui)
                .font(.monoBody)
        }
    }
}
