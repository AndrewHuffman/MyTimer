import AppKit
import SwiftUI

/// A borderless window that stays above every other window, on every Space
/// and over fullscreen apps, without taking keyboard focus from the app you
/// are working in. Shared by the floating timer window and the finish alert.
@MainActor
final class OverlayPanel<Content: View>: NSPanel {
    private let host: NSHostingView<Content>

    init(rootView: Content) {
        host = NSHostingView(rootView: rootView)
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        contentView = host
    }

    // MARK: - Dragging

    /// A mouse-down held back until we know whether it is a click or a drag.
    private var pendingMouseDown: NSEvent?

    /// Set this to turn the bottom-right corner into a resize grip. It is
    /// called while the corner is dragged with the wanted width as a
    /// multiple of the width when the drag began, and once more with
    /// `ended` true on release.
    var onCornerDrag: ((_ widthFactor: CGFloat, _ ended: Bool) -> Void)?
    static var cornerGripSize: CGFloat { 16 }
    private var resizeStart: (mouseX: CGFloat, width: CGFloat)?

    private var cornerWidthFactor: CGFloat {
        guard let start = resizeStart else { return 1 }
        return max(0.1, (start.width + NSEvent.mouseLocation.x - start.mouseX) / start.width)
    }

    /// `isMovableByWindowBackground` does nothing here because the SwiftUI
    /// content swallows the mouse-down, so dragging is done by hand: moving
    /// more than a few points drags the window; releasing without moving
    /// delivers the click to the content (buttons) as usual.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let point = event.locationInWindow
            if onCornerDrag != nil,
               point.x > frame.width - Self.cornerGripSize, point.y < Self.cornerGripSize {
                resizeStart = (NSEvent.mouseLocation.x, frame.width)
            } else {
                pendingMouseDown = event
            }
            return
        case .leftMouseDragged:
            if resizeStart != nil {
                onCornerDrag?(cornerWidthFactor, false)
                return
            }
            guard let down = pendingMouseDown else { break }
            let dx = event.locationInWindow.x - down.locationInWindow.x
            let dy = event.locationInWindow.y - down.locationInWindow.y
            if dx * dx + dy * dy > 9 {
                pendingMouseDown = nil
                performDrag(with: event)
            }
            return
        case .leftMouseUp:
            if resizeStart != nil {
                onCornerDrag?(cornerWidthFactor, true)
                resizeStart = nil
                return
            }
            if let down = pendingMouseDown {
                pendingMouseDown = nil
                super.sendEvent(down)
            }
        default:
            break
        }
        super.sendEvent(event)
    }

    /// Replaces the content and resizes to fit it.
    func setContent(_ rootView: Content) {
        host.rootView = rootView
        fitToContent()
    }

    /// Sizes the window to its content, keeping the top-left corner in place
    /// where the screen allows and never letting it extend off screen.
    func fitToContent() {
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        var target = NSRect(x: frame.minX, y: frame.maxY - size.height, width: size.width, height: size.height)
        if let area = (screen ?? NSScreen.main)?.visibleFrame {
            target.origin.x = max(area.minX, min(target.minX, area.maxX - target.width))
            target.origin.y = max(area.minY, min(target.minY, area.maxY - target.height))
        }
        if target != frame { setFrame(target, display: true) }
    }
}

/// The rounded backing both overlay windows draw themselves on.
struct OverlayBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.94))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            )
    }
}
