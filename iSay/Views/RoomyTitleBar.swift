#if os(macOS)
import AppKit
import SwiftUI

extension View {
    /// Moves the window's close, minimize and zoom buttons down and in from the corner, the way
    /// macOS does it for a window with a toolbar: the toolbar is there, but empty.
    func roomyTitleBar() -> some View { background(RoomyTitleBar()) }
}

private struct RoomyTitleBar: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            Self.addToolbar(to: window)
            // In full screen the empty toolbar would stay on top as a bar of its own.
            observe(NSWindow.willEnterFullScreenNotification, window) { $0.toolbar = nil }
            observe(NSWindow.didExitFullScreenNotification, window, Self.addToolbar)
        }

        deinit { observers.forEach(NotificationCenter.default.removeObserver) }

        private func observe(_ name: Notification.Name, _ window: NSWindow, _ action: @escaping @MainActor (NSWindow) -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated { if let window { action(window) } }
            })
        }

        private static func addToolbar(to window: NSWindow) {
            guard !window.styleMask.contains(.fullScreen) else { return }
            window.toolbar = NSToolbar()
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .none
        }
    }
}
#endif
