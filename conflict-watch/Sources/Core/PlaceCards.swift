import Foundation

/// One rating on a zone card: "Starport 5 Good".
struct StatChip: Equatable {
    var label: String
    var value: Int
    var word: String?
    var quality: Galaxy.Quality
}

/// A line under a zone or planet: your standing, a conflict, a rumor, a contact.
struct PlaceNote: Equatable {
    enum Kind: Equatable { case standing, wanted, conflict, alliance, rumor, contact }
    var kind: Kind
    var text: String
}

struct ZoneCard: Equatable {
    var zoneId: Int
    var title: String
    /// "Indie Population", as the game labels it.
    var subtitle: String
    var isWild: Bool
    var stats: [StatChip]
    var notes: [PlaceNote]
}

struct PlanetCard: Equatable {
    var planetId: Int
    var title: String
    var subtitle: String
    var landed: Bool
    var notes: [PlaceNote]
    var zones: [ZoneCard]
}

/// Builds the cards the zone details view shows.
struct PlaceFormatter {
    var galaxy: Galaxy
    var names: Names
    var types = ConflictTypes()
    var intel = PlaceIntel()
    var standings: [Int: Standing] = [:]
    var conflicts: [Conflict] = []
    var contactKinds: [Int: String] = [:]
    var turn = 0

    func card(for planet: Planet) -> PlanetCard {
        var notes: [PlaceNote] = []
        for r in intel.rumors where r.scope == .planet && r.placeId == planet.id {
            notes.append(PlaceNote(kind: .rumor, text: "Rumor: \(r.name)\(timeLeft(r.turnEnding))"))
        }
        return PlanetCard(planetId: planet.id, title: planet.name, subtitle: planet.description,
                          landed: intel.landedPlanets.contains(planet.id), notes: notes,
                          zones: planet.zones.map(card(for:)))
    }

    /// Rumors the player knows of for a whole quadrant.
    func quadrantNotes(_ region: Int) -> [PlaceNote] {
        intel.rumors.filter { $0.scope == .quadrant && $0.placeId == region }
            .map { PlaceNote(kind: .rumor, text: "Rumor: \($0.name)\(timeLeft($0.turnEnding))") }
    }

    func card(for zone: Zone) -> ZoneCard {
        let owner = names.short(zone.factionId)
        let stats = zone.ratings.map { r, v in
            StatChip(label: r.label, value: v, word: r.word(v), quality: galaxy.quality(r, v))
        }
        var notes: [PlaceNote] = []
        if let s = standings[zone.factionId], let line = standingText(s) {
            notes.append(PlaceNote(kind: s.wanted > 0 ? .wanted : .standing, text: line))
        }
        if zone.factionId > 0 {
            for c in conflicts where c.factionA == zone.factionId || c.factionB == zone.factionId {
                let other = c.factionA == zone.factionId ? c.factionB : c.factionA
                let otherName = names.short(other)
                let kind = types.name(c.type)
                let left = c.hasEnd ? timeLeft(c.turnEnding) : ""
                if types.family(c.type) == .alliance {
                    notes.append(PlaceNote(kind: .alliance, text: "\(kind) with \(otherName)\(left)"))
                } else {
                    notes.append(PlaceNote(kind: .conflict, text: "\(kind) against \(otherName)\(left)"))
                }
            }
        }
        for r in intel.rumors where r.scope == .zone && r.placeId == zone.id {
            notes.append(PlaceNote(kind: .rumor, text: "Rumor: \(r.name)\(timeLeft(r.turnEnding))"))
        }
        for c in intel.contacts where c.zoneId == zone.id {
            var bits: [String] = []
            if let k = contactKinds[c.kind] { bits.append(k) }
            bits.append("Rep \(c.rep)")
            bits.append("Influence \(c.influence)")
            notes.append(PlaceNote(kind: .contact, text: "\(c.name): " + bits.joined(separator: ", ")))
        }
        return ZoneCard(zoneId: zone.id, title: zone.name, subtitle: "\(owner) \(zone.typeName)", isWild: zone.isWild,
                        stats: stats, notes: notes)
    }

    private func standingText(_ s: Standing) -> String? {
        var bits: [String] = []
        if s.rank > 0 { bits.append("Rank \(s.rank)") }
        if s.permit > 0 { bits.append("Permit \(s.permit)") }
        if s.edict > 0 { bits.append("Edict \(s.edict)") }
        if s.rep != 0 { bits.append("Rep \(s.rep)") }
        if s.wanted > 0 { return "You are wanted here" + (bits.isEmpty ? "" : " (\(bits.joined(separator: ", ")))") }
        return bits.isEmpty ? nil : "You: " + bits.joined(separator: ", ")
    }

    private func timeLeft(_ ending: Int) -> String {
        guard ending >= 0 else { return "" }
        let left = ending - turn
        return left > 0 ? " (\(left) day\(left == 1 ? "" : "s") left)" : " (ending)"
    }
}
