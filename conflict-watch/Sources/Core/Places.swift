import Foundation

/// A zone on a planet, from the galaxy map.
struct Zone: Equatable {
    var id: Int
    var name: String
    var planetId: Int
    var type: Int
    var factionId: Int
    /// Nonzero ratings, in display order.
    var ratings: [(Rating, Int)]

    var isWild: Bool { type == 9 }
    var typeName: String { GameNames.zoneTypes[type] ?? "Zone" }

    static func == (l: Zone, r: Zone) -> Bool {
        l.id == r.id && l.name == r.name && l.type == r.type && l.factionId == r.factionId
            && l.ratings.map(\.0) == r.ratings.map(\.0) && l.ratings.map(\.1) == r.ratings.map(\.1)
    }

    static let settledOrder: [Rating] = [.economy, .starport, .population, .spice, .law, .military, .government]
    static let wildOrder: [Rating] = [.explore, .richness, .gather, .cache, .danger]

    init(id: Int, name: String, planetId: Int, type: Int, factionId: Int, ratings: [(Rating, Int)]) {
        self.id = id
        self.name = name
        self.planetId = planetId
        self.type = type
        self.factionId = factionId
        self.ratings = ratings
    }

    init?(row: [String: SQLValue]) {
        guard let id = row["_id"]?.int else { return nil }
        let type = row["zoneType"]?.int ?? 0
        var ratings: [(Rating, Int)] = []
        for r in (type == 9 ? Self.wildOrder + Self.settledOrder : Self.settledOrder + Self.wildOrder) {
            if let v = row[r.column]?.int, v != 0 { ratings.append((r, v)) }
        }
        self.init(id: id, name: row["name"]?.string ?? "Zone \(id)", planetId: row["planetId"]?.int ?? 0, type: type,
                  factionId: row["factionId"]?.int ?? 0, ratings: ratings)
    }
}

struct Planet: Equatable {
    var id: Int
    var name: String
    var regionId: Int
    var type: Int
    var size: Int
    var atmosphere: Int
    var danger: Int
    var factionId: Int
    var zones: [Zone] = []

    /// "Jungle World · Tiny · Standard atmosphere · Corrosive"
    var description: String {
        var parts: [String] = []
        if let t = GameNames.planetTypes[type] { parts.append(t) }
        if let s = GameNames.word(GameNames.planetSizes, size) { parts.append(s) }
        if let a = GameNames.word(GameNames.atmospheres, atmosphere) { parts.append("\(a) atmosphere") }
        if let d = GameNames.word(GameNames.planetDangers, danger) { parts.append(d) }
        return parts.joined(separator: " \u{00B7} ")
    }
}

/// The static galaxy: every planet and zone, and where each rating sits across the galaxy.
struct Galaxy {
    var planets: [Int: Planet] = [:]
    var planetsByRegion: [Int: [Int]] = [:]
    /// Per rating, the values a third of the galaxy's zones are at or below (low) and at or above (high).
    var bands: [Rating: (low: Int, high: Int)] = [:]

    var isEmpty: Bool { planets.isEmpty }

    static func read(_ db: SQLiteDB) throws -> Galaxy {
        var g = Galaxy()
        guard db.tableExists("MapPlanet"), db.tableExists("MapZone") else { return g }
        for row in try db.query("SELECT * FROM MapPlanet") {
            guard let id = row["_id"]?.int else { continue }
            g.planets[id] = Planet(id: id, name: row["name"]?.string ?? "Planet \(id)", regionId: row["regionId"]?.int ?? 0,
                                   type: row["type"]?.int ?? 0, size: row["size"]?.int ?? 0,
                                   atmosphere: row["atmosphere"]?.int ?? 0, danger: row["danger"]?.int ?? 0,
                                   factionId: row["factionId"]?.int ?? 0)
        }
        var values: [Rating: [Int]] = [:]
        for row in try db.query("SELECT * FROM MapZone ORDER BY _id") {
            guard let z = Zone(row: row) else { continue }
            g.planets[z.planetId]?.zones.append(z)
            for (r, v) in z.ratings { values[r, default: []].append(v) }
        }
        for (id, p) in g.planets {
            g.planetsByRegion[p.regionId, default: []].append(id)
        }
        for k in g.planetsByRegion.keys {
            g.planetsByRegion[k]?.sort { (g.planets[$0]?.name ?? "") < (g.planets[$1]?.name ?? "") }
        }
        for (r, vs) in values where !vs.isEmpty {
            let s = vs.sorted()
            g.bands[r] = (low: s[s.count / 3], high: s[(s.count * 2) / 3])
        }
        return g
    }

    func planets(inRegion region: Int) -> [Planet] {
        (planetsByRegion[region] ?? []).compactMap { planets[$0] }
    }

    /// Planets whose name, or one of whose zones' names, contains `text` (ignoring case and accents).
    func search(_ text: String) -> [Planet] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        func has(_ s: String) -> Bool { s.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return planets.values.filter { p in has(p.name) || p.zones.contains { has($0.name) } }.sorted { $0.name < $1.name }
    }

    /// How good a value is for this rating, relative to the rest of the galaxy.
    func quality(_ r: Rating, _ v: Int) -> Quality {
        guard let b = bands[r], b.high > b.low else {
            return .middling
        }
        let level: Quality = v >= b.high ? .high : (v <= b.low ? .low : .middling)
        switch r.tone {
        case .higherIsBetter: return level == .high ? .good : (level == .low ? .poor : .middling)
        case .higherIsWorse: return level == .high ? .bad : (level == .low ? .good : .middling)
        case .neutral: return level == .high ? .high : (level == .low ? .low : .middling)
        }
    }

    enum Quality: Equatable {
        case good, middling, poor, bad
        /// For neutral ratings: notably high or low, neither good nor bad.
        case high, low
    }
}

/// What the save says the player knows about places: rumors they've heard, contacts they've met, worlds they've
/// landed on. Rumors and contacts the player hasn't discovered are left out, so nothing is spoiled.
struct PlaceIntel: Equatable {
    struct Rumor: Equatable {
        enum Scope: String { case zone, planet, quadrant }
        var scope: Scope
        var placeId: Int
        var type: Int
        var turnEnding: Int

        var name: String {
            let table: [Int: String]
            switch scope {
            case .zone: table = GameNames.zoneRumors
            case .planet: table = GameNames.planetRumors
            case .quadrant: table = GameNames.quadrantRumors
            }
            return table[type] ?? "Rumor \(type)"
        }
    }

    struct Contact: Equatable {
        var id: Int
        var name: String
        var kind: Int
        var zoneId: Int
        var factionId: Int
        var rep: Int
        var influence: Int
    }

    var rumors: [Rumor] = []
    var contacts: [Contact] = []
    var landedPlanets: Set<Int> = []

    static func read(_ db: SQLiteDB) throws -> PlaceIntel {
        var intel = PlaceIntel()
        let rumorTables: [(String, String, Rumor.Scope)] = [
            ("RumorZone", "mapZoneId", .zone), ("RumorPlanet", "mapPlanetId", .planet), ("RumorQuadrant", "regionId", .quadrant),
        ]
        for (table, idColumn, scope) in rumorTables where db.tableExists(table) {
            let rows = try db.query("SELECT * FROM \(table) WHERE characterKnows = 1 AND (characterIgnored IS NULL OR characterIgnored = 0)")
            for row in rows {
                intel.rumors.append(Rumor(scope: scope, placeId: row[idColumn]?.int ?? 0, type: row["rumorType"]?.int ?? 0,
                                          turnEnding: row["turnEnding"]?.int ?? -1))
            }
        }
        if db.tableExists("GameContact") {
            for row in try db.query("SELECT * FROM GameContact WHERE characterKnows = 1") {
                guard let id = row["_id"]?.int else { continue }
                intel.contacts.append(Contact(id: id, name: row["displayName"]?.string ?? "Contact \(id)",
                                              kind: row["contactId"]?.int ?? 0, zoneId: row["mapZoneId"]?.int ?? 0,
                                              factionId: row["factionId"]?.int ?? 0, rep: row["contactRep"]?.int ?? 0,
                                              influence: row["influenceScore"]?.int ?? 0))
            }
        }
        if db.tableExists("GameKnownPlanet") {
            for row in try db.query("SELECT planetId FROM GameKnownPlanet") {
                if let p = row["planetId"]?.int { intel.landedPlanets.insert(p) }
            }
        }
        return intel
    }
}
