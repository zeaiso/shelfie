import SwiftUI

/// The color of a group: used for its shortcuts' tiles, its title in the list and its folder in the sidebar,
/// so you find a shortcut by color before you read it. One of eight named colors, or any hex color.
struct GroupColor: Hashable, Identifiable {
    /// A named color ("blue") or a hex color ("#FF8800"), as it's saved.
    let rawValue: String

    var id: String { rawValue }

    static let blue = GroupColor(rawValue: "blue")
    static let purple = GroupColor(rawValue: "purple")
    static let orange = GroupColor(rawValue: "orange")
    static let yellow = GroupColor(rawValue: "yellow")
    static let teal = GroupColor(rawValue: "teal")
    static let red = GroupColor(rawValue: "red")
    static let green = GroupColor(rawValue: "green")
    static let gray = GroupColor(rawValue: "gray")

    /// The named colors, offered as dots.
    static let allCases: [GroupColor] = [.blue, .purple, .orange, .yellow, .teal, .red, .green, .gray]

    /// A named color, or "#RRGGBB" (the # is optional, any case). Nil for anything else.
    init?(saved value: String) {
        if Self.allCases.contains(where: { $0.rawValue == value }) {
            rawValue = value
        } else if let hex = Self.normalizedHex(value) {
            rawValue = hex
        } else {
            return nil
        }
    }

    private init(rawValue: String) { self.rawValue = rawValue }

    /// "ff8800", "#FF8800" → "#FF8800". Nil when it isn't six hex digits.
    static func normalizedHex(_ text: String) -> String? {
        var hex = text.trimmingCharacters(in: .whitespaces).uppercased()
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, hex.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + hex
    }

    var isCustom: Bool { rawValue.hasPrefix("#") }

    var color: Color {
        switch rawValue {
        case "blue": .blue
        case "purple": .purple
        case "orange": .orange
        case "yellow": .yellow
        case "teal": .teal
        case "red": .red
        case "green": .green
        case "gray": .gray
        default: Self.color(hex: rawValue)
        }
    }

    private static func color(hex: String) -> Color {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return Color(.sRGB,
                     red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }

    var title: String { isCustom ? rawValue : rawValue.capitalized }

    /// The color as "#RRGGBB", for the hex field.
    var hex: String { isCustom ? rawValue : (Self.hex(of: color) ?? "#808080") }

    /// A SwiftUI color as "#RRGGBB", or nil if it can't be turned into sRGB.
    static func hex(of color: Color) -> String? {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }

    /// A small dot in the color, for menus: they draw SwiftUI images in one color, but keep an NSImage's.
    var dot: NSImage {
        let fill = NSColor(color)
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            fill.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    /// A color for a group nobody picked one for yet. The same name always gets the same color,
    /// on every launch (Swift's own hash changes between launches).
    static func automatic(for group: String) -> GroupColor {
        let colorful = allCases.filter { $0 != .gray }
        let sum = group.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return colorful[sum % colorful.count]
    }
}

/// The colors people picked, saved in the app's settings by group name.
enum GroupColors {
    static let key = "groupColors"
    static let groupsKey = "groups"

    static func load(_ defaults: UserDefaults = .standard) -> [String: GroupColor] {
        guard let data = defaults.data(forKey: key),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return raw.compactMapValues(GroupColor.init(saved:))
    }

    static func save(_ colors: [String: GroupColor], _ defaults: UserDefaults = .standard) {
        let raw = colors.mapValues(\.rawValue)
        if let data = try? JSONEncoder().encode(raw) { defaults.set(data, forKey: key) }
    }
}
