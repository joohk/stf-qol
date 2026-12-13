import Foundation

/// Reads what Conflict Watch needs from a copy of a save, and names from the galaxy map.
enum SnapshotReader {
    struct Result {
        var snapshot: Snapshot
        /// Log lines newer than the cursor passed in (none without a cursor).
        var newLines: [LogLine]
        /// Every "... have begun a ... Conflict." line the save holds, old or new, to learn the names of conflict kinds.
        var startLines: [LogLine]
        /// Every line in every log table.
        var allLines: [LogLine] = []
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
        for table in logTables(in: db) {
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

        // The whole log, for the log window. A few thousand short rows at most: read in full every time, so a
        // restored save shows exactly what it holds.
        var allLines: [LogLine] = []
        for table in logTables(in: db) {
            for row in try db.query("SELECT * FROM \(table) ORDER BY _id") {
                guard let id = row["_id"]?.int, let text = row["logEntry"]?.string else { continue }
                allLines.append(LogLine(table: table, id: id, turn: row["gameTurn"]?.int ?? -1, text: text,
                                        category: row["entryTypeId"]?.int ?? 0, regionId: row["regionId"]?.int ?? -1,
                                        contactId: row["gameContactId"]?.int ?? 0))
            }
        }
        var logContacts: [Int: LogContact] = [:]
        let named = Set(allLines.map(\.contactId).filter { $0 > 0 })
        if !named.isEmpty, db.tableExists("GameContact") {
            let list = named.sorted().map(String.init).joined(separator: ",")
            for row in try db.query("SELECT _id, displayName, factionId, characterKnows FROM GameContact WHERE _id IN (\(list))") {
                guard let id = row["_id"]?.int else { continue }
                logContacts[id] = LogContact(name: row["displayName"]?.string ?? "", factionId: row["factionId"]?.int ?? -1,
                                             known: (row["characterKnows"]?.int ?? 0) != 0)
            }
        }

        let campaign = "\(savePath)#\(captain)#\(title)"
        let snapshot = Snapshot(
            saveKey: campaign,
            turn: turn,
            playerRegion: playerRegion,
            conflicts: conflicts,
            standings: standings,
            contactNames: contactNames,
            logCursor: newCursor,
            campaignKey: stableHash(campaign),
            intel: try PlaceIntel.read(db),
            logContacts: logContacts
        )
        return Result(snapshot: snapshot, newLines: lines, startLines: startLines, allLines: allLines)
    }

    /// The save's log tables: SystemLog, CaptainsLog, ShipsLog, CrewLog, and any other "...Log" table with a logEntry
    /// column a later version of the game adds.
    static func logTables(in db: SQLiteDB) -> [String] {
        let names = (try? db.query("SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE '%Log'"))?
            .compactMap { $0["name"]?.string } ?? []
        let known = ["SystemLog", "CaptainsLog", "ShipsLog", "CrewLog"]
        let ordered = known.filter(names.contains) + names.filter { !known.contains($0) }.sorted()
        return ordered.filter { table in
            let cols = (try? db.query("PRAGMA table_info(\(table))"))?.compactMap { $0["name"]?.string } ?? []
            return cols.contains("logEntry") && cols.contains("_id")
        }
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
        loadWorld(forSave: savePath, tempDir: tempDir).names
    }

    /// Everything static that goes with a save: names, the galaxy's planets and zones, and the kinds of contact.
    struct World {
        var names = Names()
        var galaxy = Galaxy()
        /// Contact archetype names ("Merchant", "Spymaster") by Contact._id.
        var contactKinds: [Int: String] = [:]
    }

    static func loadWorld(forSave savePath: String, tempDir: String) -> World {
        var world = World()
        for path in mapCandidates(forSave: savePath) where SaveFiles.isPlainSQLite(path) {
            guard case .copied(let copy) = SaveFiles.stableCopy(of: path, into: tempDir, settle: 0) else { continue }
            defer { SaveFiles.removeCopy(copy) }
            if let db = try? SQLiteDB(readOnly: copy), let names = try? readNames(db), !names.factions.isEmpty {
                world.names = names
                world.galaxy = (try? Galaxy.read(db)) ?? Galaxy()
                break
            }
        }
        let dir = (savePath as NSString).deletingLastPathComponent
        for path in [dir + "/data.db", SaveFiles.modsAppResources + "/data.mp3"] where SaveFiles.isPlainSQLite(path) {
            guard case .copied(let copy) = SaveFiles.stableCopy(of: path, into: tempDir, settle: 0) else { continue }
            defer { SaveFiles.removeCopy(copy) }
            if let db = try? SQLiteDB(readOnly: copy), db.tableExists("Contact"),
               let rows = try? db.query("SELECT _id, typeName FROM Contact") {
                for row in rows {
                    if let id = row["_id"]?.int, let n = row["typeName"]?.string, !n.isEmpty { world.contactKinds[id] = n }
                }
                if !world.contactKinds.isEmpty { break }
            }
        }
        return world
    }
}
