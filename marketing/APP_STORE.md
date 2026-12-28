# App Store listing

One app record for macOS and iPadOS, bundle ID `com.legenki.isay`.

## Name
iSay: Voices & Teleprompter

## Subtitle
Hear it. Then say it.

## Promotional text
Paste a text and hear how it sounds. Then press Start, look up and read it yourself. Your phone can be the remote.

## Keywords
text to speech,tts,autocue,script,prompter,read aloud,speech,reader,narrator,remote,podcast,toast

## Description
Hear your text read aloud. Then say it yourself.

iSay is a small native app with two modes: the system voices already on your device, and a calm teleprompter.

VOICES
• Type, paste or open a text file and press Read. Each word lights up as it is spoken.
• Every voice is a pixel character that talks along.
• Search all installed voices by language and keep your favorites on the shelf.
• Change the speed while the voice is speaking.
• Save the speech as an audio file.

TELEPROMPTER
• The text scrolls at your pace. The line to read is bright, the rest is faded.
• Set the words per minute, the text size and the colors.
• A 3-2-1 countdown, line focus and a mirror mode for beam-splitter rigs.
• Every script gets its own little radio or TV, so you find it at a glance.

YOUR PHONE IS THE REMOTE
Scan the QR code and control the script from a phone on the same Wi-Fi. There is no second app to install.

SPEECH WRITER
• Spell out numbers, dates and symbols the way a speaker would say them.
• Translate between English, Spanish and Italian.
• Rewrite for listening, or fit a speech to a target time.
Everything happens on your device, and you see before and after.

PRIVATE
No account, no ads, no tracking. Your texts are not uploaded.

Translation needs macOS 15 or iPadOS 18. Rewrite and Fit to Time need macOS 26 or iPadOS 26 and a device with Apple Intelligence turned on. The Speech Writer works with English, Spanish and Italian. Available voices depend on what is installed on your device.

iSay is open source.

## What's New
The first release.

## Settings
- Category: Productivity. Secondary: Photo & Video
- Price: Free, every country except mainland China (it asks for a security assessment and an AI filing)
- Age rating: 4+ (answer No to every question)
- App Privacy: Data Not Collected
- Copyright: 2026 legenki.com
- Support URL: https://github.com/legenki/iSay/issues
- Marketing URL: https://github.com/legenki/iSay
- Privacy Policy URL: https://github.com/legenki/iSay/blob/main/PRIVACY.md
- Release: manually

## Notes for App Review
### Mac
No sign-in is needed. There are no purchases.

Why the app has the com.apple.security.network.server entitlement: the Phone Remote feature lets the user control the teleprompter from a phone on the same Wi-Fi. When the user opens Phone Remote, the app starts a small HTTP server (NWListener, Network framework) that listens for incoming connections from the phone's browser, serves one control page and answers its commands: play/pause, speed, text size, back/forward, restart and mirror. It stops when the teleprompter is closed. The address contains a random token, and other requests are refused. Nothing goes through the internet. Without this entitlement the phone cannot connect to the Mac.

To try it: open Teleprompter, press Start, choose Teleprompter > Phone Remote… in the menu bar, and scan the QR code with a phone on the same Wi-Fi. If macOS asks for Local Network access, please allow it.

Rewrite for Listening and Fit to Time use Apple's on-device Foundation Models and are unavailable where Apple Intelligence is off.

### iPad
No sign-in is needed.

Local network: the app asks for it only for the phone remote. To try it, open Teleprompter, press Start, then choose Teleprompter > Phone Remote (on iPad: pause, then the options menu) and scan the QR code with a phone on the same Wi-Fi. The app serves one web page on the local network while the prompter is open. The link has a random token. Nothing goes through the internet.

Rewrite for Listening and Fit to Time use Apple's on-device Foundation Models and are unavailable where Apple Intelligence is off.

## Screenshots
Mac, 2880 × 1800: `app-store/mac`. iPad 13-inch, 2064 × 2752: `app-store/ipad`. Upload in the order of the numbers.
