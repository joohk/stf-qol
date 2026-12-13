import Foundation

/// Reads what Conflict Watch needs from a copy of a save, and names from the galaxy map.
enum SnapshotReader {
    static let logTables = ["SystemLog", "CaptainsLog", "ShipsLog"]

    struct Result {
        var snapshot: Snapshot
        /// Log lines newer than the cursor passed in (none without a cursor).
        var newLines: [LogLine]
        /// Every "... have begun a ... Conflict." line the save holds, old or new, to learn the names of conflict kinds.
        var startLines: [LogLine]
    }

    /// Reads a snapshot. `cursor` is the previous snapshot's log cursor: lines newer than it are returned.
    /// Without one (the first read of a campaign) no new lines are returned, only the cursor.
    static func read(_ db: SQLiteDB, savePath: String, cursor: [String: Int]?) throws -> Result {
        guard db.tableExists("GameData"), db.tableExists("GameConflict") else {
            throw SQLiteError(description: "not a Star Traders: Frontiers save (no GameData or GameConflict table)")
        }
        let gameData = try db.query("SELECT * FROM GameData ORDER BY _id LIMIT 1").first ?? [:]
        let turn = gameData["turn"]?.int ?? 0
        let captain = gameData["characterId"]?.int ?? 0
        let title = gameData["gameTitle"]?.string ?? ""
        let playerRegion = gameData["regionId"]?.int ?? 0

        var conflicts: [Int: Conflict] = [:]
        for row in try db.query("SELECT * FROM GameConflict") {
            if let c = Conflict(row: row) { conflicts[c.id] = c }
        }

        var standings: [Int: Standing] = [:]
        if db.tableExists("CharacterRank") {
            for row in try db.query("SELECT * FROM CharacterRank") {
                if let s = Standing(row: row) { standings[s.factionId] = s }
            }
        }

        var contactNames: [Int: String] = [:]
        let contactIds = Set(conflicts.values.map(\.contactId).filter { $0 > 0 })
        if !contactIds.isEmpty, db.tableExists("GameContact") {
            let list = contactIds.sorted().map(String.init).joined(separator: ",")
            for row in try db.query("SELECT _id, displayName FROM GameContact WHERE _id IN (\(list))") {
                if let id = row["_id"]?.int, let name = row["displayName"]?.string, !name.isEmpty {
                    contactNames[id] = name
                }
            }
        }

        var newCursor: [String: Int] = [:]
        var lines: [LogLine] = []
        var startLines: [LogLine] = []
        for table in logTables where db.tableExists(table) {
            let maxId = try db.query("SELECT MAX(_id) AS m FROM \(table)").first?["m"]?.int ?? 0
            newCursor[table] = maxId
            let starts = try db.query(
                "SELECT _id, gameTurn, logEntry FROM \(table) WHERE logEntry LIKE '% have begun a%' ORDER BY _id DESC LIMIT 2000")
            for row in starts {
                guard let id = row["_id"]?.int, let text = row["logEntry"]?.string else { continue }
                startLines.append(LogLine(table: table, id: id, turn: row["gameTurn"]?.int ?? -1, text: text))
            }
            guard let since = cursor?[table], maxId > since else { continue }
            let rows = try db.query(
                "SELECT _id, gameTurn, logEntry FROM \(table) WHERE _id > ? ORDER BY _id LIMIT 500", [.int(Int64(since))])
            for row in rows {
                guard let id = row["_id"]?.int, let text = row["logEntry"]?.string else { continue }
                lines.append(LogLine(table: table, id: id, turn: row["gameTurn"]?.int ?? turn, text: text))
            }
        }

        let snapshot = Snapshot(
            saveKey: "\(savePath)#\(captain)#\(title.hashValue)",
            turn: turn,
            playerRegion: playerRegion,
            conflicts: conflicts,
            standings: standings,
            contactNames: contactNames,
            logCursor: newCursor
        )
        return Result(snapshot: snapshot, newLines: lines, startLines: startLines)
    }

    /// Faction and quadrant names from a galaxy map database (map_<n>.db in the save folder, or the Mods build's
    /// map_1.mp3, which is the same format).
    static func readNames(_ db: SQLiteDB) throws -> Names {
        var names = Names()
        if db.tableExists("MapFaction") {
            for row in try db.query("SELECT _id, factionName FROM MapFaction") {
                if let id = row["_id"]?.int, let n = row["factionName"]?.string, !n.isEmpty {
                    names.factions[id] = n
                }
            }
        }
        if db.tableExists("MapQuadrant") {
            for row in try db.query("SELECT regionId, name FROM MapQuadrant WHERE active = 1") {
                if let id = row["regionId"]?.int, let n = row["name"]?.string, !n.isEmpty {
                    names.quadrants[id] = n
                }
            }
        }
        return names
    }

    /// The map files that may go with a save, best first.
    static func mapCandidates(forSave savePath: String) -> [String] {
        let dir = (savePath as NSString).deletingLastPathComponent
        var out: [String] = []
        if let slot = SaveFiles.slot(ofName: (savePath as NSString).lastPathComponent) {
            out.append("\(dir)/map_\(slot).db")
        }
        let others = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
            .filter { $0.hasPrefix("map_") && $0.hasSuffix(".db") }
            .sorted()
            .map { "\(dir)/\($0)" }
        out.append(contentsOf: others.filter { !out.contains($0) })
        out.append(SaveFiles.modsAppResources + "/map_1.mp3")
        return out
    }

    /// Names for a save: the first readable map that has factions in it. Every file is read through a copy.
    static func loadNames(forSave savePath: String, tempDir: String) -> Names {
        for path in mapCandidates(forSave: savePath) where SaveFiles.isPlainSQLite(path) {
            guard case .copied(let copy) = SaveFiles.stableCopy(of: path, into: tempDir, settle: 0) else { continue }
            defer { SaveFiles.removeCopy(copy) }
            if let db = try? SQLiteDB(readOnly: copy), let names = try? readNames(db), !names.factions.isEmpty {
                return names
            }
        }
        return Names()
    }
}
