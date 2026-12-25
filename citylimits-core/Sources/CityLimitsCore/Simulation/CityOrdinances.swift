/// What the city's ordinances news is about.
public enum OrdinanceNewsKind: Hashable, Sendable {
    case enacted
    case repealed
    /// Its level changed while it's in force, to the one of this name.
    case moved(to: String)
}

public struct OrdinanceNews: Hashable, Sendable {
    public var ordinance: OrdinanceSpec
    public var kind: OrdinanceNewsKind
}

/// A level the mayor can pick for an ordinance, with the money and effects it would have.
public struct OrdinanceChoice: Hashable, Sendable {
    public var id: String
    public var name: String
    public var money: Int
    public var effects: [OrdinanceEffect: Int]
    /// Whether the ordinance is at it.
    public var isPicked: Bool
}

/// Which ordinances are in force, and what they add up to.
public final class CityOrdinances {
    /// A city asks for ordinances once it has this many people.
    public static let petitionPopulation = 2000

    /// The ordinances, in the order the player is shown them, each with the money and effects of the
    /// level it's at.
    public private(set) var all: [OrdinanceSpec]
    // The same as the definitions have them, at their first levels.
    private let defined: [OrdinanceSpec]
    var enactedFlags: [Bool]
    private var effects: [OrdinanceEffect: Int] = [:]

    public init(definitions: CityDefinitions) {
        defined = definitions.ordinances
        all = defined
        enactedFlags = Array(repeating: false, count: all.count)
    }

    /// The ids of ordinances a saved city had in force that its definitions don't have, as when the
    /// mod that added one isn't installed. They do nothing, and are saved again, so they're back in
    /// force when the mod is.
    public internal(set) var missing: [String] = []

    /// The level the mayor picked for an ordinance, by both ids, for those not at their first. It's
    /// kept while the ordinance is off. One the definitions don't have, as when its mod isn't
    /// installed, is saved again, and the ordinance is at its first level meanwhile.
    var pickedLevels: [String: String] = [:]

    /// The level an ordinance is at, or nil for its first.
    public func level(of id: String) -> OrdinanceLevel? {
        guard let index = index(of: id), let picked = pickedLevels[id] else { return nil }
        return all[index].levels?.others.first { $0.id == picked }
    }

    /// The levels to pick from for an ordinance, its first at the start, or none for one that's only
    /// on or off.
    public func choices(for id: String) -> [OrdinanceChoice] {
        guard let index = index(of: id), let levels = defined[index].levels else { return [] }
        let picked = level(of: id)?.id ?? SpecFormat.baseLevelID
        return ([(SpecFormat.baseLevelID, levels.base)] + levels.others.map { ($0.id, $0.name) }).map { id, name in
            let spec = defined[index].at(level: id)
            return OrdinanceChoice(id: id, name: name, money: spec.money, effects: spec.effects, isPicked: id == picked)
        }
    }

    /// The ids of the ordinances here whose picked levels aren't.
    var withoutTheirLevels: [String] { all.map(\.id).filter { pickedLevels[$0] != nil && level(of: $0) == nil } }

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

    /// Picks an ordinance's level, in force or not, with `SpecFormat.baseLevelID` for its first.
    /// Returns false when it was already picked, or isn't one.
    func setLevel(of id: String, to level: String) -> Bool {
        guard let index = index(of: id) else { return false }
        let picked = level == SpecFormat.baseLevelID ? nil : level
        guard picked != pickedLevels[id], picked == nil || all[index].levels?.others.contains(where: { $0.id == picked }) == true else { return false }
        pickedLevels[id] = picked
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

    /// Forgets everything about ordinances the definitions don't have, and petitions turned down.
    func forget(_ ids: Set<String>) {
        missing.removeAll(where: ids.contains)
        turnedDown.removeAll(where: ids.contains)
        for id in ids { pickedLevels[id] = nil }
    }

    private func index(of id: String) -> Int? { all.firstIndex { $0.id == id } }

    // Call it after changing what's in force or a level.
    func sum() {
        all = defined.map { $0.at(level: pickedLevels[$0.id]) }
        effects.removeAll()
        for index in all.indices where enactedFlags[index] {
            for (effect, amount) in all[index].effects { effects[effect, default: 0] += amount }
        }
    }
}
