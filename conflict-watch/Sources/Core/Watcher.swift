import Foundation

enum WatchStatus: Equatable {
    /// No save in the folder yet. `regularSavesFound`: the regular build has saves, which are encrypted.
    case waiting(dir: String, regularSavesFound: Bool)
    case encrypted(path: String)
    case watching(path: String, turn: Int, conflicts: Int)
    case error(String)

    var summary: String {
        switch self {
        case .waiting(let dir, let regular):
            return regular
                ? "No Mods-build save yet. Your saves are from the regular build, which encrypts them: play the Mods build."
                : "No save yet in \(SaveFiles.tildePath(dir))"
        case .encrypted(let path):
            return "\((path as NSString).lastPathComponent) is encrypted (a regular-build save). Play the Mods build."
        case .watching(let path, let turn, let n):
            let slot = SaveFiles.slot(ofName: (path as NSString).lastPathComponent).map { "slot \($0)" } ?? "save"
            return "Watching \(slot), day \(turn): \(n) active"
        case .error(let msg):
            return "Can't read the save: \(msg)"
        }
    }
}

struct WatchUpdate {
    var status: WatchStatus
    var events: [ConflictEvent] = []
    var snapshot: Snapshot?
    var names = Names()
    var types = ConflictTypes()
    var baseline: ConflictDiff.Baseline?
    /// The game's log named a conflict kind Conflict Watch didn't know yet; `types` has it.
    var learnedTypes = false
    /// Every line of the save's logs (for the log window).
    var allLines: [LogLine] = []
    var galaxy = Galaxy()
    var contactKinds: [Int: String] = [:]
}

/// Checks the save folder every so often and reports conflicts that started, ended or were extended.
final class Watcher {
    private(set) var saveDir: String
    private(set) var types: ConflictTypes
    private let tempDir: String
    private var lastStamp: SaveFiles.FileStamp?
    private var lastSnapshot: Snapshot?
    private var world = SnapshotReader.World()
    private var names: Names { world.names }
    private var namesFor: String?
    private var lastStatus: WatchStatus?
    private let queue = DispatchQueue(label: "conflict-watch.watcher")
    private var timer: DispatchSourceTimer?

    /// Called on the main queue.
    var onUpdate: ((WatchUpdate) -> Void)?

    init(saveDir: String, types: ConflictTypes,
         tempDir: String = NSTemporaryDirectory() + "conflict-watch-\(ProcessInfo.processInfo.processIdentifier)") {
        self.saveDir = saveDir
        self.types = types
        self.tempDir = tempDir
    }

    deinit {
        timer?.cancel()
        try? FileManager.default.removeItem(atPath: tempDir)
    }

    func start(interval: TimeInterval = 1.5) {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(250))
        t.setEventHandler { [weak self] in
            guard let self, let update = self.check() else { return }
            DispatchQueue.main.async { self.onUpdate?(update) }
        }
        timer = t
        t.resume()
    }

    func setSaveDir(_ dir: String) {
        queue.async {
            self.saveDir = dir
            self.lastStamp = nil
            self.lastSnapshot = nil
            self.namesFor = nil
            self.lastStatus = nil
        }
    }

    /// Forget what the game's log taught us (when the player resets it from the menu).
    func setTypes(_ types: ConflictTypes) {
        queue.async { self.types = types }
    }

    /// One check of the save folder. Returns an update when the status changed or the save did.
    /// The timer runs this on the watcher's queue; the self-tests call it directly.
    func check() -> WatchUpdate? {
        guard let stamp = SaveFiles.newestSave(in: saveDir) else {
            let regular = saveDir != SaveFiles.regularSaveDir && SaveFiles.newestSave(in: SaveFiles.regularSaveDir) != nil
            lastStamp = nil
            lastSnapshot = nil
            return statusUpdate(.waiting(dir: saveDir, regularSavesFound: regular))
        }
        if stamp == lastStamp { return nil }
        guard SaveFiles.isPlainSQLite(stamp.path) else {
            lastStamp = stamp
            lastSnapshot = nil
            return statusUpdate(.encrypted(path: stamp.path))
        }
        guard case .copied(let copy) = SaveFiles.stableCopy(of: stamp.path, into: tempDir) else {
            return nil  // the game is writing: try again next time
        }
        defer { SaveFiles.removeCopy(copy) }
        do {
            let db = try SQLiteDB(readOnly: copy)
            if namesFor != stamp.path {
                world = SnapshotReader.loadWorld(forSave: stamp.path, tempDir: tempDir)
                namesFor = stamp.path
            }
            let previous = lastSnapshot
            let read = try SnapshotReader.read(db, savePath: stamp.path, cursor: previous?.logCursor)
            let snapshot = read.snapshot
            let baseline = ConflictDiff.baseline(old: previous, new: snapshot)
            var events = ConflictDiff.events(old: previous, new: snapshot)
            // Learn kind names from every start line in the save, so conflicts already running are named right too.
            let learned = types.learn(from: read.startLines, conflicts: Array(snapshot.conflicts.values), names: names)
            // Only lines new since the last read belong to this read's events.
            let lines = baseline == nil ? read.newLines : []
            for i in events.indices {
                events[i].gameLog = ConflictTypes.gameLogLine(for: events[i].conflict, in: lines, names: names)
            }
            lastSnapshot = snapshot
            lastStamp = stamp
            let status = WatchStatus.watching(path: stamp.path, turn: snapshot.turn, conflicts: snapshot.conflicts.count)
            lastStatus = status
            return WatchUpdate(status: status, events: events, snapshot: snapshot, names: names, types: types,
                               baseline: baseline, learnedTypes: learned, allLines: read.allLines,
                               galaxy: world.galaxy, contactKinds: world.contactKinds)
        } catch {
            // Wait for the next change to the file rather than retrying the same bytes.
            lastStamp = stamp
            return statusUpdate(.error("\(error)"))
        }
    }

    private func statusUpdate(_ status: WatchStatus) -> WatchUpdate? {
        guard status != lastStatus else { return nil }
        lastStatus = status
        return WatchUpdate(status: status, names: names, types: types)
    }
}
