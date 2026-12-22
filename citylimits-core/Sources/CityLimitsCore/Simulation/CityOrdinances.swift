/// What the city's ordinances news is about.
public enum OrdinanceNewsKind: Sendable {
    case enacted
    case repealed
}

public struct OrdinanceNews: Hashable, Sendable {
    public var ordinance: OrdinanceSpec
    public var kind: OrdinanceNewsKind
}

/// Which ordinances are in force, and what they add up to.
public final class CityOrdinances {
    /// A city asks for ordinances once it has this many people.
    public static let petitionPopulation = 2000

    /// The ordinances, in the order the player is shown them.
    public let all: [OrdinanceSpec]
    var enactedFlags: [Bool]
    private var effects: [OrdinanceEffect: Int] = [:]

    public init(definitions: CityDefinitions) {
        all = definitions.ordinances
        enactedFlags = Array(repeating: false, count: all.count)
    }

    /// The ids of ordinances a saved city had in force that its definitions don't have, as when the
    /// mod that added one isn't installed. They do nothing, and are saved again, so they're back in
    /// force when the mod is.
    public internal(set) var missing: [String] = []

    /// The ids of the petitions the mayor turned down, which aren't brought again until the refusal
    /// is over. A tax cut the mayor agreed to rests here as long. One from a mod that isn't installed stays, for when it's back.
    public internal(set) var turnedDown: [String] = []

    /// The ids a save lists as in force.
    var saved: [String] { enacted + missing }

    /// The ids of the ordinances in force, in order.
    public var enacted: [String] { all.indices.filter { enactedFlags[$0] }.map { all[$0].id } }

    public func isEnacted(_ id: String) -> Bool { index(of: id).map { enactedFlags[$0] } ?? false }

    /// What the ordinances in force add up to for one effect.
    public func effect(_ effect: OrdinanceEffect) -> Int { effects[effect] ?? 0 }

    /// A value scaled by a percentage effect: 100 with energy conservation's 15 is 115.
    public func scaled(_ effect: OrdinanceEffect, _ value: Int) -> Int {
        max(0, value * (100 + self.effect(effect)) / 100)
    }

    /// What the ordinances in force earn and cost in a year, for a city of this size.
    public func yearlyMoney(population: Int) -> (income: Int, cost: Int) {
        var (income, cost) = (0, 0)
        for index in all.indices where enactedFlags[index] {
            let money = all[index].yearlyMoney(population: population)
            if money > 0 { income += money } else { cost -= money }
        }
        return (income, cost)
    }

    /// Enacts or repeals an ordinance. Returns false when it was already so, or isn't one.
    @discardableResult
    public func set(_ id: String, enacted: Bool) -> Bool {
        guard let index = index(of: id), enactedFlags[index] != enacted else { return false }
        enactedFlags[index] = enacted
        turnedDown.removeAll { $0 == id }
        sum()
        return true
    }

    /// Turns a petition down, and says whether there was one to turn down.
    func decline(_ id: String) -> Bool {
        guard let index = index(of: id), all[index].petition != nil, !enactedFlags[index] else { return false }
        return quiet(id)
    }

    /// Keeps a petition from being brought until it's allowed, and says whether it wasn't already.
    func quiet(_ id: String) -> Bool {
        guard !turnedDown.contains(id) else { return false }
        turnedDown.append(id)
        return true
    }

    /// Lets residents ask again for what the mayor turned down, and says whether it was.
    func allow(_ id: String) -> Bool {
        guard let index = turnedDown.firstIndex(of: id) else { return false }
        turnedDown.remove(at: index)
        return true
    }

    /// What a city asks for, as SimCity 3000's petitions do: of the ordinances not in force or
    /// turned down whose condition is met, the one with the highest priority, and the first listed of equals.
    /// `standing` tells how the city stands on a condition.
    func mostWanted(population: Int, standing: (CityCondition) -> Int) -> OrdinanceSpec? {
        guard population >= Self.petitionPopulation else { return nil }
        var wanted: (ordinance: OrdinanceSpec, priority: Int)?
        for index in all.indices where !enactedFlags[index] && !turnedDown.contains(all[index].id) {
            guard let petition = all[index].petition, petition.limit.isMet(by: standing(petition.condition)) else { continue }
            if let wanted, wanted.priority >= petition.priority { continue }
            wanted = (all[index], petition.priority)
        }
        return wanted?.ordinance
    }

    private func index(of id: String) -> Int? { all.firstIndex { $0.id == id } }

    func sum() {
        effects.removeAll()
        for index in all.indices where enactedFlags[index] {
            for (effect, amount) in all[index].effects { effects[effect, default: 0] += amount }
        }
    }
}
