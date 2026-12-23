/// Someone who advises the mayor. Mods can change the game's and add their own.
public struct AdvisorSpec: Hashable, Sendable {
    public var id: String
    public var name: String
    /// What they do and how they introduce themselves, in a mod's words, or nil for the game's own.
    public var role: String?
    public var introduction: String?
    /// The path of a mod's portrait of them, or nil for the game's own.
    public var portrait: String?
    /// What they think of ordinances, in a mod's words, one to an ordinance.
    public var opinions: [Opinion] = []

    public struct Opinion: Hashable, Sendable {
        /// The ordinance's id, or nil for any they have no other words on.
        public var ordinance: String?
        public var words: String

        public init(ordinance: String?, words: String) { (self.ordinance, self.words) = (ordinance, words) }
    }
}

/// Someone who brings the mayor petitions: the residents' over one issue, or a deal. Mods can
/// change the game's and add their own.
public struct PetitionerSpec: Hashable, Sendable {
    public var id: String
    public var name: String
    /// The condition whose petitions they bring, or nil for someone who only brings the deals that name them.
    public var issue: CityCondition?
    /// Who they speak for, in a mod's words, or nil for the game's own, if it has any.
    public var group: String?
    /// What they say when they ask, in a mod's words, or nil for the game's own.
    public var plea: String?
    /// What they say when the mayor agrees, and when they're turned down, likewise.
    public var thanks: String?
    public var grumble: String?
    /// The path of a mod's portrait of them, or nil for none.
    public var portrait: String?
}

/// Something in the city an advisor has a word to say about, and when. A mod can add one, or hand
/// one the game has to another advisor.
public struct AdvisorTopic: Hashable, Sendable {
    public var id: String
    /// The id of the advisor whose it is.
    public var advisor: String
    public var condition: CityCondition
    public var limit: ConditionLimit = .isSo
    /// The fewest people a city has before it's worth a word, as a village with no crime isn't.
    public var people = 0
    /// What's said of it in a mod's words, or nil for the game's own.
    public var words: Words?

    public struct Words: Hashable, Sendable {
        public var headline: String
        public var advice: String

        public init(headline: String, advice: String) { (self.headline, self.advice) = (headline, advice) }
    }

    /// Whether the city is as the topic says. One with nobody in it has nobody to speak up for.
    public func holds(in city: CitySimulation) -> Bool {
        let population = city.census.cityPopulation
        return population > 0 && population >= people && limit.isMet(by: city.standing(on: condition))
    }
}

/// Which topics are worth the advisors' raising, and when. It goes by the player's time, so nobody
/// is hurried at the fastest speed, and only reads the city, so whoever keeps one changes nothing
/// in it.
public struct AdvisorDesk: Sendable {
    /// How long a topic has to hold before it's raised, so a passing trouble isn't.
    public static let secondsBeforeRaising = 30.0
    /// How long before the same topic is raised again: a year at normal speed.
    public static let topicRest = 192.0
    /// How long after one topic another is raised, so a city with many doesn't hear them all at once.
    public static let secondsBetween = 20.0
    // How often the city is looked over.
    private static let secondsBetweenLooks = 1.0

    private let topics: [AdvisorTopic]
    // Since when each topic has held without a break, and when it was last raised, by its id.
    private var since: [String: Double] = [:]
    private var raised: [String: Double] = [:]
    private var lastRaised: Double?
    private var now: Double?

    public init(topics: [AdvisorTopic]) { self.topics = topics }

    /// Looks over the city, `seconds` into the player's time, and gives the topic to raise now, if
    /// one is due: the one that's held the longest.
    public mutating func lookOver(_ city: CitySimulation, at seconds: Double) -> AdvisorTopic? {
        if let now, seconds - now < Self.secondsBetweenLooks { return nil }
        now = seconds
        for topic in topics { since[topic.id] = topic.holds(in: city) ? since[topic.id] ?? seconds : nil }
        if let lastRaised, seconds - lastRaised < Self.secondsBetween { return nil }
        let due = topics.filter { topic in
            hasLasted(topic) && raised[topic.id].map { seconds - $0 >= Self.topicRest && $0 < since[topic.id] ?? 0 } ?? true
        }
        guard let topic = due.min(by: { since[$0.id] ?? 0 < since[$1.id] ?? 0 }) else { return nil }
        raised[topic.id] = seconds
        lastRaised = seconds
        return topic
    }

    /// What the advisors have to say of the city as it stands, raised already or not.
    public func standing(in city: CitySimulation) -> [AdvisorTopic] {
        topics.filter { hasLasted($0) && $0.holds(in: city) }
    }

    private func hasLasted(_ topic: AdvisorTopic) -> Bool {
        guard let now, let start = since[topic.id] else { return false }
        return now - start >= Self.secondsBeforeRaising
    }
}

/// A square of tiles, from its top-left corner.
public struct CityPlace: Hashable, Sendable {
    public var x: Int
    public var y: Int
    public var size: Int
}

extension CitySimulation {
    /// How a condition is told of, in a number: how it stands, or, for a brownout, how many
    /// buildings have no power.
    public func figure(for condition: CityCondition) -> Int {
        standing(on: condition == .brownout ? .unpowered : condition)
    }

    /// How many buildings there are of any of these uses, or without power. They're counted on the
    /// map, as the city's own counts start over all the time and are too low halfway through one.
    func countBuildings(_ uses: Set<TileUse>) -> Int { countTiles { x, y in map[x, y].isBuildingCenter && uses.contains(map[x, y].use) } }
    func countUnpowered() -> Int { countTiles(where: isDark) }

    private func countTiles(where matches: (Int, Int) -> Bool) -> Int {
        var count = 0
        for y in 0..<map.height {
            for x in 0..<map.width where matches(x, y) { count += 1 }
        }
        return count
    }

    /// Where a condition is at its worst, or nil for one that's about the whole city.
    public func worstPlace(for condition: CityCondition) -> CityPlace? {
        switch condition {
        case .brownout, .unpowered:
            // A building of 4 by 4 has its centre a tile in from its corner, as one of 3 by 3 does.
            firstTile(where: isDark).map { CityPlace(x: $0.x - 1, y: $0.y - 1, size: map[$0.x, $0.y].use.footprint) }
        case .crime: worst(maps.crime, wide: maps.halfWidth)
        case .pollution: worst(maps.pollution, wide: maps.halfWidth)
        case .traffic: worst(traffic.blocks, wide: traffic.blocksWide)
        case .fires: firstTile(where: hazards.isBurning).map { CityPlace(x: $0.x, y: $0.y, size: 1) }
        case .budgetTrouble, .residentialDemand, .commercialDemand, .industrialDemand, .taxRate, .population, .roadFunding, .fireFunding,
            .policeFunding, .funds, .month, .powerPlants, .nuclearPlants, .fireStations, .policeStations:
            nil
        }
    }

    // Crime, pollution, and traffic are kept in blocks of 2 by 2 tiles.
    private func worst(_ blocks: [Int], wide: Int) -> CityPlace? {
        guard let most = blocks.max(), most > 0, let block = blocks.firstIndex(of: most) else { return nil }
        return CityPlace(x: block % wide * 2, y: block / wide * 2, size: 2)
    }

    // Whether a building without power has its centre here.
    private func isDark(_ x: Int, _ y: Int) -> Bool {
        let state = map[x, y]
        return state.isBuildingCenter && !state.powered && !state.use.isPowerPlant
    }

    private func firstTile(where matches: (Int, Int) -> Bool) -> (x: Int, y: Int)? {
        for y in 0..<map.height {
            for x in 0..<map.width where matches(x, y) { return (x, y) }
        }
        return nil
    }
}
