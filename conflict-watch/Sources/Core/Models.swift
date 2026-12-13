import Foundation

/// One row of the save's GameConflict table: two factions locked in a conflict (or an alliance, which the game
/// stores the same way).
struct Conflict: Equatable {
    var id: Int
    var factionA: Int
    var factionB: Int
    var turnStarted: Int
    /// The day it's due to end; -1 when it has no set end.
    var turnEnding: Int
    var type: Int
    var scoreA: Int
    var scoreB: Int
    /// The quadrant it centres on (MapQuadrant.regionId); 0 or less when none.
    var regionId: Int
    /// A contact tied to it (GameContact._id); 0 or less when none.
    var contactId: Int
    /// What the player's own actions added to each side's score.
    var playerScoreA: Int
    var playerScoreB: Int

    var hasEnd: Bool { turnEnding >= 0 }

    /// The same conflict, as opposed to a new row that happens to reuse an id.
    func sameMatchup(as other: Conflict) -> Bool {
        factionA == other.factionA && factionB == other.factionB && type == other.type && turnStarted == other.turnStarted
    }

    init(id: Int, factionA: Int, factionB: Int, turnStarted: Int, turnEnding: Int, type: Int,
         scoreA: Int = 0, scoreB: Int = 0, regionId: Int = 0, contactId: Int = 0,
         playerScoreA: Int = 0, playerScoreB: Int = 0) {
        self.id = id
        self.factionA = factionA
        self.factionB = factionB
        self.turnStarted = turnStarted
        self.turnEnding = turnEnding
        self.type = type
        self.scoreA = scoreA
        self.scoreB = scoreB
        self.regionId = regionId
        self.contactId = contactId
        self.playerScoreA = playerScoreA
        self.playerScoreB = playerScoreB
    }

    /// Reads a row by column name, so saves made before the game added a column still load.
    init?(row: [String: SQLValue]) {
        guard let id = row["_id"]?.int else { return nil }
        self.init(
            id: id,
            factionA: row["factionId"]?.int ?? 0,
            factionB: row["factionId2"]?.int ?? 0,
            turnStarted: row["turnStarted"]?.int ?? 0,
            turnEnding: row["turnEnding"]?.int ?? -1,
            type: row["conflictType"]?.int ?? 0,
            scoreA: row["factionScore"]?.int ?? 0,
            scoreB: row["factionScore2"]?.int ?? 0,
            regionId: row["regionId"]?.int ?? 0,
            contactId: row["gameContactId"]?.int ?? 0,
            playerScoreA: row["factionScorePlayer"]?.int ?? 0,
            playerScoreB: row["factionScore2Player"]?.int ?? 0
        )
    }
}

/// The player's standing with one faction (CharacterRank).
struct Standing: Equatable {
    var factionId: Int
    var rep: Int = 0
    var rank: Int = 0
    var permit: Int = 0
    var edict: Int = 0
    var wanted: Int = 0

    /// Rank, a permit, an edict or a warrant: ties a player would care about when this faction goes to war.
    var isNotable: Bool { rank > 0 || permit > 0 || edict > 0 || wanted > 0 }

    init(factionId: Int, rep: Int = 0, rank: Int = 0, permit: Int = 0, edict: Int = 0, wanted: Int = 0) {
        self.factionId = factionId
        self.rep = rep
        self.rank = rank
        self.permit = permit
        self.edict = edict
        self.wanted = wanted
    }

    init?(row: [String: SQLValue]) {
        guard let f = row["factionId"]?.int else { return nil }
        self.init(factionId: f, rep: row["rep"]?.int ?? 0, rank: row["rank"]?.int ?? 0,
                  permit: row["permit"]?.int ?? 0, edict: row["edict"]?.int ?? 0, wanted: row["wanted"]?.int ?? 0)
    }
}

/// A line the game wrote to one of its logs.
struct LogLine: Equatable {
    var table: String
    var id: Int
    var turn: Int
    var text: String
    /// The game's entryTypeId. Its meaning depends on the table.
    var category: Int = 0
    /// The quadrant (-1 for galaxy-wide news).
    var regionId: Int = -1
    /// A contact the line is about (GameContact._id), or 0.
    var contactId: Int = 0
}

/// A contact named by a log line.
struct LogContact: Equatable {
    var name: String
    var factionId: Int
    var known: Bool
}

/// What one read of the save found.
struct Snapshot {
    /// Identifies the campaign: the save file plus the captain, so a new game in the same slot isn't diffed
    /// against the old one.
    var saveKey: String
    var turn: Int
    /// The quadrant the player's ship is in.
    var playerRegion: Int
    var conflicts: [Int: Conflict]
    var standings: [Int: Standing]
    var contactNames: [Int: String]
    /// The highest row id seen in each log table, so the next read only fetches new lines.
    var logCursor: [String: Int]
    /// The same campaign gets the same key in every run of the app (unlike `saveKey`, which is per run).
    var campaignKey: String = ""
    /// What the player knows about places: rumors, contacts, worlds landed on.
    var intel = PlaceIntel()
    /// Contacts the log lines name.
    var logContacts: [Int: LogContact] = [:]
}

/// FNV-1a, for keys that must stay the same from one run of the app to the next.
func stableHash(_ s: String) -> String {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    for b in s.utf8 {
        h ^= UInt64(b)
        h = h &* 0x0000_0100_0000_01b3
    }
    return String(h, radix: 16)
}

/// Names from the galaxy map that goes with the save.
struct Names {
    var factions: [Int: String] = [:]
    /// Quadrant names by regionId.
    var quadrants: [Int: String] = [:]

    func faction(_ id: Int) -> String {
        factions[id] ?? "Faction \(id)"
    }

    func quadrant(_ regionId: Int) -> String? {
        regionId > 0 ? quadrants[regionId] : nil
    }
}
