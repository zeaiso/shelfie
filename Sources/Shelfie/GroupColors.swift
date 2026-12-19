import SwiftUI

/// The color of a group: used for its shortcuts' tiles, the marker in the list and the editor's header,
/// so you find a shortcut by color before you read it.
enum GroupColor: String, CaseIterable, Identifiable, Codable {
    case blue, purple, orange, yellow, teal, red, green, gray

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: .blue
        case .purple: .purple
        case .orange: .orange
        case .yellow: .yellow
        case .teal: .teal
        case .red: .red
        case .green: .green
        case .gray: .gray
        }
    }

    var title: String { rawValue.capitalized }

    /// A small dot in the color, for menus: they draw SwiftUI images in one color, but keep an NSImage's.
    var dot: NSImage {
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            NSColor(color).setFill()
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
        return raw.compactMapValues(GroupColor.init(rawValue:))
    }

    static func save(_ colors: [String: GroupColor], _ defaults: UserDefaults = .standard) {
        let raw = colors.mapValues(\.rawValue)
        if let data = try? JSONEncoder().encode(raw) { defaults.set(data, forKey: key) }
    }
}
