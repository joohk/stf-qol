import AppKit

// Conflict Watch: toasts for Star Traders: Frontiers faction conflicts.
//
//   --save-dir DIR          watch another save folder (default: ~/Library/StarTradersFrontiers_Mods)
//   --demo                  show the sample toasts once at launch
//   --render-sample DIR     write the sample toasts as PNG files into DIR and quit (nothing is shown on screen)
//   --print-status          read the save once, print the status and the active conflicts, and quit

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

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = AppController(arguments: arguments)
app.delegate = controller
app.run()
