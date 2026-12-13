import Foundation

/// The player's toast options. Saved as JSON in the app's preferences.
struct Settings: Codable, Equatable {
    enum Position: String, Codable, CaseIterable {
        case topCenter, topRight, topLeft, bottomRight, bottomLeft

        var label: String {
            switch self {
            case .topCenter: return "Top center"
            case .topRight: return "Top right"
            case .topLeft: return "Top left"
            case .bottomRight: return "Bottom right"
            case .bottomLeft: return "Bottom left"
            }
        }

        var isTop: Bool { self == .topCenter || self == .topRight || self == .topLeft }
    }

    enum FactionFilter: String, Codable, CaseIterable {
        /// Every conflict in the galaxy.
        case all
        /// Only conflicts with a faction you hold rank, a permit or an edict with, or are wanted by.
        case withStanding

        var label: String {
            switch self {
            case .all: return "All factions"
            case .withStanding: return "Only factions I have rank, a permit or an edict with, or am wanted by"
            }
        }
    }

    enum Detail: String, Codable, CaseIterable {
        case full, compact

        var label: String { self == .full ? "Full" : "Compact" }
    }

    var muted = false
    /// Seconds a toast stays up; 0 keeps it until clicked.
    var durationSeconds: Double = 12
    var position: Position = .topCenter
    /// A system sound name, or "" for none.
    var sound = "Glass"
    var maxVisible = 3
    var detail: Detail = .full
    var showStarts = true
    var showEnds = true
    var showAlliances = true
    var showExtensions = false
    var filter: FactionFilter = .all
    var includeGameLog = true
    /// Another save folder than the Mods build's, or nil.
    var saveDir: String?
    /// conflictType numbers the game's log has named (see ConflictTypes.learn), as "number": "name".
    var learnedTypes: [String: String] = [:]

    // The companion panel (event log and zone details).
    /// What the log shows (the search text isn't saved).
    var logFilter = LogFilter()
    /// ⌃⌥L opens the window (and, when it's in front, closes it and goes back to the game).
    var hotkeyEnabled = true
    /// Unused since 0.2.1 (the window no longer floats over the game); kept so older preferences still load.
    var followGame = true
    var panelOpacity: Double = 1
    var panelTab = "log"
    var panelOpen = false

    var learnedTypeMap: [Int: String] {
        get { Dictionary(uniqueKeysWithValues: learnedTypes.compactMap { k, v in Int(k).map { ($0, v) } }) }
        set { learnedTypes = Dictionary(uniqueKeysWithValues: newValue.map { (String($0.key), $0.value) }) }
    }

    init() {}

    // Decode field by field, so a preferences file from an older version keeps what it has and defaults the rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        muted = (try? c.decode(Bool.self, forKey: .muted)) ?? d.muted
        durationSeconds = (try? c.decode(Double.self, forKey: .durationSeconds)) ?? d.durationSeconds
        position = (try? c.decode(Position.self, forKey: .position)) ?? d.position
        sound = (try? c.decode(String.self, forKey: .sound)) ?? d.sound
        maxVisible = (try? c.decode(Int.self, forKey: .maxVisible)) ?? d.maxVisible
        detail = (try? c.decode(Detail.self, forKey: .detail)) ?? d.detail
        showStarts = (try? c.decode(Bool.self, forKey: .showStarts)) ?? d.showStarts
        showEnds = (try? c.decode(Bool.self, forKey: .showEnds)) ?? d.showEnds
        showAlliances = (try? c.decode(Bool.self, forKey: .showAlliances)) ?? d.showAlliances
        showExtensions = (try? c.decode(Bool.self, forKey: .showExtensions)) ?? d.showExtensions
        filter = (try? c.decode(FactionFilter.self, forKey: .filter)) ?? d.filter
        includeGameLog = (try? c.decode(Bool.self, forKey: .includeGameLog)) ?? d.includeGameLog
        saveDir = try? c.decodeIfPresent(String.self, forKey: .saveDir)
        learnedTypes = (try? c.decode([String: String].self, forKey: .learnedTypes)) ?? d.learnedTypes
        logFilter = (try? c.decode(LogFilter.self, forKey: .logFilter)) ?? d.logFilter
        hotkeyEnabled = (try? c.decode(Bool.self, forKey: .hotkeyEnabled)) ?? d.hotkeyEnabled
        followGame = (try? c.decode(Bool.self, forKey: .followGame)) ?? d.followGame
        panelOpacity = (try? c.decode(Double.self, forKey: .panelOpacity)) ?? d.panelOpacity
        panelTab = (try? c.decode(String.self, forKey: .panelTab)) ?? d.panelTab
        panelOpen = (try? c.decode(Bool.self, forKey: .panelOpen)) ?? d.panelOpen
    }

    static func load(from defaults: UserDefaults, key: String = "settings") -> Settings {
        guard let data = defaults.data(forKey: key), let s = try? JSONDecoder().decode(Settings.self, from: data) else {
            return Settings()
        }
        return s
    }

    func save(to defaults: UserDefaults, key: String = "settings") {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: key)
        }
    }
}
