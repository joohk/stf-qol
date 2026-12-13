import Foundation

/// What a log line is about, as players see it. Each game category maps to one kind; the kinds are the filter chips.
enum LogKind: String, CaseIterable, Codable {
    case conflicts, story, rumors, moves, influence, career, crew, travels, other

    var label: String {
        switch self {
        case .conflicts: return "Conflicts"
        case .story: return "Story"
        case .rumors: return "Rumors"
        case .moves: return "Moves"
        case .influence: return "Influence"
        case .career: return "Career"
        case .crew: return "Crew"
        case .travels: return "Travels"
        case .other: return "Other"
        }
    }

    /// About the player's own captain and crew (the teal "you" colour).
    var isCaptain: Bool { self == .career || self == .crew || self == .travels }

    var accent: LogAccent {
        switch self {
        case .conflicts: return .conflict(.unknown)
        case .story: return .story
        case .rumors, .moves, .influence: return .galaxy
        case .career, .crew, .travels: return .captain
        case .other: return .galaxy
        }
    }
}

/// How loud a line is: headlines get a card, normal lines a thin edge, quiet lines are dimmed.
enum LogTier: Int, Codable {
    case headline = 0, normal = 1, quiet = 2
}

/// A line's colour. Conflict colours are the toasts' own; blue is the story, teal is you, slate is galaxy chatter.
enum LogAccent: Equatable {
    case conflict(ConflictFamily)
    case story, captain, galaxy
}

/// One row of the log window: a game line, or one Conflict Watch adds to fill a gap.
struct LogEntry: Equatable {
    enum Source: Equatable {
        /// A line from the game's log.
        case game
        /// A conflict found in the save that the log never mentioned (it started before the log, or silently).
        case fromSave
        /// A conflict end Conflict Watch saw while running, with no line in the game's log.
        case seen
    }

    var key: String
    var source: Source
    var table: String
    var id: Int
    var day: Int
    var category: Int
    var kind: LogKind
    var tier: LogTier
    var accent: LogAccent
    /// An SF Symbol name.
    var symbol: String
    /// A label for lines of a category Conflict Watch doesn't know ("Galaxy news · type 11"), else nil.
    var unknownLabel: String?
    /// The game's own words (or Conflict Watch's, for added lines).
    var text: String
    /// Conflict rows read like the toasts: "Conflict over: Trade War" / "Steel Song won over Clan Javat" / details.
    var title: String?
    var subtitle: String?
    var detail: String?
    /// Factions the line is about.
    var factions: Set<Int>
    var regionId: Int
    var contactId: Int
    /// The live conflict this line is about, if it's still running.
    var conflictId: Int?

    /// Text a search matches against.
    var searchText: String {
        [title, subtitle, detail, text, unknownLabel].compactMap { $0 }.joined(separator: " ")
    }
}

/// Classifies, parses and links log lines.
enum LogClassifier {
    struct Style {
        var kind: LogKind
        var tier: LogTier
        var symbol: String
    }

    static func style(table: String, category: Int, text: String) -> Style {
        switch (table, category) {
        case ("SystemLog", 1): return Style(kind: .rumors, tier: .normal, symbol: "ear")
        case ("SystemLog", 3): return Style(kind: .conflicts, tier: .headline, symbol: "flag.2.crossed.fill")
        case ("SystemLog", 4): return Style(kind: .conflicts, tier: .headline, symbol: "flag.checkered")
        case ("SystemLog", 5): return Style(kind: .influence, tier: .quiet, symbol: "arrow.up.right")
        case ("SystemLog", 7):
            let t = text.lowercased()
            let symbol = t.contains("festival") ? "party.popper"
                : t.contains("embargo") ? "nosign"
                : (t.contains("shortage") || t.contains("tariff")) ? "chart.line.downtrend.xyaxis"
                : "person.crop.circle.badge.exclamationmark"
            return Style(kind: .moves, tier: .normal, symbol: symbol)
        case ("SystemLog", 8): return Style(kind: .story, tier: .headline, symbol: "newspaper.fill")
        case ("CaptainsLog", 4): return Style(kind: .travels, tier: .quiet, symbol: "mappin.and.ellipse")
        case ("CaptainsLog", 6): return Style(kind: .career, tier: .normal, symbol: "checkmark.seal")
        case ("CaptainsLog", 7): return Style(kind: .career, tier: .normal, symbol: "rosette")
        case ("CaptainsLog", 8): return Style(kind: .crew, tier: .normal, symbol: "person.badge.plus")
        case ("CaptainsLog", 9): return Style(kind: .crew, tier: .quiet, symbol: "sparkle")
        case ("CaptainsLog", 10): return Style(kind: .story, tier: .normal, symbol: "book.closed")
        default: return Style(kind: .other, tier: .normal, symbol: "questionmark.circle")
        }
    }

    static func unknownLabel(table: String, category: Int) -> String {
        let log: String
        switch table {
        case "SystemLog": log = "Galaxy news"
        case "CaptainsLog": log = "Captain's log"
        case "ShipsLog": log = "Ship's log"
        case "CrewLog": log = "Crew log"
        default: log = table
        }
        return "\(log) \u{00B7} type \(category)"
    }

    /// What a conflict line says.
    struct ConflictLine: Equatable {
        enum Kind: Equatable { case began, ended }
        var kind: Kind
        var typeName: String
        var factionA: Int
        var factionB: Int
        /// For ends: who the game says won.
        var winner: Int?
    }

    private static let endPatterns: [(NSRegularExpression, winner: Int, loser: Int, kind: Int)] = {
        // The game's end sentences, with the places of winner, loser and kind.
        let specs: [(String, Int, Int, Int)] = [
            (#"^The economic pressure exerted by (.+) has defeated (.+) in an? (.+) Conflict\.?$"#, 1, 2, 3),
            (#"^Many died on both sides of the (.+) Conflict, but in the end (.+) emerged the victor over (.+?)\.?$"#, 2, 3, 1),
            (#"^Secrets were stolen by both sides of the (.+) Conflict, but (.+) emerged with the strong upper hand over (.+?)\.?$"#, 2, 3, 1),
            (#"^Many death warrants were served by both sides of the (.+) Conflict, but in the end (.+) spilt more blood than (.+?)\.?$"#, 2, 3, 1),
        ]
        return specs.compactMap { spec in
            (try? NSRegularExpression(pattern: spec.0)).map { ($0, spec.1, spec.2, spec.3) }
        }
    }()

    private static let beganPattern = try? NSRegularExpression(pattern: #"^(.+) have begun an? (.+?) Conflict\.?$"#)

    static func parseConflict(_ text: String, names: Names) -> ConflictLine? {
        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        if let m = beganPattern?.firstMatch(in: text, range: all) {
            let pair = ns.substring(with: m.range(at: 1))
            let kind = ns.substring(with: m.range(at: 2))
            var from = pair.startIndex
            while let and = pair.range(of: " and ", range: from..<pair.endIndex) {
                if let a = names.factionId(matching: String(pair[..<and.lowerBound])),
                   let b = names.factionId(matching: String(pair[and.upperBound...])) {
                    return ConflictLine(kind: .began, typeName: kind, factionA: a, factionB: b)
                }
                from = and.upperBound
            }
            return nil
        }
        for (re, w, l, k) in endPatterns {
            guard let m = re.firstMatch(in: text, range: all) else { continue }
            guard let winner = names.factionId(matching: ns.substring(with: m.range(at: w))),
                  let loser = names.factionId(matching: ns.substring(with: m.range(at: l))) else { continue }
            return ConflictLine(kind: .ended, typeName: ns.substring(with: m.range(at: k)), factionA: winner,
                                factionB: loser, winner: winner)
        }
        return nil
    }
}

extension Names {
    /// The faction whose name, full or short, is exactly `phrase`.
    func factionId(matching phrase: String) -> Int? {
        let p = phrase.trimmingCharacters(in: .whitespaces)
        return factions.keys.sorted().first { isFaction(p, $0) }
    }

    /// Every faction the text names, full or short.
    func factionsMentioned(in text: String) -> Set<Int> {
        Set(factions.keys.filter { mentions(text, faction: $0) })
    }
}

/// A conflict end seen by Conflict Watch, kept so it can be shown after the conflict is gone from the save.
struct SeenEnd: Codable, Equatable {
    var day: Int
    var factionA: Int
    var factionB: Int
    var type: Int
    var turnStarted: Int
    var scoreA: Int
    var scoreB: Int
}

/// Builds the log window's rows from the save.
enum LogBook {
    static func build(lines: [LogLine], snapshot: Snapshot, names: Names, types: ConflictTypes,
                      seen: [SeenEnd] = []) -> [LogEntry] {
        var out: [LogEntry] = []
        var beganDays: [String: [(day: Int, type: String)]] = [:]  // pair key -> starts
        func pairKey(_ a: Int, _ b: Int) -> String { a < b ? "\(a)-\(b)" : "\(b)-\(a)" }
        let live = Array(snapshot.conflicts.values)
        var linkedLive: Set<Int> = []

        for line in lines {
            let style = LogClassifier.style(table: line.table, category: line.category, text: line.text)
            var e = LogEntry(
                key: "\(line.table)#\(line.id)", source: .game, table: line.table, id: line.id, day: line.turn,
                category: line.category, kind: style.kind, tier: style.tier, accent: style.kind.accent,
                symbol: style.symbol,
                unknownLabel: style.kind == .other ? LogClassifier.unknownLabel(table: line.table, category: line.category) : nil,
                text: line.text, factions: names.factionsMentioned(in: line.text), regionId: line.regionId,
                contactId: line.contactId)
            if line.contactId > 0, let c = snapshot.logContacts[line.contactId], c.factionId >= 0 {
                e.factions.insert(c.factionId)
            }
            if style.kind == .conflicts, let p = LogClassifier.parseConflict(line.text, names: names) {
                e.factions.formUnion([p.factionA, p.factionB])
                let family = ConflictTypes.family(ofName: p.typeName)
                e.accent = .conflict(family)
                let alliance = family == .alliance
                let a = names.faction(p.factionA)
                let b = names.faction(p.factionB)
                switch p.kind {
                case .began:
                    e.title = ConflictTypes.headline(p.typeName, started: true)
                    e.subtitle = alliance ? "\(a) with \(b)" : "\(a) vs \(b)"
                    e.symbol = alliance ? "link" : "flag.2.crossed.fill"
                    beganDays[pairKey(p.factionA, p.factionB), default: []].append((line.turn, p.typeName))
                    if let c = live.first(where: {
                        Set([$0.factionA, $0.factionB]) == Set([p.factionA, p.factionB]) && $0.turnStarted == line.turn
                    }) {
                        e.conflictId = c.id
                        linkedLive.insert(c.id)
                        e.detail = liveDetail(c, turn: snapshot.turn, names: names)
                    }
                case .ended:
                    e.title = ConflictTypes.headline(p.typeName, started: false)
                    e.subtitle = alliance ? "\(a) and \(b)" : "\(a) won over \(b)"
                    e.symbol = alliance ? "scissors" : "flag.checkered"
                    if let start = beganDays[pairKey(p.factionA, p.factionB)]?.last(where: { $0.type == p.typeName && $0.day <= line.turn }) {
                        e.detail = "Began day \(start.day) \u{00B7} lasted \(line.turn - start.day) days"
                    }
                }
            }
            out.append(e)
        }

        // A start whose conflict has ended points forward to its end.
        for i in out.indices where out[i].source == .game && out[i].kind == .conflicts && out[i].conflictId == nil
            && out[i].title.map({ $0.hasPrefix("New") }) == true {
            let start = out[i]
            if let end = out.first(where: { e in
                e.source == .game && e.day >= start.day && e.key != start.key && e.factions == start.factions
                    && e.title.map({ $0.hasPrefix("Conflict over") || $0.hasPrefix("Alliance over") }) == true
                    && e.detail?.hasPrefix("Began day \(start.day)") == true
            }) {
                let outcome = end.subtitle.map { " \u{00B7} \($0)" } ?? ""
                out[i].detail = "Ended day \(end.day)\(outcome)"
            }
        }

        // Conflicts in the save that the log never announced.
        for c in live where !linkedLive.contains(c.id) {
            let kind = types.name(c.type)
            let family = types.family(c.type)
            let alliance = family == .alliance
            let a = names.faction(c.factionA)
            let b = names.faction(c.factionB)
            out.append(LogEntry(
                key: "save#\(c.id)", source: .fromSave, table: "", id: c.id, day: c.turnStarted, category: 0,
                kind: .conflicts, tier: .headline, accent: .conflict(family), symbol: alliance ? "link" : "flag.2.crossed.fill",
                unknownLabel: nil,
                text: "Found in the save: the game's log has no line for the start of this \(alliance ? "alliance" : "conflict").",
                title: ConflictTypes.headline(kind, started: true),
                subtitle: alliance ? "\(a) with \(b)" : "\(a) vs \(b)",
                detail: liveDetail(c, turn: snapshot.turn, names: names) + " \u{00B7} from the save",
                factions: [c.factionA, c.factionB], regionId: c.regionId, contactId: c.contactId, conflictId: c.id))
        }

        // Ends Conflict Watch saw that the log doesn't have.
        for (i, s) in seen.enumerated() {
            let hasLine = out.contains { e in
                e.kind == .conflicts && e.source == .game && e.day == s.day && e.factions.isSuperset(of: [s.factionA, s.factionB])
                    && (e.title?.hasPrefix("Conflict over") == true || e.title?.hasPrefix("Alliance over") == true)
            }
            if hasLine { continue }
            let kind = types.name(s.type)
            let family = types.family(s.type)
            let alliance = family == .alliance
            let a = names.faction(s.factionA)
            let b = names.faction(s.factionB)
            let subtitle: String
            if alliance {
                subtitle = "\(a) and \(b)"
            } else if s.scoreA == s.scoreB {
                subtitle = "\(a) and \(b) ended level"
            } else {
                let (w, l, ws, ls) = s.scoreA > s.scoreB ? (a, b, s.scoreA, s.scoreB) : (b, a, s.scoreB, s.scoreA)
                subtitle = "\(w) won over \(l) (\(ws) to \(ls))"
            }
            out.append(LogEntry(
                key: "seen#\(i)#\(s.day)#\(s.factionA)-\(s.factionB)", source: .seen, table: "", id: i, day: s.day, category: 0,
                kind: .conflicts, tier: .headline, accent: .conflict(family), symbol: alliance ? "scissors" : "flag.checkered",
                unknownLabel: nil, text: "Seen by Conflict Watch: the game's log has no line for this end.",
                title: ConflictTypes.headline(kind, started: false), subtitle: subtitle,
                detail: "Began day \(s.turnStarted) \u{00B7} lasted \(s.day - s.turnStarted) days \u{00B7} seen by Conflict Watch",
                factions: [s.factionA, s.factionB], regionId: -1, contactId: 0))
        }

        let tableOrder = ["SystemLog": 0, "CaptainsLog": 1, "ShipsLog": 2, "CrewLog": 3]
        return out.sorted { l, r in
            if l.day != r.day { return l.day < r.day }
            if l.tier != r.tier { return l.tier.rawValue < r.tier.rawValue }
            let lt = tableOrder[l.table] ?? 4, rt = tableOrder[r.table] ?? 4
            if lt != rt { return lt < rt }
            return l.id < r.id
        }
    }

    static func liveDetail(_ c: Conflict, turn: Int, names: Names) -> String {
        var parts: [String] = []
        if c.hasEnd {
            let left = c.turnEnding - turn
            parts.append(left > 0 ? "\(left) days left" : "ending")
        } else {
            parts.append("no set end")
        }
        if c.scoreA != 0 || c.scoreB != 0 {
            let a = names.short(c.factionA)
            let b = names.short(c.factionB)
            parts.append("\(a) \(c.scoreA) \u{2013} \(c.scoreB) \(b)")
        }
        if c.playerScoreA > 0 || c.playerScoreB > 0 {
            parts.append("your part +\(c.playerScoreA + c.playerScoreB)")
        }
        return parts.joined(separator: " \u{00B7} ")
    }
}
