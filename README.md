# iSay

A native macOS app for the text-to-speech voices already built into your Mac. It has a reader that reads text aloud, a teleprompter and an on-device speech writer.

Each voice gets its own generated pixel-art portrait, and each draft its own pixel icon. The rest of the app is set in SF Mono.

## Features

### Voices

- Browse the system voices by language, with search and favorites. Each voice has a portrait generated from its name, and the mouth moves while it speaks.
- Paste text, open a text file or type, then **Read Aloud**. Each word is highlighted as it is spoken.
- Change the speed in words per minute while the voice is speaking.
- **Export…** saves the speech as an audio file (M4A, WAV, AIFF or CAF). The arrow next to it copies the same text as a ready-to-run `say` command.

### Teleprompter

- Drafts are saved automatically, each with its own pixel icon. The header shows the word count, character count and reading time.
- The prompter runs right in the main window: the sidebar and toolbar step aside, and Esc brings them back. It has a 3‑2‑1 countdown and a focus band on the line to read. It also offers several themes, a mirror mode for beam-splitter rigs, and either a monospaced or a proportional font.
- **Read Aloud mode:** a voice reads the script and the scrolling follows the spoken words.
- **Phone remote:** scan a QR code and control the prompter from a phone on the same Wi-Fi. Every link carries a random token.

### Speech Writer

The Writer button is in the toolbar, and the same actions are under Edit ▸ Speech Writer. An action works on the selection, or on the whole text when nothing is selected.

| Action | What it does | Needs |
| --- | --- | --- |
| Rewrite for Listening | Short sentences with no parentheses, links or list markers; spells out hard abbreviations | Apple Intelligence (macOS 26) |
| Fit to Time… | Shortens or lengthens the text to a target reading time | Apple Intelligence (macOS 26) |
| Spell Out for Voice | Writes numbers, dates, units and symbols the way a speaker would say them | — |
| Translate To | English, Spanish or Italian; afterwards it switches to the same character's voice in that language | macOS 15 |

- Each result opens in a Before / After preview where you can **Listen**, **Try Again** or **Replace**. Replace can be undone with ⌘Z.
- In the teleprompter, the result can also become a new draft.
- Everything runs on device.

## Requirements

- macOS 14 Sonoma or later.
- **Translate To** needs macOS 15.
- **Rewrite for Listening** and **Fit to Time** need macOS 26 with Apple Intelligence turned on.
- Liquid Glass controls appear on macOS 26. Earlier versions use standard controls.
- The Speech Writer understands English, Spanish and Italian.

## Building

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is generated from `project.yml`:

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

```bash
open iSay.xcodeproj
```

To build and run the tests from the command line:

```bash
xcodebuild -scheme iSay -destination 'platform=macOS' -derivedDataPath build test
```

When you add or remove source files, run `xcodegen generate` again.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘1 / ⌘2 | Voices / Teleprompter |
| ⌘↩ | Read Aloud, or Start Teleprompter |
| ⌥⌘P | Pause / Resume |
| ⌘. | Stop |
| ⌥⌘→ / ⌥⌘← | Faster / Slower |
| ⌘N | New Draft |
| ⌘O | Open Text File… |
| ⇧⌘E | Export Audio… |
| ⌘D | Duplicate Draft |

**In the prompter**

| Key | Action |
| --- | --- |
| Space | Pause / resume |
| → / ← | Faster / slower |
| ↑ / ↓ | Bigger / smaller text |
| ⇧↑ / ⇧↓ | Jump back / forward three lines |
| M | Mirror |
| F | Focus band |
| T | Next theme |
| R | Restart |
| Esc | Exit |

## Project layout

```
iSay/
  App/        app entry point, menus and commands
  Models/     drafts and export formats
  Speech/     the speech controller (AVSpeechSynthesizer)
  Prompter/   the prompter window, its controller and the phone remote
  Writer/     the speech writer: chunking, prompts, diff, formatter, Foundation Models
  Support/    pixel avatars, draft icons, palette, helpers
  Views/      SwiftUI views and the style kit
  Resources/  app icon and assets
iSayTests/    unit tests
docs/         design specs and implementation plans
```

## Credits

The draft icon patterns use the algorithm of [minidenticons](https://github.com/laurentpayot/minidenticons) by Laurent Payot (MIT).

## License

[MIT](LICENSE) © 2026 Andy Legenki
