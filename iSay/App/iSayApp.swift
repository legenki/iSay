import AVFoundation
import SwiftUI

@main
struct iSayApp: App {
    @State private var speech: SpeechController
    @State private var drafts = DraftStore()
    @State private var prompter: PrompterController
    @State private var writer: SpeechWriter

    init() {
        #if os(macOS)
        // The paper look is light only. The teleprompter still follows its own reading theme.
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        // One window with modes; tabs would only duplicate it.
        NSWindow.allowsAutomaticWindowTabbing = false
        #else
        // Read aloud even when the iPad is muted, like an audiobook.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        #endif
        let speech = SpeechController()
        _speech = State(initialValue: speech)
        _prompter = State(initialValue: PrompterController())
        _writer = State(initialValue: SpeechWriter(model: TextModels.system()))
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
                #if os(macOS)
                .frame(minWidth: 900, minHeight: 540)
                .roomyTitleBar()
                #else
                .preferredColorScheme(.light)
                #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 720)
        #endif
        .commands { AppCommands(speech: speech, writer: writer, prompter: prompter) }

        #if os(macOS)
        Settings {
            SettingsView()
                .environment(speech)
                .environment(prompter)
                .environment(\.locale, .ui)
                .font(.monoBody)
        }
        #endif
    }
}
