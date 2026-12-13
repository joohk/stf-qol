import Foundation

enum ConflictFamily: String {
    case war, trade, covert, alliance, unknown
}

/// Names for the save's conflictType numbers.
///
/// 3, 4 and 7 were confirmed against a live save, by matching each conflict's start day to the game's
/// "... have begun a <Kind> Conflict." log line. The others follow the order the game lists its kinds in, which those
/// three fit. Whenever the game's log names a conflict's kind, that name is learned and wins (see `learn`).
struct ConflictTypes: Equatable {
    static let defaults: [Int: String] = [
        1: "Trade Ban",
        2: "Trade War",
        3: "Spy War",
        4: "Solar War",
        5: "Alliance",
        6: "Trade Alliance",
        7: "Duel of Assassins",
    ]

    var learned: [Int: String] = [:]

    func name(_ type: Int) -> String {
        learned[type] ?? Self.defaults[type] ?? "Conflict type \(type)"
    }

    func family(_ type: Int) -> ConflictFamily {
        Self.family(ofName: name(type))
    }

    /// "New conflict: Trade War", "New alliance: Trade Alliance", "New alliance" (not "New alliance: Alliance").
    static func headline(_ kind: String, started: Bool) -> String {
        let alliance = family(ofName: kind) == .alliance
        let lead = alliance ? (started ? "New alliance" : "Alliance over") : (started ? "New conflict" : "Conflict over")
        return kind == "Alliance" ? lead : "\(lead): \(kind)"
    }

    static func family(ofName name: String) -> ConflictFamily {
        let n = name.lowercased()
        if n.contains("alliance") || n.contains("accord") { return .alliance }
        if n.contains("trade") || n.contains("embargo") { return .trade }
        if n.contains("spy") || n.contains("assassin") || n.contains("feud") { return .covert }
        if n.contains("war") { return .war }
        return .unknown
    }

    /// When a conflict starts the game logs "<A> and <B> have begun a <Kind> Conflict." on its start day. Matching such
    /// lines to the conflicts in the save (same two factions, same start day) tells us the name the game uses for each
    /// row's number. Works on new lines and on the save's older history alike. Returns true when something was learned.
    @discardableResult
    mutating func learn(from lines: [LogLine], conflicts: [Conflict], names: Names) -> Bool {
        var changed = false
        for c in conflicts {
            // Two conflicts between the same pair starting the same day would be ambiguous: skip them.
            let twins = conflicts.filter {
                Set([$0.factionA, $0.factionB]) == Set([c.factionA, c.factionB]) && $0.turnStarted == c.turnStarted
            }
            guard twins.count == 1 else { continue }
            for line in lines where line.turn == c.turnStarted {
                guard let kind = Self.startedKind(in: line.text, a: c.factionA, b: c.factionB, names: names) else {
                    continue
                }
                if learned[c.type] != kind {
                    learned[c.type] = kind
                    changed = true
                }
            }
        }
        return changed
    }

    /// The kind named in a "<A> and <B> have begun a <Kind> Conflict." line about factions `a` and `b`, in either
    /// order, whether the line uses their full names or short ones ("Steel Song" for "Steel Song Clan").
    static func startedKind(in text: String, a: Int, b: Int, names: Names) -> String? {
        guard let marker = text.range(of: " have begun a") else { return nil }
        let pair = text[..<marker.lowerBound]
        var rest = text[marker.upperBound...]
        if rest.hasPrefix("n ") {
            rest = rest.dropFirst(2)
        } else if rest.hasPrefix(" ") {
            rest = rest.dropFirst(1)
        } else {
            return nil
        }
        guard let end = rest.range(of: " Conflict") else { return nil }
        let kind = rest[..<end.lowerBound].trimmingCharacters(in: .whitespaces)
        guard !kind.isEmpty else { return nil }
        // Names could contain " and ", so try every split.
        var from = pair.startIndex
        while let and = pair.range(of: " and ", range: from..<pair.endIndex) {
            let x = String(pair[..<and.lowerBound])
            let y = String(pair[and.upperBound...])
            if (names.isFaction(x, a) && names.isFaction(y, b)) || (names.isFaction(x, b) && names.isFaction(y, a)) {
                return kind
            }
            from = and.upperBound
        }
        return nil
    }

    /// The first log line about this conflict: it names both factions and mentions a conflict or an alliance. Used to
    /// show the game's own words in the toast.
    static func gameLogLine(for c: Conflict, in lines: [LogLine], names: Names) -> String? {
        lines.first { line in
            names.mentions(line.text, faction: c.factionA) && names.mentions(line.text, faction: c.factionB)
                && (line.text.contains("Conflict") || line.text.contains("conflict") || line.text.contains("Alliance"))
        }?.text
    }
}

extension Names {
    /// Words the game sometimes leaves off a faction's name in its log ("Steel Song" for "Steel Song Clan").
    private static let titleWords: Set<String> = ["Clan", "House", "Syndicate", "Order", "Collective"]

    /// The ways the game writes a faction's name, longest first: the full name, its title word moved to the other
    /// end ("Clan Moklumnue" for "Moklumnue Clan"), the game's short name ("Steel Song", "Coalition"), and the name
    /// without its title word.
    func variants(_ id: Int) -> [String] {
        let full = faction(id)
        var out = [full]
        func add(_ s: String) {
            if s.count >= 4, !out.contains(s) { out.append(s) }
        }
        var words = full.split(separator: " ").map(String.init)
        if words.count > 1, let last = words.last, Self.titleWords.contains(last) {
            words.removeLast()
            add(([last] + words).joined(separator: " "))
        } else if words.count > 1, let first = words.first, Self.titleWords.contains(first) {
            words.removeFirst()
            add((words + [first]).joined(separator: " "))
        }
        if let short = GameNames.factionShortByName[full] { add(short) }
        add(words.joined(separator: " "))
        // Longest first (so the longest match wins); ties keep the order above.
        return out.enumerated().sorted { ($0.element.count, -$0.offset) > ($1.element.count, -$1.offset) }.map(\.element)
    }

    /// The short name the game uses ("Steel Song", "Indie"), or the name without its title word, or the full name.
    func short(_ id: Int) -> String {
        let full = faction(id)
        if let s = GameNames.factionShortByName[full] { return s }
        let words = full.split(separator: " ").map(String.init)
        if words.count > 1, let last = words.last, Self.titleWords.contains(last) { return words.dropLast().joined(separator: " ") }
        if words.count > 1, let first = words.first, Self.titleWords.contains(first) { return words.dropFirst().joined(separator: " ") }
        return full
    }

    /// Whether `phrase` is this faction's name, full or short.
    func isFaction(_ phrase: String, _ id: Int) -> Bool {
        variants(id).contains(phrase.trimmingCharacters(in: .whitespaces))
    }

    /// Whether `text` names this faction, full or short.
    func mentions(_ text: String, faction id: Int) -> Bool {
        variants(id).contains { text.contains($0) }
    }
}
