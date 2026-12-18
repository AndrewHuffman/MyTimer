import Foundation

public struct RGB: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }
}

/// A timer color. Both variants are dark enough to carry white text.
public struct PaletteColor: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let light: RGB
    public let dark: RGB

    public func rgb(dark isDark: Bool) -> RGB { isDark ? dark : light }
}

public enum Palette {
    public static let all: [PaletteColor] = [
        PaletteColor(id: "red", name: "Red", light: RGB(hex: 0xD93D42), dark: RGB(hex: 0xE5484D)),
        PaletteColor(id: "orange", name: "Orange", light: RGB(hex: 0xD06A0A), dark: RGB(hex: 0xE5801F)),
        PaletteColor(id: "amber", name: "Amber", light: RGB(hex: 0xA87B08), dark: RGB(hex: 0xBF8F0F)),
        PaletteColor(id: "green", name: "Green", light: RGB(hex: 0x2B9A66), dark: RGB(hex: 0x30A46C)),
        PaletteColor(id: "teal", name: "Teal", light: RGB(hex: 0x0E9888), dark: RGB(hex: 0x12A594)),
        PaletteColor(id: "blue", name: "Blue", light: RGB(hex: 0x0B68CB), dark: RGB(hex: 0x3B8DF0)),
        PaletteColor(id: "purple", name: "Purple", light: RGB(hex: 0x7C4DCC), dark: RGB(hex: 0x8E5FE0)),
        PaletteColor(id: "pink", name: "Pink", light: RGB(hex: 0xC2298A), dark: RGB(hex: 0xD6409F)),
    ]

    public static func color(id: String) -> PaletteColor {
        all.first { $0.id == id } ?? all[0]
    }

    /// The first color no existing timer uses; cycles once all are taken.
    public static func nextColorID(used: [String]) -> String {
        if let free = all.first(where: { !used.contains($0.id) }) { return free.id }
        return all[used.count % all.count].id
    }
}
