import Foundation

enum ConflictEventKind: String {
    case started, ended, extended
}

struct ConflictEvent: Equatable {
    var kind: ConflictEventKind
    /// The row as it is now; for an ended conflict, the last state Conflict Watch saw.
    var conflict: Conflict
    /// For `.extended`: the end day before the change.
    var previousEnding: Int?
    /// The game day when the change was seen.
    var turn: Int
    /// The game's own log line about it, when one was found.
    var gameLog: String?
}

enum Outcome: Equatable {
    case won(winner: Int, loser: Int, winnerScore: Int, loserScore: Int)
    case even(score: Int)
}

enum ConflictDiff {
    /// Why a read was taken as a fresh starting point rather than compared with the last one.
    enum Baseline: Equatable {
        case firstRead
        case otherCampaign
        case turnWentBack
    }

    static func baseline(old: Snapshot?, new: Snapshot) -> Baseline? {
        guard let old else { return .firstRead }
        if old.saveKey != new.saveKey { return .otherCampaign }
        if new.turn < old.turn { return .turnWentBack }
        return nil
    }

    /// The changes between two reads of the same campaign: conflicts that ended, started, or had their end pushed
    /// back. Nothing is reported for a first read, another campaign, or a day earlier than the last read (a new game
    /// in the same slot, or an older save restored).
    static func events(old: Snapshot?, new: Snapshot) -> [ConflictEvent] {
        guard baseline(old: old, new: new) == nil, let old else { return [] }
        var ended: [ConflictEvent] = []
        var started: [ConflictEvent] = []
        var extended: [ConflictEvent] = []
        for id in old.conflicts.keys.sorted() {
            let before = old.conflicts[id]!
            if let now = new.conflicts[id], now.sameMatchup(as: before) { continue }
            ended.append(ConflictEvent(kind: .ended, conflict: before, turn: new.turn))
        }
        for id in new.conflicts.keys.sorted() {
            let now = new.conflicts[id]!
            guard let before = old.conflicts[id], before.sameMatchup(as: now) else {
                started.append(ConflictEvent(kind: .started, conflict: now, turn: new.turn))
                continue
            }
            if now.hasEnd && before.hasEnd && now.turnEnding > before.turnEnding {
                extended.append(ConflictEvent(kind: .extended, conflict: now, previousEnding: before.turnEnding, turn: new.turn))
            }
        }
        return ended + started + extended
    }

    /// Who came out ahead, by the last scores seen.
    static func outcome(_ c: Conflict) -> Outcome {
        if c.scoreA == c.scoreB { return .even(score: c.scoreA) }
        return c.scoreA > c.scoreB
            ? .won(winner: c.factionA, loser: c.factionB, winnerScore: c.scoreA, loserScore: c.scoreB)
            : .won(winner: c.factionB, loser: c.factionA, winnerScore: c.scoreB, loserScore: c.scoreA)
    }
}
