import AppKit

/// The menu-bar item and its menu, the settings, and the glue between the watcher, the toasts and the companion
/// panel (event log and zone details).
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate, LogViewDelegate {
    static let wikiURL = URL(string: "https://github.com/joohk/stf-qol/wiki/Conflict-Watch")!

    /// The app's own preferences (io.github.joohk.conflictwatch).
    private let defaults = UserDefaults.standard
    private(set) var settings = Settings()
    private var statusItem: NSStatusItem!
    private lazy var toasts = ToastCenter(settings: { [unowned self] in self.settings })
    private var watcher: Watcher!
    private let arguments: [String]

    // What the last update said, for the menu.
    private var status: WatchStatus = .waiting(dir: SaveFiles.modsSaveDir, regularSavesFound: false)
    private var snapshot: Snapshot?
    private var names = Names()
    private var types = ConflictTypes()
    private var recent: [(day: Int, toast: ToastContent)] = []

    // The companion panel.
    private var panel: CompanionPanel?
    private var hotKey: HotKey?
    private var logEntries: [LogEntry] = []
    private var allLines: [LogLine] = []
    private var galaxy = Galaxy()
    private var contactKinds: [Int: String] = [:]
    private var campaignKey: String?
    private var campaign = CampaignState()
    /// The panel was hidden because another app came in front of the game (it comes back with the game).
    private var hiddenForGame = false

    init(arguments: [String]) {
        self.arguments = arguments
        super.init()
    }

    var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = Settings.load(from: defaults)
        types = ConflictTypes(learned: settings.learnedTypeMap)
        if let i = arguments.firstIndex(of: "--save-dir"), i + 1 < arguments.count {
            settings.saveDir = (arguments[i + 1] as NSString).expandingTildeInPath
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "flag.2.crossed", accessibilityDescription: "Conflict Watch")
            image?.isTemplate = true
            button.image = image
            if image == nil { button.title = "CW" }
            button.toolTip = "Conflict Watch"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        watcher = Watcher(saveDir: settings.saveDir ?? SaveFiles.modsSaveDir, types: types)
        watcher.onUpdate = { [weak self] update in self?.handle(update) }
        watcher.start()
        refreshIcon()
        applyHotKey()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appActivated(_:)),
                                                          name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if let i = arguments.firstIndex(of: "--open-panel") {
            let tab = i + 1 < arguments.count && arguments[i + 1] == "zones" ? "zones" : "log"
            showPanel(tab: tab)
        } else if settings.panelOpen {
            showPanel()
        }

        if arguments.contains("--demo") {
            showTestToasts()
        }
    }

    // MARK: - Updates from the watcher

    private func handle(_ update: WatchUpdate) {
        status = update.status
        names = update.names
        if let s = update.snapshot { snapshot = s }
        if case .watching = update.status {} else { snapshot = nil }
        if update.learnedTypes {
            types = update.types
            settings.learnedTypeMap = types.learned
            settings.save(to: defaults)
        }
        refreshIcon()
        if let snap = update.snapshot {
            galaxy = update.galaxy
            contactKinds = update.contactKinds
            allLines = update.allLines
            updateCampaign(snap, events: update.events)
        }
        refreshPanel()

        guard let snap = update.snapshot, !update.events.isEmpty else { return }
        let formatter = EventFormatter(names: names, types: types, snapshot: snap)
        let shown = update.events.filter {
            EventFilter.shouldShow($0, types: types, standings: snap.standings, settings: settings)
        }
        let contents = shown.map {
            formatter.content(for: $0, detail: settings.detail, includeGameLog: settings.includeGameLog)
        }
        // Everything goes to Recent, shown or filtered, so a missed or hidden change can still be looked up.
        let all = update.events.map { formatter.content(for: $0, detail: .full, includeGameLog: true) }
        recent.insert(contentsOf: all.reversed().map { (day: snap.turn, toast: $0) }, at: 0)
        if recent.count > 30 { recent.removeLast(recent.count - 30) }
        toasts.show(ToastBatcher.collapse(contents, limit: max(2, settings.maxVisible + 2)))
    }

    private func refreshIcon() {
        guard let button = statusItem?.button else { return }
        let problem: Bool
        switch status {
        case .watching: problem = false
        default: problem = true
        }
        button.appearsDisabled = settings.muted || problem
        button.toolTip = "Conflict Watch: " + status.summary + (settings.muted ? " (muted)" : "")
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(disabled("Conflict Watch \(version)"))
        menu.addItem(disabled(status.summary))
        menu.addItem(.separator())

        let active = activeConflicts()
        let activeItem = NSMenuItem(title: "Active conflicts (\(active.count))", action: nil, keyEquivalent: "")
        let activeMenu = NSMenu()
        if active.isEmpty {
            activeMenu.addItem(disabled(snapshot == nil ? "No save read yet" : "None right now"))
        } else {
            let formatter = EventFormatter(names: names, types: types, snapshot: snapshot)
            for c in active {
                let item = action(formatter.menuLine(for: c), #selector(showConflict(_:)))
                item.representedObject = c.id
                activeMenu.addItem(item)
            }
        }
        activeItem.submenu = activeMenu
        menu.addItem(activeItem)

        let recentItem = NSMenuItem(title: "Recent", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu()
        if recent.isEmpty {
            recentMenu.addItem(disabled("Nothing since Conflict Watch started"))
        } else {
            for (i, r) in recent.enumerated() {
                let item = action("Day \(r.day): \(r.toast.title): \(r.toast.subtitle)", #selector(showRecent(_:)))
                item.tag = i
                recentMenu.addItem(item)
            }
        }
        recentItem.submenu = recentMenu
        menu.addItem(recentItem)
        menu.addItem(.separator())

        let unread = unreadCount()
        let log = action(unread > 0 ? "Event log (\(unread) new)\u{2026}" : "Event log\u{2026}", #selector(openLog))
        log.keyEquivalent = settings.hotkeyEnabled ? "l" : ""
        log.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(log)
        menu.addItem(action("Zone details\u{2026}", #selector(openZones)))
        menu.addItem(.separator())

        let mute = action("Mute toasts", #selector(toggleMute))
        mute.state = settings.muted ? .on : .off
        menu.addItem(mute)
        menu.addItem(action("Show a test toast", #selector(showTestToastsAction)))
        menu.addItem(action("Dismiss all toasts", #selector(dismissAll)))
        menu.addItem(optionsItem())
        menu.addItem(.separator())

        menu.addItem(action("Open the save folder", #selector(openSaveFolder)))
        menu.addItem(action("Use another save folder\u{2026}", #selector(chooseSaveFolder)))
        if settings.saveDir != nil {
            menu.addItem(action("Use the Mods build's save folder", #selector(resetSaveFolder)))
        }
        menu.addItem(action("Copy diagnostics for a bug report", #selector(copyDiagnostics)))
        menu.addItem(action("Help (wiki)", #selector(openWiki)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Conflict Watch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func optionsItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Toast options", action: nil, keyEquivalent: "")
        let m = NSMenu()

        m.addItem(choice("Show for", [("5 seconds", 5.0), ("8 seconds", 8.0), ("12 seconds", 12.0), ("20 seconds", 20.0),
                                      ("30 seconds", 30.0), ("Until clicked", 0.0)],
                         current: settings.durationSeconds) { [unowned self] v in self.settings.durationSeconds = v })
        m.addItem(choice("Position", Settings.Position.allCases.map { ($0.label, $0) },
                         current: settings.position) { [unowned self] v in self.settings.position = v })
        m.addItem(choice("Sound", [("None", ""), ("Glass", "Glass"), ("Ping", "Ping"), ("Submarine", "Submarine"),
                                   ("Hero", "Hero"), ("Purr", "Purr"), ("Tink", "Tink")],
                         current: settings.sound) { [unowned self] v in
            self.settings.sound = v
            if !v.isEmpty { NSSound(named: NSSound.Name(v))?.play() }
        })
        m.addItem(choice("At most on screen", [("1", 1), ("2", 2), ("3", 3), ("5", 5)],
                         current: settings.maxVisible) { [unowned self] v in self.settings.maxVisible = v })
        m.addItem(choice("Detail", Settings.Detail.allCases.map { ($0.label, $0) },
                         current: settings.detail) { [unowned self] v in self.settings.detail = v })
        m.addItem(.separator())

        m.addItem(disabled("Toast me when"))
        m.addItem(toggle("A conflict starts", settings.showStarts) { [unowned self] in self.settings.showStarts.toggle() })
        m.addItem(toggle("A conflict ends", settings.showEnds) { [unowned self] in self.settings.showEnds.toggle() })
        m.addItem(toggle("Alliances form or end", settings.showAlliances) { [unowned self] in self.settings.showAlliances.toggle() })
        m.addItem(toggle("A conflict's end is pushed back", settings.showExtensions) { [unowned self] in self.settings.showExtensions.toggle() })
        m.addItem(.separator())

        m.addItem(choice("Which factions", Settings.FactionFilter.allCases.map { ($0.label, $0) },
                         current: settings.filter) { [unowned self] v in self.settings.filter = v })
        m.addItem(toggle("Quote the game's log line", settings.includeGameLog) { [unowned self] in self.settings.includeGameLog.toggle() })
        m.addItem(.separator())
        m.addItem(disabled("Event log and zone panel"))
        m.addItem(toggle("\u{2303}\u{2325}L shows and hides it", settings.hotkeyEnabled) { [unowned self] in
            self.settings.hotkeyEnabled.toggle()
            self.applyHotKey()
        })
        m.addItem(toggle("Hide it when the game isn't in front", settings.followGame) { [unowned self] in self.settings.followGame.toggle() })
        m.addItem(choice("Opacity", [("100%", 1.0), ("90%", 0.9), ("80%", 0.8), ("70%", 0.7)], current: settings.panelOpacity) { [unowned self] v in
            self.settings.panelOpacity = v
            self.panel?.alphaValue = CGFloat(v)
        })
        if !settings.learnedTypes.isEmpty {
            m.addItem(.separator())
            m.addItem(action("Forget conflict names learned from the log", #selector(forgetLearnedTypes)))
        }
        item.submenu = m
        return item
    }

    // MARK: - Menu helpers

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    /// A menu item that runs a closure. The closure is kept by the item.
    private final class ClosureItem: NSMenuItem {
        var run: (() -> Void)?
        @objc func fire() { run?() }
    }

    private func closureItem(_ title: String, _ run: @escaping () -> Void) -> NSMenuItem {
        let item = ClosureItem(title: title, action: #selector(ClosureItem.fire), keyEquivalent: "")
        item.target = item
        item.run = { [unowned self] in
            run()
            self.settingsChanged()
        }
        return item
    }

    private func toggle(_ title: String, _ on: Bool, _ flip: @escaping () -> Void) -> NSMenuItem {
        let item = closureItem(title, flip)
        item.state = on ? .on : .off
        return item
    }

    private func choice<T: Equatable>(_ title: String, _ options: [(String, T)], current: T,
                                      _ pick: @escaping (T) -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (label, value) in options {
            let o = closureItem(label) { pick(value) }
            o.state = value == current ? .on : .off
            sub.addItem(o)
        }
        item.submenu = sub
        return item
    }

    private func settingsChanged() {
        settings.save(to: defaults)
        toasts.settingsChanged()
        refreshIcon()
    }

    private func activeConflicts() -> [Conflict] {
        guard let snap = snapshot else { return [] }
        return snap.conflicts.values.sorted {
            let l = $0.hasEnd ? $0.turnEnding : Int.max
            let r = $1.hasEnd ? $1.turnEnding : Int.max
            return l != r ? l < r : $0.id < $1.id
        }
    }

    // MARK: - Actions

    @objc private func showConflict(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? Int, let c = snapshot?.conflicts[id] else { return }
        let formatter = EventFormatter(names: names, types: types, snapshot: snapshot)
        toasts.show([formatter.reminder(for: c)], force: true)
    }

    @objc private func showRecent(_ sender: NSMenuItem) {
        guard recent.indices.contains(sender.tag) else { return }
        toasts.show([recent[sender.tag].toast], force: true)
    }

    @objc private func toggleMute() {
        settings.muted.toggle()
        if settings.muted { toasts.dismissAll() }
        settingsChanged()
    }

    @objc private func showTestToastsAction() {
        showTestToasts()
    }

    @objc private func dismissAll() {
        toasts.dismissAll()
    }

    @objc private func forgetLearnedTypes() {
        settings.learnedTypes = [:]
        types = ConflictTypes()
        watcher.setTypes(types)
        settingsChanged()
    }

    /// Sample toasts with the player's own faction names when a map is readable.
    private func showTestToasts() {
        var sampleNames = names
        if sampleNames.factions.isEmpty {
            sampleNames = SnapshotReader.loadNames(forSave: (settings.saveDir ?? SaveFiles.modsSaveDir) + "/game_1.db",
                                                   tempDir: NSTemporaryDirectory() + "conflict-watch-sample")
        }
        toasts.show(SampleToasts.make(names: sampleNames, settings: settings), force: true)
    }

    @objc private func openSaveFolder() {
        let dir = settings.saveDir ?? SaveFiles.modsSaveDir
        if FileManager.default.fileExists(atPath: dir) {
            NSWorkspace.shared.open(URL(fileURLWithPath: dir))
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: (dir as NSString).deletingLastPathComponent))
        }
    }

    @objc private func chooseSaveFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: settings.saveDir ?? SaveFiles.modsSaveDir)
        panel.message = "Choose the folder that holds the game's game_1.db"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.saveDir = url.path
        watcher.setSaveDir(url.path)
        settingsChanged()
    }

    @objc private func resetSaveFolder() {
        settings.saveDir = nil
        watcher.setSaveDir(SaveFiles.modsSaveDir)
        settingsChanged()
    }

    @objc private func copyDiagnostics() {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var lines = [
            "Conflict Watch \(version)",
            "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            "Save folder: \(SaveFiles.tildePath(settings.saveDir ?? SaveFiles.modsSaveDir))",
            "Status: \(status.summary)",
            "Names: \(names.factions.count) factions, \(names.quadrants.count) quadrants",
        ]
        if let snap = snapshot {
            lines.append("Day \(snap.turn), \(snap.conflicts.count) conflicts, types \(Set(snap.conflicts.values.map(\.type)).sorted())")
        }
        lines.append("Learned names: \(settings.learnedTypes.isEmpty ? "none" : settings.learnedTypes.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", "))")
        if !logEntries.isEmpty {
            let byKind = Dictionary(grouping: logEntries, by: \.kind).map { "\($0.key.rawValue) \($0.value.count)" }.sorted()
            let unknown = Set(logEntries.filter { $0.kind == .other }.map { "\($0.table):\($0.category)" }).sorted()
            lines.append("Log: \(logEntries.count) lines (\(byKind.joined(separator: ", ")))" + (unknown.isEmpty ? "" : ", unknown \(unknown.joined(separator: " "))"))
        }
        lines.append("Galaxy: \(galaxy.planets.count) planets")
        lines.append("Options: \(settings.durationSeconds)s, \(settings.position.rawValue), max \(settings.maxVisible), \(settings.detail.rawValue), filter \(settings.filter.rawValue), muted \(settings.muted)")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
    }

    // MARK: - Companion panel

    @objc private func openLog() { showPanel(tab: "log") }
    @objc private func openZones() { showPanel(tab: "zones") }

    private func makePanel() -> CompanionPanel {
        if let panel { return panel }
        let p = CompanionPanel()
        p.alphaValue = CGFloat(settings.panelOpacity)
        p.log.delegate = self
        p.log.setFilter(settings.logFilter)
        p.places.onFocusBack = { GameApp.activate() }
        p.onClose = { [weak self] in
            guard let self else { return }
            self.settings.panelOpen = false
            self.settings.save(to: self.defaults)
            self.markRead()
        }
        p.onTabChange = { [weak self] tab in
            guard let self else { return }
            self.settings.panelTab = tab
            self.settings.save(to: self.defaults)
        }
        p.show(tab: settings.panelTab)
        panel = p
        refreshPanel()
        return p
    }

    private func showPanel(tab: String? = nil) {
        let p = makePanel()
        if let tab { p.show(tab: tab); settings.panelTab = tab }
        let wasVisible = p.isVisible
        p.orderFrontRegardless()
        hiddenForGame = false
        settings.panelOpen = true
        settings.save(to: defaults)
        if !wasVisible { p.log.panelOpened(marker: campaign.marker ?? ReadMarker()) }
    }

    private func togglePanel() {
        if let p = panel, p.isVisible { p.close() } else { showPanel() }
    }

    private func applyHotKey() {
        hotKey?.unregister()
        hotKey = nil
        if settings.hotkeyEnabled {
            hotKey = HotKey { [weak self] in self?.togglePanel() }
        }
    }

    /// Hide with the game: another app in front hides the panel; the game coming back brings it back.
    @objc private func appActivated(_ note: Notification) {
        guard settings.followGame, let p = panel, settings.panelOpen,
              let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        if GameApp.isGame(app) {
            if hiddenForGame {
                p.orderFrontRegardless()
                hiddenForGame = false
            }
        } else if app.processIdentifier != ProcessInfo.processInfo.processIdentifier, GameApp.running() != nil, p.isVisible {
            p.orderOut(nil)
            hiddenForGame = true
        }
    }

    /// Loads the campaign's own file when the campaign changes, records conflict ends the log didn't mention, and
    /// rebuilds the log.
    private func updateCampaign(_ snap: Snapshot, events: [ConflictEvent]) {
        if campaignKey != snap.campaignKey {
            campaignKey = snap.campaignKey
            campaign = CampaignState.load(key: snap.campaignKey)
        }
        var changed = false
        for e in events where e.kind == .ended && e.gameLog == nil {
            let c = e.conflict
            campaign.seen.append(SeenEnd(day: e.turn, factionA: c.factionA, factionB: c.factionB, type: c.type,
                                         turnStarted: c.turnStarted, scoreA: c.scoreA, scoreB: c.scoreB))
            changed = true
        }
        logEntries = LogBook.build(lines: allLines, snapshot: snap, names: names, types: types, seen: campaign.seen)
        if campaign.marker == nil {
            // First sight of this campaign: what's already there counts as read.
            campaign.marker = ReadMarker.upTo(logEntries, seenCount: campaign.seen.count)
            changed = true
        } else if let m = campaign.marker, m.clamped(to: logEntries) != m {
            campaign.marker = m.clamped(to: logEntries)
            changed = true
        }
        if campaign.lastDay != snap.turn {
            campaign.lastDay = snap.turn
            changed = true
        }
        if changed { campaign.save(key: snap.campaignKey) }
    }

    private func refreshPanel() {
        guard let p = panel else { return }
        p.setStatus(status.summary)
        let snap = snapshot
        p.log.update(entries: logEntries, names: names, standings: snap?.standings ?? [:], currentDay: snap?.turn ?? 0,
                     marker: campaign.marker ?? ReadMarker())
        p.setNewCount(p.log.newCount)
        let formatter = PlaceFormatter(galaxy: galaxy, names: names, types: types, intel: snap?.intel ?? PlaceIntel(),
                                       standings: snap?.standings ?? [:], conflicts: Array(snap?.conflicts.values ?? [:].values),
                                       contactKinds: contactKinds, turn: snap?.turn ?? 0)
        p.places.update(formatter: formatter, names: names, playerRegion: snap?.playerRegion ?? 0)
    }

    private func unreadCount() -> Int {
        guard let m = campaign.marker else { return 0 }
        return logEntries.filter { m.isNew($0) && settings.logFilter.matches($0, currentDay: snapshot?.turn ?? 0, standings: snapshot?.standings ?? [:], isNew: true, names: names) }.count
    }

    private func markRead() {
        guard let key = campaignKey else { return }
        let m = ReadMarker.upTo(logEntries, seenCount: campaign.seen.count)
        guard m != campaign.marker else { return }
        campaign.marker = m
        campaign.save(key: key)
    }

    // LogViewDelegate

    func logView(_ v: LogViewController, showConflict id: Int) {
        guard let c = snapshot?.conflicts[id] else { return }
        toasts.show([EventFormatter(names: names, types: types, snapshot: snapshot).reminder(for: c)], force: true)
    }

    func logView(_ v: LogViewController, filterChanged filter: LogFilter) {
        settings.logFilter = filter
        settings.save(to: defaults)
        panel?.setNewCount(v.newCount)
    }

    func logViewReadToEnd(_ v: LogViewController) {
        markRead()
    }

    func logViewWantsFocusBack(_ v: LogViewController) {
        GameApp.activate()
    }

    @objc private func openWiki() {
        NSWorkspace.shared.open(Self.wikiURL)
    }
}
