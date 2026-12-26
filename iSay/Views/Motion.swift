import SwiftUI

/// The app's motion: short, and only in answer to something you did. Interface parts glide;
/// pixel figures move in whole pixels of their own art, without in-between frames.
enum Motion {
    /// Something moves to a new place.
    static let move = Animation.snappy(duration: 0.24, extraBounce: 0)
    /// Something appears, goes or changes color.
    static let fade = Animation.easeOut(duration: 0.18)
    /// A button gives under the pointer.
    static let press = Animation.easeOut(duration: 0.1)

    /// Where a new figure stands on its way up, in art pixels below its place.
    static let rise = [3, 2, 1, 0]
    static let riseStep = Duration.milliseconds(45)
}

/// A figure that steps up into its place when it appears.
struct RisingFigure<Figure: View>: View {
    let size: CGFloat
    @ViewBuilder let figure: Figure
    @State private var pixelsBelow = Motion.rise[0]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        figure
            .offset(y: reduceMotion ? 0 : CGFloat(pixelsBelow) * size / CGFloat(PixelAvatar.size))
            .animation(nil, value: pixelsBelow)
            .task {
                for step in Motion.rise.dropFirst() {
                    try? await Task.sleep(for: Motion.riseStep)
                    pixelsBelow = step
                }
            }
    }
}

extension View {
    /// `animation(_:value:)` that stands still under Reduce Motion.
    func motion<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}
