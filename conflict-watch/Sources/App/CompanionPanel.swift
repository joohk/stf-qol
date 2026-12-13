import AppKit

/// The companion window: the event log and zone details, in one panel that floats just above the full-screen game
/// (the game's window sits at the status-bar level, 25; this is 26, under the toasts and menus). It never activates
/// the app and only takes the keyboard when a search field is clicked; Return or Esc hands it back to the game.
final class CompanionPanel: NSPanel, NSWindowDelegate {
    let log = LogViewController()
    let places = PlacesViewController()
    var onClose: (() -> Void)?
    var onTabChange: ((String) -> Void)?
    private let tabs = NSSegmentedControl(labels: ["Event log", "Zones"], trackingMode: .selectOne, target: nil, action: nil)
    private let body = NSView()
    private let status = NSTextField(labelWithString: "")

    /// `remembersFrame`: off for the off-screen renders, so they don't move the real panel.
    init(remembersFrame: Bool = true) {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: 540, height: min(760, screen.height - 80))
        let frame = NSRect(x: screen.maxX - size.width - 24, y: screen.maxY - size.height - 40, width: size.width, height: size.height)
        super.init(contentRect: frame, styleMask: [.titled, .closable, .resizable, .utilityWindow, .hudWindow, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Conflict Watch"
        // Set before the level: making it a floating panel resets the level to .floating.
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        appearance = NSAppearance(named: .darkAqua)
        minSize = NSSize(width: 440, height: 380)
        delegate = self
        if remembersFrame {
            setFrameAutosaveName("ConflictWatchCompanion")
            if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(self.frame) }) { setFrame(frame, display: false) }
        }

        let content = NSView()
        content.wantsLayer = true
        content.layer?.backgroundColor = Theme.panelBackground.cgColor
        tabs.target = self
        tabs.action = #selector(tabChanged)
        tabs.selectedSegment = 0
        tabs.controlSize = .small
        status.font = .systemFont(ofSize: 10.5)
        status.textColor = Theme.textMeta
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let top = NSStackView(views: [tabs, status])
        top.spacing = 10
        top.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 4, right: 10)
        for v in [top, body] {
            v.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(v)
        }
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: content.topAnchor),
            top.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            top.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            body.topAnchor.constraint(equalTo: top.bottomAnchor),
            body.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        contentView = content
        show(tab: "log")
    }

    override var canBecomeMain: Bool { false }

    var currentTab: String { tabs.selectedSegment == 1 ? "zones" : "log" }

    func show(tab: String) {
        tabs.selectedSegment = tab == "zones" ? 1 : 0
        body.subviews.forEach { $0.removeFromSuperview() }
        let v = tab == "zones" ? places.view : log.view
        v.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: body.topAnchor), v.bottomAnchor.constraint(equalTo: body.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: body.leadingAnchor), v.trailingAnchor.constraint(equalTo: body.trailingAnchor),
        ])
    }

    func setStatus(_ text: String) {
        status.stringValue = text
    }

    func setNewCount(_ n: Int) {
        tabs.setLabel(n > 0 ? "Event log (\(n))" : "Event log", forSegment: 0)
    }

    @objc private func tabChanged() {
        show(tab: currentTab)
        onTabChange?(currentTab)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    // ⌘F searches the visible tab; Esc closes the panel when nothing else wants it.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "f" {
            if currentTab == "zones" { places.focusSearch() } else { log.focusSearch() }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// Finding the game, to follow it and to hand the keyboard back.
enum GameApp {
    static func running() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { isGame($0) }
    }

    static func isGame(_ app: NSRunningApplication) -> Bool {
        (app.bundleURL?.path ?? app.executableURL?.path ?? "").contains("StarTradersFrontiers")
    }

    /// Gives the keyboard back to the game, if it's running.
    static func activate() {
        if #available(macOS 14.0, *) {
            running()?.activate()
        } else {
            running()?.activate(options: [])
        }
    }
}
