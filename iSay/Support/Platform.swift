import SwiftUI

#if os(macOS)
typealias PlatformColor = NSColor
typealias PlatformFont = NSFont
#else
typealias PlatformColor = UIColor
typealias PlatformFont = UIFont
#endif

/// What the interface calls the device it runs on. iSay is one app for the Mac and the iPad.
enum Device {
    #if os(macOS)
    static let name = "Mac"
    static let settings = "System Settings"
    static let intelligenceSystem = "macOS 26"
    static let translationSystem = "macOS 15"
    #else
    static let name = "iPad"
    static let settings = "Settings"
    static let intelligenceSystem = "iPadOS 26"
    static let translationSystem = "iPadOS 18"
    #endif
}

extension EnvironmentValues {
    /// The page's side margin; smaller in a narrow iPad window.
    @Entry var pageMargin: CGFloat = 56
    /// Room above the mode switch, for the iPad's status bar.
    @Entry var barInset: CGFloat = 0
}

extension View {
    /// Small text buttons take a finger from a little further away; the layout stays the same.
    @ViewBuilder func touchTarget() -> some View {
        #if os(macOS)
        self
        #else
        padding(12).contentShape(Rectangle()).padding(-12)
        #endif
    }
}

extension View {
    /// Plain rows for the lists in popovers; the iPad would put every section on a gray card.
    @ViewBuilder func pickerList() -> some View {
        #if os(macOS)
        self
        #else
        listStyle(.plain).listSectionSpacing(.compact)
        #endif
    }
}

extension Edge {
    /// `arrowEdge` for a popover above or below its button. The Mac means the button's edge by it,
    /// the iPad the popover's.
    #if os(macOS)
    static let popoverAbove = Edge.top, popoverBelow = Edge.bottom
    #else
    static let popoverAbove = Edge.bottom, popoverBelow = Edge.top
    #endif
}
