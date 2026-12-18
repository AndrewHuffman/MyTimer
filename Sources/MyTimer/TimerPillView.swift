import AppKit
import MyTimerCore

/// Everything that affects how a pill looks. Equatable so an unchanged pill is never redrawn.
struct PillContent: Equatable {
    var name: String?
    var time: String
    var color: PaletteColor
    /// Swapped fill and text colors; alternated once a second to flash a finished timer.
    var inverted: Bool
    /// Paused.
    var dimmed: Bool
}

/// Draws one timer in the menu bar as a rounded colored pill. It sits inside
/// a status item button and lets clicks pass through to it.
final class TimerPillView: NSView {
    private static let height: CGFloat = 18
    private static let padding: CGFloat = 6
    private static let nameFont = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    private static let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)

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
        NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()

        layout.text.draw(at: NSPoint(x: rect.minX + Self.padding, y: rect.midY - layout.size.height / 2))
    }

    private func attributedText(for content: PillContent) -> NSAttributedString {
        let textColor: NSColor = content.inverted ? content.color.light.nsColor : .white
        let text = NSMutableAttributedString()
        if let name = content.name, !name.isEmpty {
            text.append(NSAttributedString(string: name + "  ", attributes: [
                .font: Self.nameFont,
                .foregroundColor: textColor.withAlphaComponent(0.85),
            ]))
        }
        let time = content.dimmed ? "❙❙ " + content.time : content.time
        text.append(NSAttributedString(string: time, attributes: [
            .font: Self.timeFont,
            .foregroundColor: textColor,
        ]))
        return text
    }
}
