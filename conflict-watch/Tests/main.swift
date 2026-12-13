import Foundation

// Self-tests for Conflict Watch's core. Run with tools/test.sh.
//
//   selftest                          run every test
//   selftest --make-fixture DIR       write a fixture save folder (for running the app against: --save-dir DIR)
//   selftest --fixture-step DIR N     change that fixture: 1 starts a conflict, 2 ends it, 3 starts an alliance,
//                                     4 pushes a conflict's end back

var checks = 0
var failures = 0

func check(_ ok: @autoclosure () -> Bool, _ what: String, line: Int = #line) {
    checks += 1
    if !ok() {
        failures += 1
        print("FAIL line \(line): \(what)")
    }
}

func eq<T: Equatable>(_ got: T, _ want: T, _ what: String, line: Int = #line) {
    checks += 1
    if got != want {
        failures += 1
        print("FAIL line \(line): \(what)\n     got:  \(got)\n     want: \(want)")
    }
}

// MARK: - Fixtures

let modsResources = ProcessInfo.processInfo.environment["STF_MODS_RESOURCES"] ?? SaveFiles.modsAppResources

/// The tables Conflict Watch reads, with the game's column lists. Used when the game isn't installed.
let minimalSchema = """
CREATE TABLE GameData (_id INTEGER PRIMARY KEY AUTOINCREMENT, regionId INTEGER, tileX INTEGER, tileY INTEGER, money INTEGER, difficult INTEGER, gameTitle TEXT, characterId INTEGER, currentCharacterId INTEGER, turn INTEGER, goldScale REAL, xpScale REAL, lvlScale REAL, lvlOffset INTEGER, restoreRegionId INTEGER, restoreTileX INTEGER, restoreTileY INTEGER);
CREATE TABLE GameConflict(_id INTEGER PRIMARY KEY AUTOINCREMENT, factionId INTEGER, factionId2 INTEGER, turnStarted INTEGER, turnEnding INTEGER, conflictType INTEGER, factionScore INTEGER, factionScore2 INTEGER, regionId INTEGER, gameContactId INTEGER, factionScorePlayer INTEGER, factionScore2Player INTEGER, blockId INTEGER);
CREATE TABLE CharacterRank(_id INTEGER PRIMARY KEY AUTOINCREMENT, factionId INTEGER, rep INTEGER, rank INTEGER, permit INTEGER, edict INTEGER, wanted INTEGER);
CREATE TABLE SystemLog (_id INTEGER PRIMARY KEY AUTOINCREMENT, gameTurn INTEGER, logEntry TEXT, entryTypeId INTEGER, regionId INTEGER, characterKnows INTEGER, gameContactId INTEGER);
CREATE TABLE CaptainsLog (_id INTEGER PRIMARY KEY AUTOINCREMENT, gameTurn INTEGER, logEntry TEXT, entryTypeId INTEGER, regionId INTEGER);
CREATE TABLE ShipsLog (_id INTEGER PRIMARY KEY AUTOINCREMENT, gameTurn INTEGER, logEntry TEXT, entryTypeId INTEGER, regionId INTEGER);
CREATE TABLE GameContact(_id INTEGER PRIMARY KEY AUTOINCREMENT, contactId INTEGER, createdTurn INTEGER, factionId INTEGER, faceId INTEGER, displayName TEXT, influenceScore INTEGER, influenceScoreMax INTEGER, mapZoneId INTEGER, contactRep INTEGER, characterKnows INTEGER, characterWanted INTEGER, contactUsedTurn INTEGER, missionGoalId INTEGER, missionGoalType INTEGER, storyContactId INTEGER, isStarred INTEGER, contactUsedTurnAlt INTEGER);
"""

/// The game's own save schema, when the Mods build is installed. It opens a transaction and leaves committing to
/// the game, so a COMMIT is added.
func realSchema() -> String? {
    guard let raw = try? String(contentsOfFile: modsResources + "/datag.mp3", encoding: .isoLatin1) else { return nil }
    return raw.replacingOccurrences(of: "\r", with: "") + "\nCOMMIT;\n"
}

let schema = realSchema()
let schemaSource = schema == nil ? "built-in schema" : "the game's save schema"

/// Invented names, so no game text is needed.
let factionNames = [1: "Alpha Combine", 2: "Beta League", 3: "Gamma Union", 4: "Delta Reach"]

final class Fixture {
    let dir: String
    let path: String

    init(dir: String, slot: Int = 1, turn: Int = 100, captain: Int = 7) throws {
        self.dir = dir
        self.path = "\(dir)/game_\(slot).db"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(atPath: path)
        try write(schema ?? minimalSchema)
        try write("""
            INSERT INTO GameData (regionId, gameTitle, characterId, turn) VALUES (11, 'Test Captain', \(captain), \(turn));
            INSERT INTO CharacterRank (factionId, rep, rank, permit, edict, wanted) VALUES (1, 120, 3, 0, 0, 0), (2, -40, 0, 0, 0, 1), (3, 5, 0, 0, 0, 0);
            INSERT INTO GameContact (_id, displayName) VALUES (55, 'Test Contact');
            INSERT INTO SystemLog (gameTurn, logEntry) VALUES (\(turn), 'An old line.');
            """)
        let map = try SQLiteDB(creating: "\(dir)/map_\(slot).db")
        try map.exec("""
            CREATE TABLE MapFaction (_id INTEGER PRIMARY KEY AUTOINCREMENT, factionName TEXT, factionType INTEGER);
            CREATE TABLE MapQuadrant (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, regionId INTEGER, active INTEGER, factionId INTEGER);
            INSERT INTO MapQuadrant (name, regionId, active, factionId) VALUES ('Test Reach', 11, 1, 1), ('Far Drift', 12, 1, 2), ('Unused', 13, -1, 0);
            """)
        for (id, name) in factionNames {
            try map.exec("INSERT INTO MapFaction (_id, factionName, factionType) VALUES (\(id), '\(name)', 1);")
        }
        age()
    }

    /// Runs SQL against the save, the way the game would, then makes the file look settled.
    func write(_ sql: String) throws {
        let db = try SQLiteDB(creating: path)
        try db.exec(sql)
        age()
    }

    func age() {
        // A fresh timestamp each time (so the watcher sees a change) that is old enough to count as settled.
        try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-5)], ofItemAtPath: path)
    }

    func turn(_ t: Int) throws { try write("UPDATE GameData SET turn = \(t);") }
}

func fixtureNames() -> Names {
    var n = Names()
    n.factions = factionNames
    n.quadrants = [11: "Test Reach", 12: "Far Drift"]
    return n
}

let tmpRoot = NSTemporaryDirectory() + "conflict-watch-tests-\(ProcessInfo.processInfo.processIdentifier)"

// MARK: - Fixture commands

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--make-fixture"), i + 1 < args.count {
    let f = try Fixture(dir: args[i + 1])
    print("Wrote \(f.path) (\(schemaSource)). Run the app with --save-dir \(args[i + 1]), then --fixture-step.")
    exit(0)
}
if let i = args.firstIndex(of: "--fixture-step"), i + 2 < args.count, let step = Int(args[i + 2]) {
    let dir = args[i + 1]
    let db = try SQLiteDB(creating: dir + "/game_1.db")
    let turn = try db.query("SELECT turn FROM GameData").first?["turn"]?.int ?? 100
    let next = turn + 1
    let sql: String
    switch step {
    case 1: sql = """
        INSERT INTO GameConflict (_id, factionId, factionId2, turnStarted, turnEnding, conflictType, factionScore, factionScore2, regionId, gameContactId, factionScorePlayer, factionScore2Player, blockId) VALUES (1, 1, 2, \(next), \(next + 60), 4, 0, 0, 11, 55, 0, 0, 0);
        INSERT INTO SystemLog (gameTurn, logEntry) VALUES (\(next), 'Alpha Combine and Beta League have begun a Solar War Conflict.');
        """
    case 2: sql = "UPDATE GameConflict SET factionScore = 90, factionScore2 = 140, factionScorePlayer = 12 WHERE _id = 1; DELETE FROM GameConflict WHERE _id = 1;"
    case 3: sql = "INSERT INTO GameConflict (_id, factionId, factionId2, turnStarted, turnEnding, conflictType) VALUES (2, 3, 4, \(next), -1, 6);"
    case 4: sql = "UPDATE GameConflict SET turnEnding = turnEnding + 30 WHERE turnEnding >= 0;"
    default: print("steps are 1 to 4"); exit(2)
    }
    try db.exec(sql + "\nUPDATE GameData SET turn = \(next);")
    print("Step \(step) applied (day \(next)).")
    exit(0)
}

// MARK: - Save files

func testSaveFiles() throws {
    check(SaveFiles.isSaveName("game_1.db"), "game_1.db is a save")
    check(SaveFiles.isSaveName("game_12.db"), "game_12.db is a save")
    check(!SaveFiles.isSaveName("game_1.db.1"), "a backup isn't a save")
    check(!SaveFiles.isSaveName("game_x.db"), "game_x.db isn't a save")
    check(!SaveFiles.isSaveName("core.db"), "core.db isn't a save")
    eq(SaveFiles.slot(ofName: "game_3.db"), 3, "slot number")

    let dir = tmpRoot + "/files"
    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let fm = FileManager.default
    for (name, age) in [("game_1.db", -50.0), ("game_2.db", -10.0), ("game_2.db.1", -1.0), ("core.db", -2.0)] {
        fm.createFile(atPath: "\(dir)/\(name)", contents: Data("x".utf8))
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(age)], ofItemAtPath: "\(dir)/\(name)")
    }
    eq(SaveFiles.newestSave(in: dir)?.path, "\(dir)/game_2.db", "newest save skips backups and core.db")
    check(!SaveFiles.isPlainSQLite("\(dir)/game_2.db"), "random bytes aren't SQLite")

    // Journals
    let save = "\(dir)/game_2.db"
    fm.createFile(atPath: save + "-journal", contents: Data(repeating: 0, count: 512))
    check(!SaveFiles.hasHotJournal(save), "a zeroed journal (persist mode, idle) isn't a write in progress")
    eq(kind(SaveFiles.stableCopy(of: save, into: dir + "/copies")), "copied", "copy works with an idle journal")
    fm.createFile(atPath: save + "-journal", contents: Data([0xd9, 0xd5, 0x05, 0xf9, 0x20, 0xa1, 0x63, 0xd7]))
    check(SaveFiles.hasHotJournal(save), "a journal with a header is a write in progress")
    eq(kind(SaveFiles.stableCopy(of: save, into: dir + "/copies")), "busy", "no copy while writing")
    try fm.removeItem(atPath: save + "-journal")

    // Settle time
    try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: save)
    eq(kind(SaveFiles.stableCopy(of: save, into: dir + "/copies")), "busy", "no copy of a file written a moment ago")
    eq(kind(SaveFiles.stableCopy(of: dir + "/nope.db", into: dir + "/copies")), "missing", "missing file")

    eq(SaveFiles.tildePath(NSHomeDirectory() + "/Library/X"), "~/Library/X", "home folder shown as ~")
}

/// stableCopy returns a fresh path each time: compare only the case.
func kind(_ r: SaveFiles.CopyResult) -> String {
    switch r {
    case .copied(let p):
        SaveFiles.removeCopy(p)
        return "copied"
    case .busy: return "busy"
    case .missing: return "missing"
    }
}

// MARK: - Conflict kinds

func testConflictTypes() {
    let n = fixtureNames()
    eq(ConflictTypes.startedKind(in: "Alpha Combine and Beta League have begun a Solar War Conflict.", a: 1, b: 2, names: n),
       "Solar War", "kind from a start line")
    eq(ConflictTypes.startedKind(in: "Beta League and Alpha Combine have begun a Trade Ban Conflict.", a: 1, b: 2, names: n),
       "Trade Ban", "names in the other order")
    eq(ConflictTypes.startedKind(in: "Alpha Combine and Beta League have begun an Influence Conflict.", a: 1, b: 2, names: n),
       "Influence", "'an' before a vowel")
    eq(ConflictTypes.startedKind(in: "Alpha Combine and Gamma Union have begun a Spy War Conflict.", a: 1, b: 2, names: n),
       nil, "other factions don't match")

    // The log shortens some names: "Steel Song" for "Steel Song Clan".
    var game = Names()
    game.factions = [5: "Clan Javat", 6: "Steel Song Clan", 7: "Moklumnue Clan", 12: "Council of Factions"]
    eq(game.variants(6), ["Steel Song Clan", "Clan Steel Song", "Steel Song"], "title word moved, and the short name")
    eq(game.variants(5), ["Clan Javat", "Javat Clan", "Javat"], "leading title word moved or dropped")
    eq(game.variants(12), ["Council of Factions", "Coalition"], "the game's short name")
    check(game.isFaction("Clan Moklumnue", 7), "flipped title word matches (the log writes Clan Moklumnue)")
    eq(ConflictTypes.startedKind(in: "Clan Moklumnue and Clan Javat have begun a Trade Ban Conflict.", a: 7, b: 5, names: game),
       "Trade Ban", "a start line with a flipped name")
    eq(ConflictTypes.startedKind(in: "Clan Javat and Steel Song have begun a Trade War Conflict.", a: 5, b: 6, names: game),
       "Trade War", "short names match")
    let endLine = LogLine(table: "SystemLog", id: 9, turn: 494,
                          text: "The economic pressure exerted by Steel Song has defeated Clan Javat in a Trade War Conflict.")
    eq(ConflictTypes.gameLogLine(for: Conflict(id: 3, factionA: 5, factionB: 6, turnStarted: 39, turnEnding: 494, type: 2),
                                 in: [endLine], names: game), endLine.text, "an end line with a short name is found")

    eq(ConflictTypes.family(ofName: "Solar War"), .war, "Solar War is a war")
    eq(ConflictTypes.family(ofName: "Trade War"), .trade, "Trade War is trade")
    eq(ConflictTypes.family(ofName: "Duel of Assassins"), .covert, "duels are covert")
    eq(ConflictTypes.family(ofName: "Trade Alliance"), .alliance, "Trade Alliance is an alliance, not trade")
    eq(ConflictTypes().name(3), "Spy War", "3 is Spy War (confirmed in a save)")
    eq(ConflictTypes().name(4), "Solar War", "4 is Solar War (confirmed in a save)")
    eq(ConflictTypes().name(7), "Duel of Assassins", "7 is Duel of Assassins (confirmed in a save)")
    eq(ConflictTypes().name(99), "Conflict type 99", "unknown numbers are named plainly")

    var t = ConflictTypes()
    let c = Conflict(id: 1, factionA: 1, factionB: 2, turnStarted: 5, turnEnding: 50, type: 9)
    let line = LogLine(table: "SystemLog", id: 3, turn: 5, text: "Beta League and Alpha Combine have begun a Blood Feud Conflict.")
    check(t.learn(from: [line], conflicts: [c], names: n), "learns a new kind")
    eq(t.name(9), "Blood Feud", "learned name used")
    check(!t.learn(from: [line], conflicts: [c], names: n), "learning the same thing again changes nothing")
    let older = LogLine(table: "SystemLog", id: 1, turn: 2, text: "Alpha Combine and Beta League have begun a Trade Ban Conflict.")
    var v = ConflictTypes()
    check(!v.learn(from: [older], conflicts: [c], names: n), "a line from another day is about another conflict")
    let twin = Conflict(id: 2, factionA: 2, factionB: 1, turnStarted: 5, turnEnding: 50, type: 10)
    var u = ConflictTypes()
    check(!u.learn(from: [line], conflicts: [c, twin], names: n), "two conflicts between one pair on one day: ambiguous, skipped")
}

/// Conflicts already running when Conflict Watch first reads a campaign are named from the save's log history.
func testHistoryLearning() throws {
    let dir = tmpRoot + "/history"
    let f = try Fixture(dir: dir, turn: 300)
    try f.write("""
        INSERT INTO SystemLog (gameTurn, logEntry) VALUES (100, 'Alpha Combine and Beta League have begun a Trade Ban Conflict.');
        INSERT INTO SystemLog (gameTurn, logEntry) VALUES (250, 'Alpha Combine and Beta League have begun a Blood Feud Conflict.');
        INSERT INTO GameConflict (factionId, factionId2, turnStarted, turnEnding, conflictType) VALUES (1, 2, 250, 400, 9);
        """)
    let w = Watcher(saveDir: dir, types: ConflictTypes(), tempDir: tmpRoot + "/history-tmp")
    let u = w.check()
    eq(u?.baseline, .firstRead, "first read")
    eq(u?.events.count, 0, "no toasts for what was already running")
    check(u?.learnedTypes == true, "learned from the history")
    eq(u?.types.name(9), "Blood Feud", "named from the line on its start day, not the older one")
}

// MARK: - The watcher, end to end

func testWatcher() throws {
    let dir = tmpRoot + "/watch"
    let f = try Fixture(dir: dir)
    let w = Watcher(saveDir: dir, types: ConflictTypes(), tempDir: tmpRoot + "/watch-tmp")

    var u = w.check()
    eq(u?.status, .watching(path: f.path, turn: 100, conflicts: 0), "first read: watching")
    eq(u?.baseline, .firstRead, "first read is a baseline")
    eq(u?.events.count, 0, "no events on the first read")
    eq(u?.names.faction(2), "Beta League", "names from the save folder's map")
    check(w.check() == nil, "nothing new without a change")

    // A conflict starts, with the game's log line.
    try f.write("""
        INSERT INTO GameConflict (factionId, factionId2, turnStarted, turnEnding, conflictType, factionScore, factionScore2, regionId, gameContactId, factionScorePlayer, factionScore2Player, blockId)
        VALUES (1, 2, 101, 160, 3, 0, 0, 11, 55, 0, 0, 0);
        INSERT INTO SystemLog (gameTurn, logEntry) VALUES (101, 'Alpha Combine and Beta League have begun a Trade War Conflict.');
        UPDATE GameData SET turn = 101;
        """)
    u = w.check()
    eq(u?.events.map(\.kind), [.started], "a start")
    eq(u?.events.first?.gameLog, "Alpha Combine and Beta League have begun a Trade War Conflict.", "the game's line is attached")
    check(u?.learnedTypes == true, "the start line names the kind")
    eq(u?.types.name(3), "Trade War", "kind 3 named from the log")
    let started = u!.events[0].conflict
    eq(started.regionId, 11, "region read")
    eq(u?.snapshot?.contactNames[55], "Test Contact", "linked contact's name read")

    // Wording of that start.
    let fmt = EventFormatter(names: u!.names, types: u!.types, snapshot: u!.snapshot)
    let toast = fmt.content(for: u!.events[0], detail: .full, includeGameLog: true)
    eq(toast.title, "New conflict: Trade War", "start title")
    eq(toast.subtitle, "Alpha Combine vs Beta League", "start subtitle")
    eq(toast.accent, .trade, "trade colour")
    eq(toast.lines, [
        "Ends in about 59 days",
        "Quadrant: Test Reach (you are here)",
        "Contact: Test Contact",
        "You: Rank 3, Rep 120 with Alpha Combine \u{00B7} Wanted by Beta League (Rep -40)",
        "Log: \u{201C}Alpha Combine and Beta League have begun a Trade War Conflict.\u{201D}",
    ], "start details")
    let compact = fmt.content(for: u!.events[0], detail: .compact, includeGameLog: true)
    eq(compact.lines, ["Ends in about 59 days"], "compact keeps one line")
    eq(fmt.menuLine(for: started), "Trade War: Alpha Combine vs Beta League \u{2014} 59 days left", "menu line")

    // Scores move; nothing to report. Then the end is pushed back.
    try f.write("UPDATE GameConflict SET factionScore = 50, factionScore2 = 80, factionScore2Player = 9; UPDATE GameData SET turn = 110;")
    eq(w.check()?.events.count, 0, "score changes alone aren't events")
    try f.write("UPDATE GameConflict SET turnEnding = 200; UPDATE GameData SET turn = 111;")
    u = w.check()
    eq(u?.events.map(\.kind), [.extended], "an extension")
    eq(u?.events.first?.previousEnding, 160, "old end kept")
    let ext = EventFormatter(names: u!.names, types: u!.types, snapshot: u!.snapshot)
        .content(for: u!.events[0], detail: .full, includeGameLog: true)
    eq(ext.lines.first, "Ends in about 89 days (pushed back 40 days)", "extension wording")

    // It ends: the last scores seen decide the winner.
    try f.write("""
        DELETE FROM GameConflict;
        INSERT INTO SystemLog (gameTurn, logEntry) VALUES (130, 'The economic pressure exerted by Beta League has defeated Alpha Combine in a Trade War Conflict.');
        UPDATE GameData SET turn = 130;
        """)
    u = w.check()
    eq(u?.events.map(\.kind), [.ended], "an end")
    eq(ConflictDiff.outcome(u!.events[0].conflict), .won(winner: 2, loser: 1, winnerScore: 80, loserScore: 50), "winner by last scores")
    let end = EventFormatter(names: u!.names, types: u!.types, snapshot: u!.snapshot)
        .content(for: u!.events[0], detail: .full, includeGameLog: true)
    eq(end.title, "Conflict over: Trade War", "end title")
    eq(end.subtitle, "Beta League won over Alpha Combine (80 to 50)", "end subtitle")
    check(end.lines.contains("Lasted 29 days"), "how long it lasted")
    check(end.lines.contains("Your part: +9 for Beta League"), "the player's part")
    check(end.lines.last?.contains("economic pressure") == true, "the game's end line")

    // An alliance with no end, and a kind learned from the log.
    try f.write("""
        INSERT INTO GameConflict (factionId, factionId2, turnStarted, turnEnding, conflictType) VALUES (3, 4, 131, -1, 6);
        INSERT INTO GameConflict (factionId, factionId2, turnStarted, turnEnding, conflictType) VALUES (2, 3, 131, 190, 12);
        INSERT INTO SystemLog (gameTurn, logEntry) VALUES (131, 'Beta League and Gamma Union have begun a Blood Feud Conflict.');
        UPDATE GameData SET turn = 131;
        """)
    u = w.check()
    eq(u?.events.map(\.kind), [.started, .started], "two starts")
    eq(u?.types.name(12), "Blood Feud", "kind 12 learned")
    let f2 = EventFormatter(names: u!.names, types: u!.types, snapshot: u!.snapshot)
    let ally = f2.content(for: u!.events[0], detail: .full, includeGameLog: true)
    eq(ally.title, "New alliance: Trade Alliance", "alliance title")
    eq(ally.subtitle, "Gamma Union with Delta Reach", "alliance subtitle")
    eq(ally.lines.first, "No set end", "no end date")
    eq(ally.accent, .alliance, "alliance colour")
    eq(f2.content(for: u!.events[1], detail: .full, includeGameLog: true).accent, .covert, "learned kind picks its colour")

    // A row id reused for a different pair is an end plus a start.
    let reusedId = u!.snapshot!.conflicts.values.first { $0.type == 6 }!.id
    try f.write("""
        DELETE FROM GameConflict WHERE _id = \(reusedId);
        INSERT INTO GameConflict (_id, factionId, factionId2, turnStarted, turnEnding, conflictType) VALUES (\(reusedId), 1, 4, 132, 170, 4);
        UPDATE GameData SET turn = 132;
        """)
    eq(w.check()?.events.map(\.kind), [.ended, .started], "reused id: end, then start")

    // Day goes back (an older save restored, or a new game): a fresh start, no events.
    try f.write("DELETE FROM GameConflict; UPDATE GameData SET turn = 40;")
    u = w.check()
    eq(u?.baseline, .turnWentBack, "earlier day is a baseline")
    eq(u?.events.count, 0, "no events across a reset")

    // Another campaign in the same slot.
    try f.write("INSERT INTO GameConflict (factionId, factionId2, turnStarted, turnEnding, conflictType) VALUES (1, 2, 41, 90, 4); UPDATE GameData SET characterId = 8, turn = 41;")
    u = w.check()
    eq(u?.baseline, .otherCampaign, "new captain is another campaign")
    eq(u?.events.count, 0, "no events for another campaign")

    // The newest save wins when the player switches slots.
    let f3 = try Fixture(dir: dir, slot: 3, turn: 5)
    u = w.check()
    eq(u?.status, .watching(path: f3.path, turn: 5, conflicts: 0), "switched to the newer slot")
    eq(u?.baseline, .otherCampaign, "another slot is another campaign")
}

func testStatuses() throws {
    let empty = tmpRoot + "/empty"
    try FileManager.default.createDirectory(atPath: empty, withIntermediateDirectories: true)
    let w = Watcher(saveDir: empty, types: ConflictTypes(), tempDir: tmpRoot + "/status-tmp")
    if case .waiting(let d, _) = w.check()?.status {
        eq(d, empty, "waiting on the folder")
    } else {
        check(false, "empty folder: waiting")
    }
    check(w.check() == nil, "the same status isn't reported twice")

    var bytes = Data(count: 4096)
    for i in 0..<bytes.count { bytes[i] = UInt8((i * 73 + 41) % 251) }
    let encrypted = tmpRoot + "/encrypted"
    try FileManager.default.createDirectory(atPath: encrypted, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: encrypted + "/game_1.db", contents: bytes)
    let w2 = Watcher(saveDir: encrypted, types: ConflictTypes(), tempDir: tmpRoot + "/status-tmp")
    eq(w2.check()?.status, .encrypted(path: encrypted + "/game_1.db"), "an encrypted save is reported, not read")
}

// MARK: - Filters, batching, settings

func testFiltersAndSettings() throws {
    let types = ConflictTypes()
    let standings = [1: Standing(factionId: 1, rep: 300), 2: Standing(factionId: 2, rank: 2)]
    let noTies = ConflictEvent(kind: .started, conflict: Conflict(id: 1, factionA: 1, factionB: 3, turnStarted: 1, turnEnding: 9, type: 4), turn: 1)
    let tied = ConflictEvent(kind: .started, conflict: Conflict(id: 2, factionA: 2, factionB: 3, turnStarted: 1, turnEnding: 9, type: 4), turn: 1)
    var s = Settings()
    check(EventFilter.shouldShow(noTies, types: types, standings: standings, settings: s), "all factions by default")
    s.filter = .withStanding
    check(!EventFilter.shouldShow(noTies, types: types, standings: standings, settings: s), "rep alone isn't a tie")
    check(EventFilter.shouldShow(tied, types: types, standings: standings, settings: s), "rank is a tie")

    s = Settings()
    let alliance = ConflictEvent(kind: .started, conflict: Conflict(id: 3, factionA: 1, factionB: 2, turnStarted: 1, turnEnding: -1, type: 6), turn: 1)
    check(EventFilter.shouldShow(alliance, types: types, standings: [:], settings: s), "alliances shown by default")
    s.showAlliances = false
    check(!EventFilter.shouldShow(alliance, types: types, standings: [:], settings: s), "alliances can be hidden")
    let ended = ConflictEvent(kind: .ended, conflict: noTies.conflict, turn: 5)
    let extended = ConflictEvent(kind: .extended, conflict: noTies.conflict, previousEnding: 5, turn: 5)
    check(!EventFilter.shouldShow(extended, types: types, standings: [:], settings: Settings()), "extensions off by default")
    s = Settings()
    s.showEnds = false
    check(!EventFilter.shouldShow(ended, types: types, standings: [:], settings: s), "ends can be hidden")

    let many = (1...7).map { ToastContent(title: "T\($0)", subtitle: "S\($0)", accent: .war) }
    let folded = ToastBatcher.collapse(many, limit: 4)
    eq(folded.count, 4, "folded to the limit")
    eq(folded.last?.title, "4 more conflict changes", "summary counts the rest")
    eq(folded.last?.lines.first, "T4: S4", "summary lists what it folded")
    eq(ToastBatcher.collapse(Array(many.prefix(3)), limit: 4).count, 3, "few toasts aren't folded")

    var settings = Settings()
    settings.position = .bottomLeft
    settings.learnedTypeMap = [3: "Trade War"]
    let data = try JSONEncoder().encode(settings)
    eq(try JSONDecoder().decode(Settings.self, from: data), settings, "settings round-trip")
    let partial = try JSONDecoder().decode(Settings.self, from: Data(#"{"muted":true,"position":"nowhere"}"#.utf8))
    check(partial.muted, "known keys kept")
    eq(partial.position, .topCenter, "a bad value falls back to the default")
    eq(partial.durationSeconds, 12, "missing keys default")
    eq(settings.learnedTypeMap, [3: "Trade War"], "learned names map")

    let level = EventFormatter(names: fixtureNames(), types: types)
        .content(for: ConflictEvent(kind: .ended, conflict: Conflict(id: 9, factionA: 1, factionB: 2, turnStarted: 1, turnEnding: 9, type: 4, scoreA: 30, scoreB: 30), turn: 9),
                 detail: .compact, includeGameLog: false)
    eq(level.subtitle, "Alpha Combine and Beta League ended level (30 each)", "a draw")

    let samples = SampleToasts.make(names: Names(), settings: Settings())
    eq(samples.count, 3, "three sample toasts")
    eq(samples.first?.title, "New conflict: Solar War", "sample start")
}

// MARK: - Against the installed game, when there is one

func testAgainstInstalledGame() throws {
    guard let schema else {
        print("skip: Star Traders: Frontiers (Mods) not found, so the game's save schema wasn't checked")
        return
    }
    let path = tmpRoot + "/schema.db"
    let db = try SQLiteDB(creating: path)
    try db.exec(schema)
    func columns(_ table: String) throws -> Set<String> {
        Set(try db.query("PRAGMA table_info(\(table))").compactMap { $0["name"]?.string })
    }
    let needed: [String: [String]] = [
        "GameData": ["turn", "characterId", "gameTitle", "regionId"],
        "GameConflict": ["_id", "factionId", "factionId2", "turnStarted", "turnEnding", "conflictType", "factionScore",
                         "factionScore2", "regionId", "gameContactId", "factionScorePlayer", "factionScore2Player"],
        "CharacterRank": ["factionId", "rep", "rank", "permit", "edict", "wanted"],
        "SystemLog": ["_id", "gameTurn", "logEntry"],
        "CaptainsLog": ["_id", "gameTurn", "logEntry"],
        "ShipsLog": ["_id", "gameTurn", "logEntry"],
        "GameContact": ["_id", "displayName"],
    ]
    for (table, cols) in needed {
        let have = try columns(table)
        for c in cols {
            check(have.contains(c), "the game's save schema has \(table).\(c)")
        }
    }
    let map = modsResources + "/map_1.mp3"
    if SaveFiles.isPlainSQLite(map), case .copied(let copy) = SaveFiles.stableCopy(of: map, into: tmpRoot + "/map", settle: 0) {
        let names = try SnapshotReader.readNames(try SQLiteDB(readOnly: copy))
        check(names.factions.count >= 10, "the game's map has its factions (\(names.factions.count))")
        check(names.quadrants.count >= 20, "the game's map has its active quadrants (\(names.quadrants.count))")
    }
}


// MARK: - Event log

func logNames() -> Names {
    var n = Names()
    n.factions = [0: "Independents", 1: "Alpha Combine", 2: "Beta League", 5: "Clan Javat", 6: "Steel Song Clan", 7: "Moklumnue Clan"]
    return n
}

func testLogModel() throws {
    let n = logNames()
    // Styles
    eq(LogClassifier.style(table: "SystemLog", category: 5, text: "x").kind, .influence, "category 5 is influence")
    eq(LogClassifier.style(table: "SystemLog", category: 5, text: "x").tier, .quiet, "influence is quiet")
    eq(LogClassifier.style(table: "CaptainsLog", category: 4, text: "x").kind, .travels, "captain's 4 is travels, not a conflict end")
    eq(LogClassifier.style(table: "SystemLog", category: 7, text: "bankrolls an extended spice festival").symbol, "party.popper", "festival icon")
    eq(LogClassifier.style(table: "ShipsLog", category: 2, text: "x").kind, .other, "unknown table/category")
    eq(LogClassifier.unknownLabel(table: "SystemLog", category: 11), "Galaxy news \u{00B7} type 11", "unknown label")

    // Parsing the game's sentences
    eq(LogClassifier.parseConflict("Clan Javat and Steel Song have begun a Trade War Conflict.", names: n),
       LogClassifier.ConflictLine(kind: .began, typeName: "Trade War", factionA: 5, factionB: 6), "a start, short name")
    eq(LogClassifier.parseConflict("The economic pressure exerted by Steel Song has defeated Clan Javat in a Trade War Conflict.", names: n),
       LogClassifier.ConflictLine(kind: .ended, typeName: "Trade War", factionA: 6, factionB: 5, winner: 6), "economic end")
    eq(LogClassifier.parseConflict("Many died on both sides of the Solar War Conflict, but in the end Alpha Combine emerged the victor over Clan Moklumnue.", names: n)?.winner,
       1, "solar war end, flipped loser name")
    eq(LogClassifier.parseConflict("Secrets were stolen by both sides of the Spy War Conflict, but Beta League emerged with the strong upper hand over Alpha Combine.", names: n)?.typeName,
       "Spy War", "spy war end")
    eq(LogClassifier.parseConflict("Many death warrants were served by both sides of the Duel of Assassins Conflict, but in the end Alpha Combine spilt more blood than Beta League.", names: n)?.factionB,
       2, "duel end")
    eq(LogClassifier.parseConflict("Something else entirely.", names: n), nil, "not a conflict line")

    // Building the book
    let lines = [
        LogLine(table: "SystemLog", id: 1, turn: 39, text: "Clan Javat and Steel Song have begun a Trade War Conflict.", category: 3),
        LogLine(table: "CaptainsLog", id: 1, turn: 42, text: "Made world-fall at Test Prime for the first time.", category: 4, regionId: 11),
        LogLine(table: "SystemLog", id: 2, turn: 55, text: "Some Contact's influence among the Clan Moklumnue continues to grow.", category: 5, contactId: 77),
        LogLine(table: "SystemLog", id: 3, turn: 494, text: "The economic pressure exerted by Steel Song has defeated Clan Javat in a Trade War Conflict.", category: 4),
        LogLine(table: "SystemLog", id: 4, turn: 494, text: "Alpha Combine and Beta League have begun a Spy War Conflict.", category: 3),
        LogLine(table: "SystemLog", id: 5, turn: 600, text: "A mystery line.", category: 11),
    ]
    let live = Conflict(id: 6, factionA: 1, factionB: 2, turnStarted: 494, turnEnding: 900, type: 3, scoreA: 41, scoreB: 37, playerScoreA: 6)
    let silent = Conflict(id: 1, factionA: 1, factionB: 7, turnStarted: 35, turnEnding: 750, type: 1)
    let snap = Snapshot(saveKey: "k", turn: 650, playerRegion: 11, conflicts: [6: live, 1: silent],
                        standings: [1: Standing(factionId: 1, rank: 2)], contactNames: [:], logCursor: [:],
                        logContacts: [77: LogContact(name: "Some Contact", factionId: 7, known: true)])
    let seen = [SeenEnd(day: 640, factionA: 5, factionB: 7, type: 7, turnStarted: 100, scoreA: 10, scoreB: 20)]
    let book = LogBook.build(lines: lines, snapshot: snap, names: n, types: ConflictTypes(), seen: seen)
    eq(book.count, 8, "6 game lines, 1 from the save, 1 seen")
    eq(book.first?.source, .fromSave, "the silent day-35 conflict comes first")
    eq(book.first?.title, "New conflict: Trade Ban", "named by its number")
    let ended = book.first { $0.key == "SystemLog#3" }
    eq(ended?.title, "Conflict over: Trade War", "end title")
    eq(ended?.subtitle, "Steel Song Clan won over Clan Javat", "winner from the game's own words")
    eq(ended?.detail, "Began day 39 \u{00B7} lasted 455 days", "linked to its start")
    eq(ended?.accent, .conflict(.trade), "trade colour")
    eq(book.first { $0.key == "SystemLog#1" }?.detail, "Ended day 494 \u{00B7} Steel Song Clan won over Clan Javat", "a start links to its end")
    let began = book.first { $0.key == "SystemLog#4" }
    eq(began?.conflictId, 6, "linked to the live conflict")
    eq(began?.detail, "250 days left \u{00B7} Alpha Combine 41 \u{2013} 37 Beta League \u{00B7} your part +6", "live details")
    eq(book.first { $0.key == "SystemLog#2" }?.factions, [7], "a contact's line is about its faction")
    eq(book.first { $0.key == "SystemLog#5" }?.unknownLabel, "Galaxy news \u{00B7} type 11", "unknown category kept, labelled")
    let seenRow = book.first { $0.source == .seen }
    eq(seenRow?.subtitle, "Moklumnue Clan won over Clan Javat (20 to 10)", "seen end by score")
    check(zip(book, book.dropFirst()).allSatisfy { $0.day <= $1.day }, "sorted by day")

    // Filters
    let standings = snap.standings
    func count(_ f: LogFilter, marker: ReadMarker = ReadMarker(ids: ["SystemLog": 0, "CaptainsLog": 0])) -> Int {
        book.filter { f.matches($0, currentDay: 650, standings: standings, isNew: marker.isNew($0), names: n) }.count
    }
    eq(count(LogFilter()), 7, "headlines hide influence")
    eq(count(LogFilter.presets.first { $0.name == "Everything" }!.filter), 8, "everything")
    eq(count(LogFilter.presets.first { $0.name == "Wars & alliances" }!.filter), 5, "conflicts only")
    eq(count(LogFilter.presets.first { $0.name == "My captain" }!.filter), 1, "captain only")
    var ties = LogFilter(); ties.faction = .ties
    eq(count(ties), 3, "ties: lines about Alpha Combine, plus the captain's own")
    var one = LogFilter(); one.faction = .one(5)
    eq(count(one), 3, "one faction")
    var recent = LogFilter(); recent.lastDays = 30
    eq(count(recent), 1, "last 30 days")
    var search = LogFilter(); search.text = "javat trade"
    eq(count(search), 2, "every word must match")
    var accents = LogFilter(); accents.text = "STEEL song"
    eq(count(accents), 2, "case-insensitive")
    eq(LogFilter().presetName, "Headlines", "default is Headlines")
    eq(ties.presetName, "My factions", "the ties filter is the My factions view")
    eq(one.presetName, nil, "edited filters have no preset")
    eq(ties.summary(names: n), "Influence hidden \u{00B7} factions I have ties to", "footer summary")

    // Read markers
    let marker = ReadMarker.upTo(Array(book.prefix(4)), seenCount: 0)
    eq(marker.ids["SystemLog"], 2, "read up to the newest game line seen")
    check(marker.isNew(book.first { $0.key == "SystemLog#4" }!), "a later line is new")
    check(!marker.isNew(book.first { $0.source == .fromSave }!), "lines from the save are never new")
    check(marker.isNew(book.first { $0.source == .seen }!), "a seen end not yet read is new")
    var newOnly = LogFilter(); newOnly.newOnly = true; newOnly.hiddenKinds = []
    eq(count(newOnly, marker: marker), 4, "new only: 3 game lines and the seen end")
    let restored = ReadMarker(ids: ["SystemLog": 99]).clamped(to: book)
    eq(restored.ids["SystemLog"], 5, "a restored save pulls the marker back")

    // Campaign state
    let folder = tmpRoot + "/campaigns"
    var state = CampaignState()
    state.marker = marker
    state.seen = seen
    state.save(key: "abc", folder: folder)
    eq(CampaignState.load(key: "abc", folder: folder), state, "campaign state round-trip")
    try "not json".write(toFile: CampaignState.path(for: "bad", in: folder), atomically: true, encoding: .utf8)
    eq(CampaignState.load(key: "bad", folder: folder), CampaignState(), "a corrupt file starts over")
    check(FileManager.default.fileExists(atPath: CampaignState.path(for: "bad", in: folder) + ".corrupt"), "and is kept aside")
    eq(stableHash("same"), stableHash("same"), "stable key")
    check(stableHash("a") != stableHash("b"), "different keys")

    // Filter persistence keeps unknown kinds visible
    let decoded = try JSONDecoder().decode(LogFilter.self, from: Data(#"{"hiddenKinds":["influence","someday"],"faction":{"ties":{}}}"#.utf8))
    eq(decoded.hiddenKinds, [.influence], "unknown kind names ignored")
    eq(decoded.faction, .ties, "faction scope decoded")
}

// MARK: - Zone details

func testPlaces() throws {
    let path = tmpRoot + "/galaxy.db"
    let db = try SQLiteDB(creating: path)
    try db.exec("""
        CREATE TABLE MapPlanet (_id INTEGER PRIMARY KEY AUTOINCREMENT, regionId INTEGER, worldId INTEGER, name TEXT, type INTEGER, size INTEGER, atmosphere INTEGER, danger INTEGER, factionId INTEGER, planetStoryId INTEGER);
        CREATE TABLE MapZone (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, planetId INTEGER, zoneType INTEGER, econRating INTEGER, starportRating INTEGER, militaryRating INTEGER, govRating INTEGER, spiceRating INTEGER, lawType INTEGER, techType INTEGER, populationRating INTEGER, explorerRating INTEGER, gatherRating INTEGER, cacheRating INTEGER, richnessRating INTEGER, dangerRating INTEGER, factionId INTEGER, zoneStoryId INTEGER);
        INSERT INTO MapPlanet VALUES (59, 45, 1, 'Test Reach', 8, 1, 5, 8, 0, 0);
        INSERT INTO MapPlanet VALUES (60, 45, 2, 'Other Rock', 1, 3, 2, 1, 1, 0);
        INSERT INTO MapZone VALUES (84, 'Market Town', 59, 1, 3, 5, 2, 2, 4, 5, 0, 4, 0, 0, 0, 0, 0, 0, 0);
        INSERT INTO MapZone VALUES (85, 'Rot Swamps', 59, 9, 0, 0, 0, 0, 0, 0, 0, 0, 4, 8, 8, 5, 9, 0, 0);
        INSERT INTO MapZone VALUES (86, 'Big City', 60, 1, 14, 9, 8, 7, 9, 2, 0, 9, 0, 0, 0, 0, 0, 1, 0);
        INSERT INTO MapZone VALUES (87, 'Calm Fields', 60, 9, 0, 0, 0, 0, 0, 0, 0, 0, 9, 2, 3, 9, 1, 0, 0);
        INSERT INTO MapZone VALUES (88, 'Mid Town', 60, 1, 8, 7, 5, 5, 6, 8, 0, 6, 0, 0, 0, 0, 0, 1, 0);
        """)
    let g = try Galaxy.read(db)
    eq(g.planets(inRegion: 45).map(\.name), ["Other Rock", "Test Reach"], "planets by quadrant, by name")
    let reach = g.planets[59]!
    eq(reach.description, "Jungle World \u{00B7} Tiny \u{00B7} Standard atmosphere \u{00B7} Corrosive", "planet description in the game's words")
    let town = reach.zones[0]
    eq(town.typeName, "Population", "zone type 1")
    eq(town.ratings.map(\.0), [.economy, .starport, .population, .spice, .law, .military, .government], "every nonzero rating, settled order")
    eq(reach.zones[1].ratings.map(\.0), [.explore, .richness, .gather, .cache, .danger], "wild order")
    eq(Rating.starport.word(5), "Good", "starport 5 is Good")
    eq(Rating.population.word(4), "Settlement", "population 4 is Settlement")
    eq(Rating.danger.word(9), "Dangerous", "danger 9 is Dangerous")
    eq(Rating.economy.word(30), "Legendary", "past the end: the last word")
    eq(g.quality(.economy, 3), .poor, "economy 3 is poor next to the others")
    eq(g.quality(.economy, 14), .good, "economy 14 is good")
    eq(g.quality(.danger, 9), .bad, "danger 9 is bad")
    eq(g.quality(.danger, 1), .good, "danger 1 is good")
    eq(g.quality(.law, 8), .high, "law is neither good nor bad")
    eq(g.search("swamp").map(\.name), ["Test Reach"], "search finds a planet by a zone's name")
    eq(g.search("other").map(\.name), ["Other Rock"], "search by planet name")

    var intel = PlaceIntel()
    intel.rumors = [PlaceIntel.Rumor(scope: .zone, placeId: 84, type: 18, turnEnding: 670),
                    PlaceIntel.Rumor(scope: .quadrant, placeId: 45, type: 2, turnEnding: 700)]
    intel.contacts = [PlaceIntel.Contact(id: 3, name: "Test Merchant", kind: 12, zoneId: 84, factionId: 0, rep: 20, influence: 55)]
    intel.landedPlanets = [59]
    var names = Names()
    names.factions = [0: "Independents", 1: "De Valtos Syndicate", 2: "Cadar Syndicate"]
    let f = PlaceFormatter(galaxy: g, names: names, intel: intel,
                           standings: [0: Standing(factionId: 0, rep: 15), 1: Standing(factionId: 1, rank: 4, wanted: 1)],
                           conflicts: [Conflict(id: 1, factionA: 1, factionB: 2, turnStarted: 10, turnEnding: 700, type: 3)],
                           contactKinds: [12: "Merchant"], turn: 650)
    let card = f.card(for: reach)
    check(card.landed, "landed on it")
    eq(card.zones[0].subtitle, "Indie Population", "labelled like the game")
    eq(card.zones[0].stats.first, StatChip(label: "Economy", value: 3, word: "Below Average", quality: .poor), "economy chip")
    eq(card.zones[0].notes.map(\.text), ["You: Rep 15", "Rumor: Spice Festival (20 days left)", "Test Merchant: Merchant, Rep 20, Influence 55"],
       "standing, rumor, contact")
    let rock = f.card(for: g.planets[60]!)
    eq(rock.zones[0].notes.map(\.kind), [.wanted, .conflict], "wanted, and the owner's conflict")
    eq(rock.zones[0].notes.last?.text, "Spy War against Cadar (50 days left)", "conflict note")
    eq(f.quadrantNotes(45).map(\.text), ["Rumor: Heavy Patrols (50 days left)"], "quadrant rumors")
}

// MARK: - Run

do {
    try testSaveFiles()
    testConflictTypes()
    try testHistoryLearning()
    try testWatcher()
    try testStatuses()
    try testFiltersAndSettings()
    try testLogModel()
    try testPlaces()
    try testAgainstInstalledGame()
} catch {
    failures += 1
    print("FAIL: \(error)")
}
try? FileManager.default.removeItem(atPath: tmpRoot)
print("\(checks - failures)/\(checks) checks passed (fixtures from \(schemaSource))")
exit(failures == 0 ? 0 : 1)
