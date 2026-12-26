import SwiftUI

/// A draft's radio or television, drawn crisp at the avatar size. On the stage it blinks now and then.
struct DraftIconView: View {
    let draft: Draft
    var size: CGFloat = 32
    var blinks = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if blinks && !reduceMotion {
                TimelineView(.periodic(from: .now, by: PixelAvatar.talkStep)) { context in
                    sprite(PixelAvatar.isBlinking(at: context.date, name: draft.id.uuidString) ? .blink : .idle)
                }
            } else {
                sprite(.idle)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func sprite(_ frame: DraftIcon.Frame) -> some View {
        if let cg = DraftIconCache.shared.image(for: draft.id, frame) {
            Image(decorative: cg, scale: 1).interpolation(.none).resizable()
        }
    }
}

extension Draft {
    /// The color of the mascot's tile (0xRRGGBB), which also colors the stage and the prompter.
    var color: UInt32 { DraftIcon(seed: id.uuidString).background }

    /// The mascot's frames for the phone remote.
    var mascotPNGs: [Data] {
        DraftIcon.Frame.allCases.compactMap { frame in
            DraftIconCache.shared.image(for: id, frame).flatMap {
                #if os(macOS)
                NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:])
                #else
                UIImage(cgImage: $0).pngData()
                #endif
            }
        }
    }
}

/// Mascots are drawn once per draft.
final class DraftIconCache {
    static let shared = DraftIconCache()
    private var images: [UUID: [CGImage]] = [:]

    func image(for id: UUID, _ frame: DraftIcon.Frame = .idle) -> CGImage? {
        if let frames = images[id] { return frames[frame.rawValue] }
        let icon = DraftIcon(seed: id.uuidString)
        let frames = DraftIcon.Frame.allCases.compactMap { icon.cgImage($0) }
        guard frames.count == DraftIcon.Frame.allCases.count else { return nil }
        images[id] = frames
        return frames[frame.rawValue]
    }
}
