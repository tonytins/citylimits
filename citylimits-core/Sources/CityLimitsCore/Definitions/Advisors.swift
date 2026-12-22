/// Someone who advises the mayor. Mods can change the game's and add their own.
public struct AdvisorSpec: Hashable, Sendable {
    public var id: String
    public var name: String
}

/// Something in the city an advisor has a word to say about, and when. A mod can add one, or hand
/// one the game has to another advisor.
public struct AdvisorTopic: Hashable, Sendable {
    public var id: String
    /// The id of the advisor whose it is.
    public var advisor: String
    public var condition: CityCondition
    public var limit: ConditionLimit = .isSo
}

/// Which topics are worth the advisors' raising. It only reads the city, so whoever keeps one
/// changes nothing in it.
public struct AdvisorDesk: Sendable {
    /// How long a topic has to hold before it's raised, so a passing trouble isn't.
    public static let monthsBeforeRaising = 3

    // How many months in a row each topic has held, by its id.
    private var months: [String: Int] = [:]

    public init() {}

    /// Looks over the city, once a month, and gives the topics to raise now: those that have held
    /// long enough. One is raised once, and again only after it has stopped holding. A city with
    /// nobody in it has none.
    public mutating func lookOver(_ city: CitySimulation) -> [AdvisorTopic] {
        guard city.census.cityPopulation > 0 else {
            months.removeAll()
            return []
        }
        return city.definitions.advisorTopics.filter { topic in
            guard topic.limit.isMet(by: city.standing(on: topic.condition)) else {
                months[topic.id] = nil
                return false
            }
            months[topic.id, default: 0] += 1
            return months[topic.id] == Self.monthsBeforeRaising
        }
    }
}
