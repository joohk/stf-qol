import Foundation

/// Finding the game's saves and copying them safely.
///
/// Conflict Watch never opens the game's own files. It copies the save into a private temporary folder and reads
/// the copy, so it holds no lock the game could trip over, and it keeps a copy only if nothing changed while
/// copying and no write was in progress.
enum SaveFiles {
    /// Where the Mods build of Star Traders: Frontiers keeps its saves on a Mac.
    static var modsSaveDir: String { NSHomeDirectory() + "/Library/StarTradersFrontiers_Mods" }
    /// Where the regular build keeps its saves. Those are encrypted, so they're only checked to explain why
    /// nothing shows.
    static var regularSaveDir: String { NSHomeDirectory() + "/Library/StarTradersFrontiers" }
    /// The Mods build's game data, used for faction and quadrant names when the save folder has no map.
    static var modsAppResources: String {
        NSHomeDirectory()
            + "/Library/Application Support/Steam/steamapps/common/Star Traders Frontiers/StarTradersFrontiers_Mods.app/Contents/Resources"
    }

    struct FileStamp: Equatable {
        let path: String
        let modified: Date
        let size: Int
    }

    /// "game_<slot>.db"; backups such as "game_1.db.1" don't count.
    static func isSaveName(_ name: String) -> Bool {
        slot(ofName: name) != nil
    }

    static func slot(ofName name: String) -> Int? {
        guard name.hasPrefix("game_"), name.hasSuffix(".db") else { return nil }
        return Int(name.dropFirst(5).dropLast(3))
    }

    /// The save the game wrote most recently.
    static func newestSave(in dir: String) -> FileStamp? {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return nil }
        var best: FileStamp?
        for name in names where isSaveName(name) {
            guard let s = stamp(dir + "/" + name) else { continue }
            if best == nil || s.modified > best!.modified {
                best = s
            }
        }
        return best
    }

    static func stamp(_ path: String) -> FileStamp? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let modified = attrs[.modificationDate] as? Date,
              let size = (attrs[.size] as? NSNumber)?.intValue
        else { return nil }
        return FileStamp(path: path, modified: modified, size: size)
    }

    /// Plain SQLite starts with this header. The regular build's saves are encrypted and don't.
    static func isPlainSQLite(_ path: String) -> Bool {
        guard let fh = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? fh.close() }
        return fh.readData(ofLength: 16) == Data("SQLite format 3\0".utf8)
    }

    /// True while a write is in progress: SQLite's rollback journal exists and its header isn't zeroed.
    static func hasHotJournal(_ path: String) -> Bool {
        let journal = path + "-journal"
        guard let s = stamp(journal), s.size > 0, let fh = FileHandle(forReadingAtPath: journal) else { return false }
        defer { try? fh.close() }
        return fh.readData(ofLength: 8).contains { $0 != 0 }
    }

    enum CopyResult: Equatable {
        case copied(String)
        /// The game is writing; try again on the next check.
        case busy
        case missing
    }

    /// Copies `path` into `dir` under a fresh name. `settle` is how long the file must have been unchanged.
    static func stableCopy(of path: String, into dir: String, settle: TimeInterval = 0.3) -> CopyResult {
        let fm = FileManager.default
        guard let before = stamp(path) else { return .missing }
        if hasHotJournal(path) || Date().timeIntervalSince(before.modified) < settle {
            return .busy
        }
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let dest = dir + "/" + UUID().uuidString + ".db"
        do {
            try fm.copyItem(atPath: path, toPath: dest)
            // A write-ahead log holds committed changes not yet in the main file: copy it alongside.
            if fm.fileExists(atPath: path + "-wal") {
                try fm.copyItem(atPath: path + "-wal", toPath: dest + "-wal")
            }
        } catch {
            removeCopy(dest)
            return .busy
        }
        guard let after = stamp(path), after == before, !hasHotJournal(path) else {
            removeCopy(dest)
            return .busy
        }
        return .copied(dest)
    }

    static func removeCopy(_ path: String) {
        let fm = FileManager.default
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? fm.removeItem(atPath: path + suffix)
        }
    }

    /// Replaces the home folder with "~", for text a player might paste into a bug report.
    static func tildePath(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}
