import AppKit
import MyTimerCore

/// Everything that affects how a pill looks. Equatable so an unchanged pill is never redrawn.
struct PillContent: Equatable {
    var time: String
    var color: PaletteColor
    /// Swapped fill and text colors; alternated once a second to flash a finished timer.
    var inverted: Bool
    /// Paused.
    var dimmed: Bool
}

/// Draws one timer in the menu bar as a small rounded pill: its time on its
/// color, nothing else. It sits inside a status item button and lets clicks
/// pass through to it.
final class TimerPillView: NSView {
    private static let height: CGFloat = 16
    private static let padding: CGFloat = 5
    private static let cornerRadius: CGFloat = 4
    private static let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)

    var content: PillContent? {
        didSet {
            guard content != oldValue else { return }
            // Laid out once per change: macOS redraws this view several times
            // per update (once for each display's copy of the menu bar).
            if let content {
                let text = attributedText(for: content)
                layout = (text, text.size())
            } else {
                layout = nil
            }
            needsDisplay = true
        }
    }

    private var layout: (text: NSAttributedString, size: NSSize)?

    /// Width of the pill for the current content.
    var pillWidth: CGFloat {
        guard let layout else { return 0 }
        return ceil(layout.size.width) + Self.padding * 2
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let content, let layout else { return }
        let fill: NSColor = content.inverted
            ? .white
            : content.color.nsColor(for: effectiveAppearance).withAlphaComponent(content.dimmed ? 0.45 : 1)

        let width = pillWidth
        let rect = NSRect(
            x: ((bounds.width - width) / 2).rounded(),
            y: ((bounds.height - Self.height) / 2).rounded(),
            width: width,
            height: Self.height
        )
        fill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius).fill()

        layout.text.draw(at: NSPoint(x: rect.minX + Self.padding, y: rect.midY - layout.size.height / 2))
    }

    private func attributedText(for content: PillContent) -> NSAttributedString {
        let textColor: NSColor = content.inverted ? content.color.light.nsColor : .white
        let time = content.dimmed ? "❙❙ " + content.time : content.time
        return NSAttributedString(string: time, attributes: [
            .font: Self.timeFont,
            .foregroundColor: textColor,
        ])
    }
}
