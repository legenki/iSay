import AppKit
import AVFoundation
import SwiftUI

extension VoiceInfo {
    var avatar: PixelAvatar { AvatarCache.shared.avatar(name: name, gender: avatarGender) }

    private var avatarGender: PixelAvatar.Gender {
        switch gender {
        case .female: .female
        case .male: .male
        default: .unknown
        }
    }
}

/// Avatars and their frame images, built once per voice name.
final class AvatarCache {
    static let shared = AvatarCache()
    private var avatars: [String: PixelAvatar] = [:]
    private var images: [String: [CGImage]] = [:]

    func avatar(name: String, gender: PixelAvatar.Gender) -> PixelAvatar {
        if let a = avatars[name] { return a }
        let a = PixelAvatar(name: name, gender: gender)
        avatars[name] = a
        return a
    }

    func image(_ avatar: PixelAvatar, _ frame: PixelAvatar.Frame) -> CGImage? {
        if let frames = images[avatar.name] { return frames[frame.rawValue] }
        let frames = PixelAvatar.Frame.allCases.compactMap { avatar.cgImage($0) }
        guard frames.count == PixelAvatar.Frame.allCases.count else { return nil }
        images[avatar.name] = frames
        return frames[frame.rawValue]
    }

    /// A crisp, nearest-neighbour NSImage for places that only take images (menus).
    func nsImage(_ avatar: PixelAvatar, size: CGFloat) -> NSImage {
        let cg = image(avatar, .idle)
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let cg, let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: rect)
            return true
        }
    }
}

extension PixelAvatar {
    /// A short blink every few seconds, offset per name so figures don't blink in unison.
    static func isBlinking(at date: Date, name: String) -> Bool {
        let offset = Double(Palette.hash(name) % 1000) / 1000 * 4
        return (date.timeIntervalSinceReferenceDate + offset).truncatingRemainder(dividingBy: 4.2) < 0.15
    }
}

/// The pixel-art persona of a voice. While the voice speaks, its mouth moves;
/// large avatars also blink now and then.
struct PixelAvatarView: View {
    let voice: VoiceInfo
    var size: CGFloat = 32
    var isSpeaking = false
    var blinks = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion || !(isSpeaking || blinks) {
                sprite(isSpeaking ? .open : .idle)
            } else {
                TimelineView(.periodic(from: .now, by: PixelAvatar.talkStep)) { context in
                    sprite(frame(at: context.date))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func frame(at date: Date) -> PixelAvatar.Frame {
        let t = date.timeIntervalSinceReferenceDate
        if isSpeaking {
            let cycle = PixelAvatar.talkCycle
            return cycle[Int(t / PixelAvatar.talkStep) % cycle.count]
        }
        return PixelAvatar.isBlinking(at: date, name: voice.name) ? .blink : .idle
    }

    @ViewBuilder
    private func sprite(_ frame: PixelAvatar.Frame) -> some View {
        if let cg = AvatarCache.shared.image(voice.avatar, frame) {
            Image(decorative: cg, scale: 1)
                .interpolation(.none)
                .resizable()
        }
    }
}
