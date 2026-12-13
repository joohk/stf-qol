import Foundation

/// What the log window shows. Kinds are stored as the hidden ones, so a kind a later version adds shows by default.
struct LogFilter: Codable, Equatable {
    enum FactionScope: Codable, Equatable {
        case any
        /// Factions you hold rank, a permit or an edict with, or are wanted by.
        case ties
        case one(Int)
    }

    var hiddenKinds: Set<LogKind> = [.influence]
    var faction: FactionScope = .any
    /// Only the last N days; nil for all.
    var lastDays: Int?
    /// Only lines added since the player last looked.
    var newOnly = false
    /// Not saved between launches, so the window never reopens on a puzzling search.
    var text = ""

    enum CodingKeys: String, CodingKey { case hiddenKinds, faction, lastDays, newOnly }

    init() {}

    init(hiddenKinds: Set<LogKind>, faction: FactionScope = .any, lastDays: Int? = nil, newOnly: Bool = false) {
        self.hiddenKinds = hiddenKinds
        self.faction = faction
        self.lastDays = lastDays
        self.newOnly = newOnly
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let names = (try? c.decode([String].self, forKey: .hiddenKinds)) ?? [LogKind.influence.rawValue]
        hiddenKinds = Set(names.compactMap(LogKind.init(rawValue:)))
        faction = (try? c.decode(FactionScope.self, forKey: .faction)) ?? .any
        lastDays = try? c.decodeIfPresent(Int.self, forKey: .lastDays)
        newOnly = (try? c.decode(Bool.self, forKey: .newOnly)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(hiddenKinds.map(\.rawValue).sorted(), forKey: .hiddenKinds)
        try c.encode(faction, forKey: .faction)
        try c.encodeIfPresent(lastDays, forKey: .lastDays)
        try c.encode(newOnly, forKey: .newOnly)
    }

    /// One-click views.
    static let presets: [(name: String, filter: LogFilter)] = [
        ("Headlines", LogFilter(hiddenKinds: [.influence])),
        ("Since I last looked", LogFilter(hiddenKinds: [.influence], newOnly: true)),
        ("Wars & alliances", LogFilter(hiddenKinds: Set(LogKind.allCases).subtracting([.conflicts]))),
        ("My captain", LogFilter(hiddenKinds: Set(LogKind.allCases).subtracting([.career, .crew, .travels, .story]))),
        ("My factions", LogFilter(hiddenKinds: [.influence], faction: .ties)),
        ("Everything", LogFilter(hiddenKinds: [])),
    ]

    /// The preset this filter is, ignoring the search text.
    var presetName: String? {
        var plain = self
        plain.text = ""
        return Self.presets.first { $0.filter == plain }?.name
    }

    var isDefault: Bool { self == LogFilter() }

    func matches(_ e: LogEntry, currentDay: Int, standings: [Int: Standing], isNew: Bool, names: Names) -> Bool {
        if hiddenKinds.contains(e.kind) { return false }
        if newOnly && !isNew { return false }
        if let n = lastDays, e.day >= 0, e.day < currentDay - n { return false }
        switch faction {
        case .any: break
        case .ties:
            if !e.factions.contains(where: { standings[$0]?.isNotable == true }) && !e.kind.isCaptain { return false }
        case .one(let f):
            if !e.factions.contains(f) { return false }
        }
        let words = text.split(whereSeparator: { $0 == " " }).map(String.init)
        if !words.isEmpty {
            let hay = e.searchText + " " + e.factions.map { names.faction($0) }.joined(separator: " ")
            for w in words where hay.range(of: w, options: [.caseInsensitive, .diacriticInsensitive]) == nil {
                return false
            }
        }
        return true
    }

    /// Plain words for the footer: "Influence hidden · Factions I have ties to · last 30 days".
    func summary(names: Names) -> String {
        var parts: [String] = []
        let hidden = LogKind.allCases.filter { hiddenKinds.contains($0) && $0 != .other }
        if !hidden.isEmpty {
            parts.append(hidden.count > 4 ? "only \(LogKind.allCases.filter { !hiddenKinds.contains($0) && $0 != .other }.map(\.label).joined(separator: ", "))"
                                          : "\(hidden.map(\.label).joined(separator: ", ")) hidden")
        }
        switch faction {
        case .any: break
        case .ties: parts.append("factions I have ties to")
        case .one(let f): parts.append(names.faction(f))
        }
        if let n = lastDays { parts.append("last \(n) days") }
        if newOnly { parts.append("new only") }
        if !text.isEmpty { parts.append("\u{201C}\(text)\u{201D}") }
        return parts.joined(separator: " \u{00B7} ")
    }
}

/// Where the player has read up to, per campaign: the highest id read in each log table, and how many of Conflict
/// Watch's own "seen" lines.
struct ReadMarker: Codable, Equatable {
    var ids: [String: Int] = [:]
    var seenCount = 0

    func isNew(_ e: LogEntry) -> Bool {
        switch e.source {
        case .game: return e.id > (ids[e.table] ?? Int.max)
        case .seen: return e.id >= seenCount
        case .fromSave: return false
        }
    }

    /// Everything up to now counts as read.
    static func upTo(_ entries: [LogEntry], seenCount: Int) -> ReadMarker {
        var m = ReadMarker(seenCount: seenCount)
        for e in entries where e.source == .game {
            m.ids[e.table] = max(m.ids[e.table] ?? 0, e.id)
        }
        return m
    }

    /// A restored save can hold fewer lines than were read: then this table's marker drops to what it holds.
    func clamped(to entries: [LogEntry]) -> ReadMarker {
        var m = self
        var maxIds: [String: Int] = [:]
        for e in entries where e.source == .game { maxIds[e.table] = max(maxIds[e.table] ?? 0, e.id) }
        for (t, id) in m.ids where (maxIds[t] ?? 0) < id { m.ids[t] = maxIds[t] ?? 0 }
        return m
    }
}

/// Per-campaign state Conflict Watch keeps between launches: the read marker and the conflict ends it saw. Stored as
/// JSON in ~/Library/Application Support/Conflict Watch/Campaigns, never near the game's files. Holds no log text
/// and no names.
struct CampaignState: Codable, Equatable {
    var version = 1
    var marker: ReadMarker?
    var seen: [SeenEnd] = []
    var lastDay = 0

    static var folder: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.path
            ?? NSHomeDirectory() + "/Library/Application Support"
        return base + "/Conflict Watch/Campaigns"
    }

    static func path(for key: String, in folder: String = folder) -> String {
        "\(folder)/\(key).json"
    }

    static func load(key: String, folder: String = folder) -> CampaignState {
        let p = path(for: key, in: folder)
        guard let data = FileManager.default.contents(atPath: p) else { return CampaignState() }
        guard let s = try? JSONDecoder().decode(CampaignState.self, from: data) else {
            // Keep the unreadable file aside and start over: only the read marker and seen ends are lost.
            try? FileManager.default.moveItem(atPath: p, toPath: p + ".corrupt")
            return CampaignState()
        }
        return s
    }

    func save(key: String, folder: String = folder) {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: URL(fileURLWithPath: Self.path(for: key, in: folder)), options: .atomic)
        }
    }
}
