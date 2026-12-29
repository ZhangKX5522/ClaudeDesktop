import SwiftUI
import AppKit

/// Configures the native macOS NSWindow to match Claude Desktop's seamless borderless-titlebar aesthetic.
struct WindowConfigurator: NSViewRepresentable {
    let backgroundColor: NSColor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                configure(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                window.backgroundColor = backgroundColor
            }
        }
    }

    private func configure(_ window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = false
        window.backgroundColor = backgroundColor
        window.minSize = NSSize(width: 980, height: 640)
        window.tabbingMode = .disallowed
        if window.frame.width < 1180 || window.frame.height < 760 {
            window.setContentSize(NSSize(width: 1360, height: 860))
            window.center()
        }
    }
}

/// Allows dragging the native macOS window cleanly from the custom header bar area.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragHostView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragHostView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
