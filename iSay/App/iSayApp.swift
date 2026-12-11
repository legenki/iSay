import SwiftUI

@main
struct iSayApp: App {
    @State private var speech: SpeechController
    @State private var drafts = DraftStore()
    @State private var prompter: PrompterController
    @State private var writer: SpeechWriter

    init() {
        // The paper look is light only. The teleprompter window still follows its own reading theme.
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        let speech = SpeechController()
        _speech = State(initialValue: speech)
        _prompter = State(initialValue: PrompterController(speech: speech))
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
        }
        .defaultSize(width: 1040, height: 680)
        .commands { AppCommands(speech: speech, writer: writer) }

        Window("Teleprompter", id: "prompter") {
            PrompterView()
                .font(.monoBody)
                .environment(\.modeTheme, .prompter)
                .tint(ModeTheme.prompter.accent)
                .environment(prompter)
                .environment(speech)
                .environment(\.locale, .ui)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 800)
        .commandsRemoved()

        Settings {
            SettingsView()
                .environment(speech)
                .environment(prompter)
                .environment(\.locale, .ui)
                .font(.monoBody)
        }
    }
}
