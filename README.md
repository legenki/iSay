# iSay

A native app for the text-to-speech voices already built into your Mac or iPad. It has a reader that reads text aloud, a teleprompter and an on-device speech writer.

Each voice is a generated pixel-art character, and each draft gets a little radio or television with a face. Whoever is selected stands on the stage at the left and colors the window; the text is on the right, and the others wait on a shelf below it. Everything else is in the menu bar.

The iPad app has the same features; [what differs](#ipad) is below.

## Features

### Voices

- The shelf shows your favorites first, then voices in your language. **…** opens every voice, by language, with search and favorites. The character's mouth moves while it speaks.
- Type, paste or open a text file (⌘O), then **Read**. Each word is highlighted as it is spoken.
- Click the words per minute to change the speed, even while the voice is speaking.
- File ▸ **Export Audio…** (⇧⌘E) saves the speech as M4A, WAV, AIFF or CAF. File ▸ **Copy say Command** copies the same text as a ready-to-run `say` command.

### Teleprompter

- Drafts are saved automatically. The stage shows the reading time at your pace.
- The prompter fills the main window with the draft's color; Esc brings the editor back. You read, and the text scrolls at the pace you set. The line to read is bright and the rest is faded, with a row of pixels for progress. It has a 3‑2‑1 countdown.
- The **Teleprompter** menu has the themes, text size, a mirror mode for beam-splitter rigs, and a monospaced or proportional font.
- Keys: Space pauses, ← → change the speed, ↑ ↓ the text size, ⇧↑ ⇧↓ jump three lines, R restarts, M mirrors, F turns the line focus on or off, T changes the theme.
- **Phone remote:** while the prompter runs, choose Teleprompter ▸ Phone Remote…, scan the QR code and control the prompter from a phone on the same Wi-Fi. The script waits while you connect. The phone shows the draft's color and mascot, the time left, the pace and the text size. Every link carries a random token.

### Speech Writer

The actions are under Edit ▸ Speech Writer; clicking the reading time on the stage opens Fit to Time. An action works on the selection, or on the whole text when nothing is selected.

| Action | What it does | Needs |
| --- | --- | --- |
| Rewrite for Listening | Short sentences with no parentheses, links or list markers; spells out hard abbreviations | Apple Intelligence (macOS 26) |
| Fit to Time… | Shortens or lengthens the text to a target reading time | Apple Intelligence (macOS 26) |
| Spell Out for Voice | Writes numbers, dates, units and symbols the way a speaker would say them | — |
| Translate To | English, Spanish or Italian; afterwards it switches to the same character's voice in that language | macOS 15 |

- Each result opens in a Before / After preview where you can **Listen**, **Try Again** or **Replace**. Replace can be undone with ⌘Z.
- In the teleprompter, the result can also become a new draft.
- Everything runs on device.

## iPad

- In landscape the stage is on the left, as on the Mac; in portrait and in narrow windows it is a band on top.
- **…** at the end of the top bar holds what the Mac keeps in its menu bar: new drafts, opening files, audio export through the share sheet, the Speech Writer, undo and settings. With a keyboard, the Mac's shortcuts work too.
- In the prompter, tap the text to pause or go on, and drag it to move. On pause you get the pace, the text size, the themes, mirror and the phone remote. The screen stays on, and the script pauses when you leave the app.
- There is no **Copy say Command**.

## Requirements

- macOS 14 Sonoma or later, or an iPad with iPadOS 17 or later.
- **Translate To** needs macOS 15 or iPadOS 18.
- **Rewrite for Listening** and **Fit to Time** need macOS 26 or iPadOS 26 with Apple Intelligence turned on.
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

The iPad app has its own scheme, `iSayPad`. A real iPad needs your development team, which you can set in `Local.xcconfig`; the simulator doesn't.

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
| ⇧⌘E | Export Audio… (in Voices) |
| ⌘D | Duplicate Draft |

**In the prompter**

| Key | Action |
| --- | --- |
| Space | Pause / resume |
| → / ← | Faster / slower |
| ↑ / ↓ | Bigger / smaller text |
| ⇧↑ / ⇧↓ | Jump back / forward three lines |
| M | Mirror |
| F | Line focus on / off |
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
  Pad/        what only the iPad app has: its menu, share sheet and prompter controls
  Support/    pixel avatars, draft icons, palette, helpers
  Views/      SwiftUI views and the style kit
  Resources/  app icon and assets
iSayTests/    unit tests
docs/         design specs and implementation plans
```

## License

[MIT](LICENSE) © 2026 Andy Legenki
