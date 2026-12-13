import AppKit

/// Colours and fonts shared by the toasts and the companion panel: dark, with colour reserved for meaning.
enum Theme {
    static let panelBackground = NSColor(calibratedRed: 0.055, green: 0.063, blue: 0.08, alpha: 1)
    static let card = NSColor(calibratedRed: 0.075, green: 0.085, blue: 0.11, alpha: 1)
    static let cardRaised = NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.14, alpha: 1)
    static let separator = NSColor(white: 1, alpha: 0.08)

    static let textPrimary = NSColor(white: 0.95, alpha: 1)
    static let textBody = NSColor(white: 0.86, alpha: 1)
    static let textSecondary = NSColor(white: 0.66, alpha: 1)
    static let textQuiet = NSColor(white: 0.55, alpha: 1)
    static let textMeta = NSColor(white: 0.45, alpha: 1)

    /// "You": your captain, your crew, factions you have ties to.
    static let teal = NSColor(calibratedRed: 0.30, green: 0.79, blue: 0.75, alpha: 1)
    /// The story.
    static let blue = Accent.info.color
    /// Background galaxy news.
    static let slate = NSColor(calibratedRed: 0.55, green: 0.59, blue: 0.65, alpha: 1)
    static let wanted = Accent.war.color
    static let newDot = NSColor(calibratedRed: 0.96, green: 0.80, blue: 0.30, alpha: 1)

    static func color(_ a: LogAccent) -> NSColor {
        switch a {
        case .conflict(let f): return Accent(f).color
        case .story: return blue
        case .captain: return teal
        case .galaxy: return slate
        }
    }

    static func color(_ q: Galaxy.Quality) -> NSColor {
        switch q {
        case .good: return Accent.alliance.color
        case .middling: return NSColor(white: 0.80, alpha: 1)
        case .poor: return NSColor(calibratedRed: 0.86, green: 0.62, blue: 0.36, alpha: 1)
        case .bad: return Accent.war.color
        case .high: return NSColor(calibratedRed: 0.62, green: 0.74, blue: 0.95, alpha: 1)
        case .low: return NSColor(white: 0.62, alpha: 1)
        }
    }

    static func symbol(_ name: String, size: CGFloat = 13, weight: NSFont.Weight = .semibold) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)
        return image?.withSymbolConfiguration(config)
    }

    /// A symbol drawn in a colour (for drawing in `draw(_:)`, where template tinting doesn't apply).
    static func tinted(_ name: String, _ color: NSColor, size: CGFloat = 13) -> NSImage? {
        guard let base = symbol(name, size: size) else { return nil }
        let img = NSImage(size: base.size, flipped: false) { rect in
            base.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        return img
    }
}
