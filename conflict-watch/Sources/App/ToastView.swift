import AppKit

extension Accent {
    var color: NSColor {
        switch self {
        case .war: return NSColor(calibratedRed: 0.93, green: 0.33, blue: 0.30, alpha: 1)
        case .trade: return NSColor(calibratedRed: 0.96, green: 0.72, blue: 0.26, alpha: 1)
        case .covert: return NSColor(calibratedRed: 0.68, green: 0.50, blue: 0.97, alpha: 1)
        case .alliance: return NSColor(calibratedRed: 0.38, green: 0.82, blue: 0.48, alpha: 1)
        case .neutral: return NSColor(calibratedRed: 0.66, green: 0.70, blue: 0.76, alpha: 1)
        case .info: return NSColor(calibratedRed: 0.38, green: 0.67, blue: 0.97, alpha: 1)
        }
    }
}

/// One toast: a dark card with a coloured edge (red for wars, amber for trade, violet for spies and duels, green
/// for alliances). Drawn in `draw(_:)` rather than with layers so it can also be rendered off screen.
final class ToastView: NSView {
    static let width: CGFloat = 380
    private static let insets = NSEdgeInsets(top: 11, left: 19, bottom: 12, right: 14)

    let content: ToastContent
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    init(content: ToastContent) {
        self.content = content
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 60))

        let textWidth = Self.width - Self.insets.left - Self.insets.right
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.edgeInsets = Self.insets
        stack.translatesAutoresizingMaskIntoConstraints = false

        stack.addArrangedSubview(label(content.title, font: .systemFont(ofSize: 13, weight: .bold),
                                       color: content.accent.color.blended(withFraction: 0.25, of: .white) ?? content.accent.color,
                                       width: textWidth))
        stack.addArrangedSubview(label(content.subtitle, font: .systemFont(ofSize: 12.5, weight: .semibold),
                                       color: NSColor(white: 0.95, alpha: 1), width: textWidth))
        if !content.lines.isEmpty {
            stack.setCustomSpacing(5, after: stack.arrangedSubviews[1])
        }
        for line in content.lines {
            stack.addArrangedSubview(label(line, font: .systemFont(ofSize: 11.5), color: NSColor(white: 0.74, alpha: 1),
                                           width: textWidth))
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(equalToConstant: Self.width),
        ])
        layoutSubtreeIfNeeded()
        setFrameSize(NSSize(width: Self.width, height: ceil(fittingSize.height)))
        setAccessibilityRole(.group)
        setAccessibilityLabel(([content.title, content.subtitle] + content.lines).joined(separator: ". "))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func label(_ text: String, font: NSFont, color: NSColor, width: CGFloat) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = font
        l.textColor = color
        l.isSelectable = false
        l.preferredMaxLayoutWidth = width
        l.lineBreakMode = .byWordWrapping
        return l
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        NSColor(calibratedRed: 0.075, green: 0.085, blue: 0.11, alpha: 0.96).setFill()
        card.fill()
        NSGraphicsContext.saveGraphicsState()
        card.addClip()
        content.accent.color.setFill()
        NSRect(x: 0, y: 0, width: 5, height: bounds.height).fill()
        NSGraphicsContext.restoreGraphicsState()
        content.accent.color.withAlphaComponent(0.45).setStroke()
        card.lineWidth = 1
        card.stroke()
    }

    // MARK: - Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    /// The toast as a PNG, without putting anything on screen.
    func pngData(scale: CGFloat = 2) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale),
                                         pixelsHigh: Int(bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = bounds.size
        cacheDisplay(in: bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }
}

/// A borderless panel that floats over everything, full-screen games included, on every Space, and never takes
/// focus from the game.
final class ToastPanel: NSPanel {
    init(view: ToastView) {
        super.init(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        // The game draws its full-screen window at the status-bar level (25); the screen-saver level is above it.
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        appearance = NSAppearance(named: .darkAqua)
        contentView = view
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
