import Foundation

enum ConflictFamily: String {
    case war, trade, covert, alliance, unknown
}

/// Names for the save's conflictType numbers.
///
/// The defaults list the kinds in the order the game itself lists them. Which number goes with which name hasn't
/// been confirmed against a live save yet, so when the game's own log names a new conflict's kind, that name is
/// learned and wins from then on (see `learn`).
struct ConflictTypes: Equatable {
    static let defaults: [Int: String] = [
        1: "Duel of Assassins",
        2: "Trade Ban",
        3: "Trade War",
        4: "Spy War",
        5: "Solar War",
        6: "Alliance",
        7: "Trade Alliance",
    ]

    var learned: [Int: String] = [:]

    func name(_ type: Int) -> String {
        learned[type] ?? Self.defaults[type] ?? "Conflict type \(type)"
    }

    func family(_ type: Int) -> ConflictFamily {
        Self.family(ofName: name(type))
    }

    static func family(ofName name: String) -> ConflictFamily {
        let n = name.lowercased()
        if n.contains("alliance") || n.contains("accord") { return .alliance }
        if n.contains("trade") || n.contains("embargo") { return .trade }
        if n.contains("spy") || n.contains("assassin") || n.contains("feud") { return .covert }
        if n.contains("war") { return .war }
        return .unknown
    }

    /// When a conflict starts the game logs "<A> and <B> have begun a <Kind> Conflict." Matching that line to the
    /// new row tells us the name the game uses for the row's number. Returns true when something new was learned.
    @discardableResult
    mutating func learn(from lines: [LogLine], newConflicts: [Conflict], names: Names) -> Bool {
        var changed = false
        for c in newConflicts {
            // Two new conflicts between the same pair on the same day would be ambiguous: skip them.
            let samePair = newConflicts.filter {
                Set([$0.factionA, $0.factionB]) == Set([c.factionA, c.factionB])
            }
            guard samePair.count == 1 else { continue }
            for line in lines {
                guard let kind = Self.startedKind(in: line.text, a: names.faction(c.factionA), b: names.faction(c.factionB)) else {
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

    /// The kind named in a "<A> and <B> have begun a <Kind> Conflict." line, in either order of the two names.
    static func startedKind(in text: String, a: String, b: String) -> String? {
        for (x, y) in [(a, b), (b, a)] {
            let prefix = "\(x) and \(y) have begun a"
            guard text.hasPrefix(prefix) else { continue }
            var rest = Substring(text.dropFirst(prefix.count))
            if rest.hasPrefix("n ") {
                rest = rest.dropFirst(2)
            } else if rest.hasPrefix(" ") {
                rest = rest.dropFirst(1)
            } else {
                continue
            }
            guard let end = rest.range(of: " Conflict") else { continue }
            let kind = rest[..<end.lowerBound].trimmingCharacters(in: .whitespaces)
            if !kind.isEmpty { return kind }
        }
        return nil
    }

    /// The first new log line that is about this conflict: it names both factions and mentions a conflict or an
    /// alliance. Used to show the game's own words in the toast.
    static func gameLogLine(for c: Conflict, in lines: [LogLine], names: Names) -> String? {
        let a = names.faction(c.factionA)
        let b = names.faction(c.factionB)
        return lines.first { line in
            line.text.contains(a) && line.text.contains(b)
                && (line.text.contains("Conflict") || line.text.contains("conflict") || line.text.contains("Alliance"))
        }?.text
    }
}
