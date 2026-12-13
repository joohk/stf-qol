import Foundation

/// Made-up events for the "Show a test toast" menu item and the screenshots in the wiki. They use the player's
/// own faction and quadrant names when a map could be read, and "Faction 1" and so on otherwise.
enum SampleToasts {
    static func events(names: Names) -> (Snapshot, [ConflictEvent]) {
        let ids = names.factions.keys.filter { $0 > 0 }.sorted()
        let f1 = ids.first ?? 1
        let f2 = ids.dropFirst().first ?? 2
        let f3 = ids.dropFirst(4).first ?? 3
        let quadrant = names.quadrants.keys.sorted().first ?? 0
        let day = 1200

        let war = Conflict(id: 900_001, factionA: f1, factionB: f2, turnStarted: day, turnEnding: day + 60, type: 4,
                           regionId: quadrant)
        let trade = Conflict(id: 900_002, factionA: f3, factionB: f1, turnStarted: day - 75, turnEnding: day, type: 2,
                             scoreA: 210, scoreB: 145, playerScoreA: 18)
        let alliance = Conflict(id: 900_003, factionA: f2, factionB: f3, turnStarted: day, turnEnding: -1, type: 6)

        let snapshot = Snapshot(
            saveKey: "sample", turn: day, playerRegion: quadrant,
            conflicts: [war.id: war, alliance.id: alliance],
            standings: [f1: Standing(factionId: f1, rep: 140, rank: 4), f2: Standing(factionId: f2, rep: -30)],
            contactNames: [:], logCursor: [:])
        let events = [
            ConflictEvent(kind: .started, conflict: war, turn: day,
                          gameLog: "\(names.faction(f1)) and \(names.faction(f2)) have begun a Solar War Conflict."),
            ConflictEvent(kind: .ended, conflict: trade, turn: day),
            ConflictEvent(kind: .started, conflict: alliance, turn: day),
        ]
        return (snapshot, events)
    }

    static func make(names: Names, settings: Settings) -> [ToastContent] {
        let (snapshot, events) = events(names: names)
        // The samples name their kinds by the defaults, whatever the log has taught, so they always read right.
        let formatter = EventFormatter(names: names, types: ConflictTypes(), snapshot: snapshot)
        return events.map { formatter.content(for: $0, detail: settings.detail, includeGameLog: settings.includeGameLog) }
    }
}
