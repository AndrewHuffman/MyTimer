import AppKit
import MyTimerCore
import SwiftUI

extension RGB {
    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

extension PaletteColor {
    func nsColor(for appearance: NSAppearance) -> NSColor {
        rgb(dark: appearance.isDark).nsColor
    }

    /// Follows the light/dark appearance of whatever view draws it.
    var color: Color {
        let light = light, dark = dark
        return Color(nsColor: NSColor(name: nil) { appearance in
            (appearance.isDark ? dark : light).nsColor
        })
    }
}
