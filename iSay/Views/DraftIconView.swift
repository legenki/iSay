import SwiftUI

/// A draft's pixel icon, drawn crisp at the avatar size.
struct DraftIconView: View {
    let draft: Draft
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let cg = DraftIconCache.shared.image(for: draft.id) {
                Image(decorative: cg, scale: 1).interpolation(.none).resizable()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension Draft {
    /// The color of the icon's tile (0xRRGGBB), which also colors the stage and the prompter.
    var color: UInt32 { DraftIcon(seed: id.uuidString).background }
}

/// Icons are built once per draft.
final class DraftIconCache {
    static let shared = DraftIconCache()
    private var images: [UUID: CGImage] = [:]

    func image(for id: UUID) -> CGImage? {
        if let image = images[id] { return image }
        let image = DraftIcon(seed: id.uuidString).cgImage()
        images[id] = image
        return image
    }
}
