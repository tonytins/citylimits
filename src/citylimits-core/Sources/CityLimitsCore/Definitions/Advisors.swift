/// What an advisor can look after. Each has one advisor at a time, who has its topics and is asked about
/// petitions that change it.
public enum AdvisorDepartment: String, CaseIterable, Sendable {
    case finance
    case utilities
    case transportation
    case fire
    /// Who wants to live or open a shop in the city.
    case community
    /// Industry, land value, and the mayor's rating.
    case planning
    case environment
    case police
    /// The game has nothing on these two. They're for mods' public services.
    case health
    case education
}

extension OrdinanceEffect {
    /// Who looks after what it changes.
    public var department: AdvisorDepartment {
        switch self {
        case .residentialDemand, .commercialDemand: .community
        case .industrialDemand: .planning
        case .crime: .police
        case .industrialPollution: .environment
        case .fires: .fire
        case .powerCapacity: .utilities
        case .traffic: .transportation
        }
    }
}

/// Someone who advises the mayor. Mods can change the game's and add their own.
public struct AdvisorSpec: Hashable, Sendable {
    /// Their job rather than their name for the game's own, so one can be renamed or replaced.
    public var id: String
    public var name: String
    /// What they do and how they introduce themselves, in a mod's words, or nil for the game's own.
    public var role: String?
    public var introduction: String?
    /// The path of a mod's portrait of them, or nil for the game's own.
    public var portrait: String?
    /// What they think of ordinances, in a mod's words, one to an ordinance.
    public var opinions: [Opinion] = []
    /// What they say now and then in place of their introduction, in a mod's words, besides the game's own.
    public var asides: [Aside] = []
    /// What they look after.
    public var departments: Set<AdvisorDepartment> = []

    /// The game's advisors went by their first names before 0.9.926, and regions and mods from then
    /// still say so.
    private static let formerIDs = ["kit": "finance", "ciara": "planning", "zack": "transport"]

    /// The id an advisor goes by now, for one that may be from before.
    static func currentID(_ id: String) -> String { formerIDs[id] ?? id }

    public struct Opinion: Hashable, Sendable {
        /// The ordinance's id, or nil for any they have no other words on.
        public var ordinance: String?
        public var words: String

        public init(ordinance: String?, words: String) { (self.ordinance, self.words) = (ordinance, words) }
    }

    /// Something said in passing, which has an id so a mod can reword one and leave the rest.
    public struct Aside: Hashable, Sendable {
        public var id: String
        public var words: String

        public init(id: String, words: String) { (self.id, self.words) = (id, words) }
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
    /// The id of the advisor whose it is: whoever has its department, when it has one.
    public var advisor: String
    public var department: AdvisorDepartment?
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

extension CitySimulation {
    /// How a condition is told of, in a number: how it stands, or, for a brownout, how many
    /// buildings have no power.
    public func figure(for condition: CityCondition) -> Int {
        standing(on: condition == .brownout ? .unpowered : condition)
    }

    /// How many buildings there are of any of these uses, or in all, or without power. They're counted on the
    /// map, as the city's own counts start over all the time and are too low halfway through one.
    func countBuildings(_ uses: Set<TileUse>) -> Int { countTiles { x, y in map[x, y].isBuildingCenter && uses.contains(map[x, y].use) } }
    func countPowerPlants() -> Int { countTiles { x, y in map[x, y].isBuildingCenter && definitions.power(of: map[x, y], on: map) != nil } }
    func countBuildings() -> Int { countTiles { x, y in map[x, y].isBuildingCenter } }
    func countUnpowered() -> Int { countTiles(where: isDark) }

    /// How many of the map's tiles are as asked, so ask once in a while and not each frame.
    public func countTiles(where matches: (Int, Int) -> Bool) -> Int {
        var count = 0
        for y in 0..<map.height {
            for x in 0..<map.width where matches(x, y) { count += 1 }
        }
        return count
    }

    // Whether a building without power has its centre here.
    private func isDark(_ x: Int, _ y: Int) -> Bool {
        let state = map[x, y]
        return state.isBuildingCenter && !state.powered && definitions.power(of: state, on: map) == nil
    }
}
