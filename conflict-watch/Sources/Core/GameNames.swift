import Foundation

/// Names and descriptive words as the game itself shows them, by the numbers the save stores.
enum GameNames {
    static let zoneTypes: [Int: String] = [
        1: "Population", 2: "Farming", 3: "Mining", 4: "Refinery", 5: "Industrial", 6: "High Tech Industrial",
        7: "Luxury Population", 8: "Tradeway", 9: "Wilderness", 10: "Orbital Station",
    ]

    static let zoneRumors: [Int: String] = [
        1: "Shortage", 2: "Surplus", 3: "Embargo", 4: "Tariffs", 5: "Starport Closed", 6: "Trade Suspended",
        7: "Civil Unrest", 8: "Mercenaries", 9: "Starport Boom", 10: "Resource Rush", 11: "Treasure Hunters",
        12: "Surface Storm", 13: "Discovery", 14: "Xeno Infestation", 15: "First Infections", 16: "Crimson Pox Outbreak",
        17: "Medical Shortage", 18: "Spice Festival", 19: "Academy Graduation", 20: "Anti-Coalition Riots",
        21: "UDF Recruitment Drive", 22: "Jyeeta Brood", 23: "Razed",
    ]

    static let planetRumors: [Int: String] = [
        1: "Trade Blockade", 2: "Meteor Storm", 3: "Pirates", 4: "Xeno Spores", 5: "Quarantined", 6: "Ion Storm",
        7: "Plague Blockade", 8: "Derelict Space Hive", 9: "Abandoned Medical Station", 10: "Abandoned Military Orbital",
        11: "Orbital Disaster", 12: "Orbital Construction", 13: "Jyeeta Spores",
    ]

    static let quadrantRumors: [Int: String] = [
        1: "Pirate Fleet", 2: "Heavy Patrols", 3: "Xeno Fleet", 4: "Merchant Fleet", 5: "Artifact Find",
        6: "Radiation Storm", 7: "Veyfleet Returns", 8: "Jyeeta Brood Awakening", 9: "Jyeeta Sightings",
    ]

    static let planetTypes: [Int: String] = [
        1: "Ice World", 2: "Desert World", 3: "Desert World", 4: "Garden World", 5: "Garden World", 6: "Oceanic World",
        7: "Oceanic World", 8: "Jungle World", 9: "Jungle World", 10: "Radiation World", 11: "Radiation World",
        12: "Molten World",
    ]

    static let planetSizes = ["", "Tiny", "Small", "Standard", "Large", "Huge"]
    static let atmospheres = ["", "Hard Vacuum", "Vacuum", "Thin", "Very Thin", "Standard", "Standard", "Dense",
                              "Very Dense", "Ultra Dense", "Extreme"]
    static let planetDangers = ["Very Safe", "Safe", "Harmless", "Benign", "Normal", "Tainted", "Hazardous", "Toxic",
                                "Corrosive", "Deadly", "Insidious"]

    /// The short names the game uses in labels and in its log ("Indie Population", "Steel Song"), by full name, so a
    /// map with other factions doesn't get these.
    static let factionShortByName: [String: String] = [
        "Independents": "Indie", "De Valtos Syndicate": "De Valtos", "Cadar Syndicate": "Cadar",
        "Syndicate Rychart": "Rychart", "House Thulun": "Thulun", "Clan Javat": "Javat", "Steel Song Clan": "Steel Song",
        "Moklumnue Clan": "Moklumnue", "Clan Alta Mesa": "Alta Mesa", "Clan Zenrin": "Zenrin", "Templar Order": "Templar",
        "Hunna Collective": "Hunna", "Council of Factions": "Coalition",
    ]

    static func word(_ list: [String], _ i: Int) -> String? {
        guard i >= 0, !list.isEmpty else { return nil }
        let w = list[min(i, list.count - 1)]
        return w.isEmpty ? nil : w
    }
}

/// One of a zone's ratings.
enum Rating: String, CaseIterable {
    case economy, starport, population, spice, law, military, government
    case explore, richness, gather, cache, danger

    var column: String {
        switch self {
        case .economy: return "econRating"
        case .starport: return "starportRating"
        case .population: return "populationRating"
        case .spice: return "spiceRating"
        case .law: return "lawType"
        case .military: return "militaryRating"
        case .government: return "govRating"
        case .explore: return "explorerRating"
        case .richness: return "richnessRating"
        case .gather: return "gatherRating"
        case .cache: return "cacheRating"
        case .danger: return "dangerRating"
        }
    }

    var label: String {
        switch self {
        case .economy: return "Economy"
        case .starport: return "Starport"
        case .population: return "Population"
        case .spice: return "Spice"
        case .law: return "Trade Law"
        case .military: return "Military"
        case .government: return "Government"
        case .explore: return "Explore"
        case .richness: return "Richness"
        case .gather: return "Gather"
        case .cache: return "Cache"
        case .danger: return "Danger"
        }
    }

    enum Tone {
        /// More is better for a captain (trade, services, loot).
        case higherIsBetter
        /// More is worse (danger).
        case higherIsWorse
        /// Neither: it depends on how you play (law, military, government).
        case neutral
    }

    var tone: Tone {
        switch self {
        case .danger: return .higherIsWorse
        case .law, .military, .government: return .neutral
        default: return .higherIsBetter
        }
    }

    /// The game's own word for a value of this rating.
    func word(_ v: Int) -> String? {
        GameNames.word(Self.words[self] ?? [], v)
    }

    private static let words: [Rating: [String]] = [
        .population: ["Uninhabited", "Frontier Camp", "Camp", "Small Settlement", "Settlement", "Outpost", "Large Outpost",
                      "Small City", "Large City", "Dense Urban", "Massive Urban"],
        .economy: ["None", "Awful", "Poor", "Below Average", "Average", "Above Average", "Strong", "Very Strong", "Superior",
                   "Outstanding", "Exceptional", "Famous", "Legendary"],
        .government: ["None", "Very Weak", "Weak", "Basic", "Average", "Strong", "Powerful", "Ever Present", "Police State",
                      "Surveillance State", "Totalitarian"],
        .military: ["None", "Very Weak", "Weak", "Basic", "Average", "Standing FDF", "Large FDF", "Powerful FDF",
                    "Massive FDF", "System Wide", "Quadrant Wide"],
        .spice: ["None", "Spice Trader", "Spice Tent", "Spice Tents", "Spice Den", "Spice Dens", "Spice Hall", "Spice Halls",
                 "Spice District", "Spice Districts", "Spice Capital"],
        .starport: ["None", "Primitive", "Frontier", "Poor", "Standard", "Good", "Great", "Excellent", "Superior",
                    "Outstanding", "Legendary"],
        .law: ["None", "Almost None", "Very Low", "Low", "Moderate", "High", "Very High", "Restrictive", "Very Restrictive",
               "Extreme", "Ridiculous"],
        .cache: ["Stupid", "Foolish", "Unwise", "Dangerous", "Risky", "Typical", "Relatively Safe", "Safe", "Advisable",
                 "Wise", "Clever", "Very Safe", "Extremely Safe", "Legendary"],
        .gather: ["Deadly", "Radioactive", "Toxic", "Poisonous", "Barren", "Filthy", "Typical", "Abundant", "Rich",
                  "Overgrown", "Incredible", "Unbelievable", "Impossible", "Shalun-blessed", "Legendary"],
        .explore: ["Empty", "Boring", "Looted", "Scavenged", "Common", "Average", "Above Average", "Uncommon", "Rich",
                   "Very Rich", "Ultra Rich"],
        .richness: ["Empty", "Barren", "Looted", "Scavenged", "Scattered", "Average", "Dense", "Plentiful", "Rich",
                    "Abundant", "Legendary"],
        .danger: ["Friendly", "Very Safe", "Safe", "Benign", "Calm", "Rugged", "Unforgiving", "Risky", "Hazardous",
                  "Dangerous", "Hostile", "Toxic", "Deadly", "Suicidal", "Legendary", "Radioactive"],
    ]
}
