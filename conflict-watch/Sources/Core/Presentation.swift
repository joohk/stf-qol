import Foundation

enum Accent: String, Equatable {
    case war, trade, covert, alliance, neutral, info

    init(_ family: ConflictFamily) {
        switch family {
        case .war: self = .war
        case .trade: self = .trade
        case .covert: self = .covert
        case .alliance: self = .alliance
        case .unknown: self = .neutral
        }
    }
}

/// What a toast shows. Built from events here, drawn by the app.
struct ToastContent: Equatable {
    var title: String
    var subtitle: String
    var lines: [String] = []
    var accent: Accent
}

/// Turns conflict events into toast text.
struct EventFormatter {
    var names: Names
    var types: ConflictTypes
    var standings: [Int: Standing] = [:]
    var contactNames: [Int: String] = [:]
    var currentTurn: Int = 0
    var playerRegion: Int = 0

    init(names: Names, types: ConflictTypes, snapshot: Snapshot? = nil) {
        self.names = names
        self.types = types
        if let snapshot {
            standings = snapshot.standings
            contactNames = snapshot.contactNames
            currentTurn = snapshot.turn
            playerRegion = snapshot.playerRegion
        }
    }

    func content(for e: ConflictEvent, detail: Settings.Detail, includeGameLog: Bool) -> ToastContent {
        let c = e.conflict
        let kind = types.name(c.type)
        let family = types.family(c.type)
        let a = names.faction(c.factionA)
        let b = names.faction(c.factionB)
        let alliance = family == .alliance
        var lines: [String] = []
        let title: String
        var subtitle: String

        switch e.kind {
        case .started:
            title = alliance ? "New alliance: \(kind)" : "New conflict: \(kind)"
            subtitle = alliance ? "\(a) with \(b)" : "\(a) vs \(b)"
            lines.append(timeLeft(c, turn: e.turn))
            if detail == .full { lines.append(contentsOf: placeAndPeople(c)) }

        case .ended:
            title = alliance ? "Alliance over: \(kind)" : "Conflict over: \(kind)"
            if alliance {
                subtitle = "\(a) and \(b)"
            } else {
                switch ConflictDiff.outcome(c) {
                case .won(let w, let l, let ws, let ls):
                    subtitle = "\(names.faction(w)) won over \(names.faction(l)) (\(ws) to \(ls))"
                case .even(let s):
                    subtitle = "\(a) and \(b) ended level (\(s) each)"
                }
            }
            let lasted = e.turn - c.turnStarted
            if lasted > 0 { lines.append("Lasted \(days(lasted))") }
            if detail == .full {
                if let part = playerPart(c) { lines.append(part) }
                lines.append(contentsOf: placeAndPeople(c))
            }

        case .extended:
            title = alliance ? "Alliance extended: \(kind)" : "Conflict extended: \(kind)"
            subtitle = alliance ? "\(a) with \(b)" : "\(a) vs \(b)"
            var line = timeLeft(c, turn: e.turn)
            if let prev = e.previousEnding, c.turnEnding > prev {
                line += " (pushed back \(days(c.turnEnding - prev)))"
            }
            lines.append(line)
        }

        if detail == .full, let standing = standingLine(c) {
            lines.append(standing)
        }
        if detail == .full, includeGameLog, let log = e.gameLog, !log.isEmpty {
            lines.append("Log: \u{201C}\(log)\u{201D}")
        }
        return ToastContent(title: title, subtitle: subtitle, lines: lines, accent: Accent(family))
    }

    /// One line per active conflict, for the menu.
    func menuLine(for c: Conflict) -> String {
        let alliance = types.family(c.type) == .alliance
        let a = names.faction(c.factionA)
        let b = names.faction(c.factionB)
        let pair = alliance ? "\(a) with \(b)" : "\(a) vs \(b)"
        return "\(types.name(c.type)): \(pair) \u{2014} \(shortTimeLeft(c))"
    }

    /// A start event for a conflict already running, to show it again from the menu.
    func reminder(for c: Conflict) -> ToastContent {
        var t = content(for: ConflictEvent(kind: .started, conflict: c, turn: currentTurn), detail: .full, includeGameLog: false)
        t.title = types.family(c.type) == .alliance ? "Alliance: \(types.name(c.type))" : "Conflict: \(types.name(c.type))"
        if c.scoreA != 0 || c.scoreB != 0 {
            t.lines.insert("Score: \(names.faction(c.factionA)) \(c.scoreA), \(names.faction(c.factionB)) \(c.scoreB)", at: 1)
        }
        return t
    }

    // MARK: - Pieces

    func days(_ n: Int) -> String {
        n == 1 ? "1 day" : "\(n) days"
    }

    func timeLeft(_ c: Conflict, turn: Int) -> String {
        guard c.hasEnd else { return "No set end" }
        let left = c.turnEnding - turn
        return left > 0 ? "Ends in about \(days(left))" : "Ends any day now"
    }

    func shortTimeLeft(_ c: Conflict) -> String {
        guard c.hasEnd else { return "no set end" }
        let left = c.turnEnding - currentTurn
        return left > 0 ? "\(days(left)) left" : "ending"
    }

    private func placeAndPeople(_ c: Conflict) -> [String] {
        var out: [String] = []
        if let q = names.quadrant(c.regionId) {
            out.append(c.regionId == playerRegion ? "Quadrant: \(q) (you are here)" : "Quadrant: \(q)")
        }
        if c.contactId > 0, let n = contactNames[c.contactId] {
            out.append("Contact: \(n)")
        }
        return out
    }

    private func playerPart(_ c: Conflict) -> String? {
        var parts: [String] = []
        if c.playerScoreA > 0 { parts.append("+\(c.playerScoreA) for \(names.faction(c.factionA))") }
        if c.playerScoreB > 0 { parts.append("+\(c.playerScoreB) for \(names.faction(c.factionB))") }
        return parts.isEmpty ? nil : "Your part: " + parts.joined(separator: ", ")
    }

    /// "You: Rank 3, Rep 120 with A · Wanted by B (Rep -40)", or nil when the player has no ties to either side.
    func standingLine(_ c: Conflict) -> String? {
        var parts: [String] = []
        for f in [c.factionA, c.factionB] {
            guard let s = standings[f] else { continue }
            var bits: [String] = []
            if s.rank > 0 { bits.append("Rank \(s.rank)") }
            if s.permit > 0 { bits.append("Permit \(s.permit)") }
            if s.edict > 0 { bits.append("Edict \(s.edict)") }
            if s.rep != 0 { bits.append("Rep \(s.rep)") }
            let name = names.faction(f)
            if s.wanted > 0 {
                parts.append(bits.isEmpty ? "Wanted by \(name)" : "Wanted by \(name) (\(bits.joined(separator: ", ")))")
            } else if !bits.isEmpty {
                parts.append("\(bits.joined(separator: ", ")) with \(name)")
            }
        }
        return parts.isEmpty ? nil : "You: " + parts.joined(separator: " \u{00B7} ")
    }
}

/// Which events the player asked to see.
enum EventFilter {
    static func shouldShow(_ e: ConflictEvent, types: ConflictTypes, standings: [Int: Standing], settings s: Settings) -> Bool {
        if types.family(e.conflict.type) == .alliance && !s.showAlliances { return false }
        switch e.kind {
        case .started: if !s.showStarts { return false }
        case .ended: if !s.showEnds { return false }
        case .extended: if !s.showExtensions { return false }
        }
        if s.filter == .withStanding {
            return standings[e.conflict.factionA]?.isNotable == true || standings[e.conflict.factionB]?.isNotable == true
        }
        return true
    }
}

enum ToastBatcher {
    /// Many changes at once (after a long jump, say) shouldn't bury the screen: keep the first few and fold the
    /// rest into one toast pointing at the menu.
    static func collapse(_ toasts: [ToastContent], limit: Int) -> [ToastContent] {
        let limit = max(1, limit)
        guard toasts.count > limit else { return toasts }
        let kept = Array(toasts.prefix(limit - 1))
        let rest = toasts.count - kept.count
        let summary = ToastContent(
            title: "\(rest) more conflict changes",
            subtitle: "See Recent in the Conflict Watch menu",
            lines: toasts.dropFirst(kept.count).prefix(4).map { "\($0.title): \($0.subtitle)" },
            accent: .info)
        return kept + [summary]
    }
}
