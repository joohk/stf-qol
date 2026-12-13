import AppKit

// Conflict Watch: toasts for Star Traders: Frontiers faction conflicts.
//
//   --save-dir DIR          watch another save folder (default: ~/Library/StarTradersFrontiers_Mods)
//   --demo                  show the sample toasts once at launch
//   --render-sample DIR     write the sample toasts as PNG files into DIR and quit (nothing is shown on screen)
//   --print-status          read the save once, print the status and the active conflicts, and quit
//   --open-panel [zones]    open the event log (or zone details) at launch

let arguments = CommandLine.arguments

if let i = arguments.firstIndex(of: "--render-sample"), i + 1 < arguments.count {
    _ = NSApplication.shared
    let dir = (arguments[i + 1] as NSString).expandingTildeInPath
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    var names = Names()
    if let j = arguments.firstIndex(of: "--names-from"), j + 1 < arguments.count {
        names = SnapshotReader.loadNames(forSave: (arguments[j + 1] as NSString).expandingTildeInPath + "/game_1.db",
                                         tempDir: NSTemporaryDirectory() + "conflict-watch-render")
    }
    var ok = true
    for detail in Settings.Detail.allCases {
        var s = Settings()
        s.detail = detail
        for (k, toast) in SampleToasts.make(names: names, settings: s).enumerated() {
            let path = "\(dir)/sample-\(detail.rawValue)-\(k + 1).png"
            if let data = ToastView(content: toast).pngData() {
                ok = ((try? data.write(to: URL(fileURLWithPath: path))) != nil) && ok
                print(path)
            } else {
                ok = false
            }
        }
    }
    exit(ok ? 0 : 1)
}

if arguments.contains("--print-status") {
    // Reads the save once, the way the app does, and prints what it found. Nothing is shown on screen.
    var dir = SaveFiles.modsSaveDir
    if let i = arguments.firstIndex(of: "--save-dir"), i + 1 < arguments.count {
        dir = (arguments[i + 1] as NSString).expandingTildeInPath
    }
    let settings = Settings.load(from: .standard)
    let watcher = Watcher(saveDir: dir, types: ConflictTypes(learned: settings.learnedTypeMap))
    var update: WatchUpdate?
    for _ in 0..<20 {
        update = watcher.check()
        if update != nil { break }
        Thread.sleep(forTimeInterval: 0.5)  // the game is writing: try again
    }
    guard let update else {
        print("The save stayed busy for 10 seconds; try again.")
        exit(1)
    }
    print(update.status.summary)
    if let snap = update.snapshot {
        let formatter = EventFormatter(names: update.names, types: update.types, snapshot: snap)
        for c in snap.conflicts.values.sorted(by: { $0.id < $1.id }) {
            print("  #\(c.id) type \(c.type): \(formatter.menuLine(for: c))")
        }
    }
    exit(0)
}

/// Reads the save once, as the app does (retrying while the game writes).
func readOnce(_ dir: String) -> WatchUpdate? {
    let settings = Settings.load(from: .standard)
    let watcher = Watcher(saveDir: dir, types: ConflictTypes(learned: settings.learnedTypeMap))
    for _ in 0..<20 {
        if let u = watcher.check() { return u }
        Thread.sleep(forTimeInterval: 0.5)
    }
    return nil
}

func saveDirArgument() -> String {
    if let i = arguments.firstIndex(of: "--save-dir"), i + 1 < arguments.count {
        return (arguments[i + 1] as NSString).expandingTildeInPath
    }
    return SaveFiles.modsSaveDir
}

if arguments.contains("--print-log") {
    // The event log as the panel builds it, as text. Nothing is shown on screen.
    guard let u = readOnce(saveDirArgument()), let snap = u.snapshot else { print("No save read."); exit(1) }
    let entries = LogBook.build(lines: u.allLines, snapshot: snap, names: u.names, types: u.types)
    for e in entries {
        let head = [e.title, e.subtitle, e.detail].compactMap { $0 }.joined(separator: " | ")
        print("day \(e.day) [\(e.kind.rawValue)/\(e.tier)] \(head.isEmpty ? e.text : head)  {\(e.factions.sorted().map { u.names.short($0) }.joined(separator: ","))}")
    }
    exit(0)
}

if let i = arguments.firstIndex(of: "--render-panel"), i + 1 < arguments.count {
    // Draws the companion panel's tabs into PNG files without showing them.
    _ = NSApplication.shared
    let dir = (arguments[i + 1] as NSString).expandingTildeInPath
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    guard let u = readOnce(saveDirArgument()), let snap = u.snapshot else { print("No save read."); exit(1) }
    let entries = LogBook.build(lines: u.allLines, snapshot: snap, names: u.names, types: u.types)
    let panel = CompanionPanel(remembersFrame: false)
    panel.setFrame(NSRect(x: 0, y: 0, width: 540, height: 760), display: false)
    var marker = ReadMarker.upTo(entries, seenCount: 0)
    if let lastSys = entries.last(where: { $0.table == "SystemLog" })?.id { marker.ids["SystemLog"] = max(0, lastSys - 3) }
    var startFilter = LogFilter()
    if let j = arguments.firstIndex(of: "--render-filter"), j + 1 < arguments.count,
       let preset = LogFilter.presets.first(where: { $0.name.lowercased().hasPrefix(arguments[j + 1].lowercased()) }) {
        startFilter = preset.filter
    }
    panel.log.setFilter(startFilter)
    panel.log.update(entries: entries, names: u.names, standings: snap.standings, currentDay: snap.turn, marker: marker)
    panel.log.panelOpened(marker: marker)
    panel.setStatus(u.status.summary)
    panel.setNewCount(panel.log.newCount)
    let formatter = PlaceFormatter(galaxy: u.galaxy, names: u.names, types: u.types, intel: snap.intel, standings: snap.standings,
                                   conflicts: Array(snap.conflicts.values), contactKinds: u.contactKinds, turn: snap.turn)
    panel.places.update(formatter: formatter, names: u.names, playerRegion: snap.playerRegion)
    for tab in ["log", "zones"] {
        panel.show(tab: tab)
        guard let content = panel.contentView else { continue }
        content.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        guard let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { continue }
        content.cacheDisplay(in: content.bounds, to: rep)
        let path = "\(dir)/panel-\(tab).png"
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print(path)
    }
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = AppController(arguments: arguments)
app.delegate = controller
app.run()
