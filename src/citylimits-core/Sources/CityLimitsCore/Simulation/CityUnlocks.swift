/// What a city has to be for something to unlock.
public struct UnlockSpec: Hashable, Sendable {
    public struct Need: Hashable, Sendable {
        public var condition: CityCondition
        public var limit: ConditionLimit

        public init(_ condition: CityCondition, _ limit: ConditionLimit) { (self.condition, self.limit) = (condition, limit) }
    }

    /// All of them have to be met at once.
    public var needs: [Need]
    /// For how many months in a row.
    public var months: Int
    /// What the town's sign says of it, such as `A Year Of Very Little Crime`, or nil for the game's own words.
    public var plate: String?
    /// Whether it's a gift for having earned it: free to place, and one to a city.
    public var isReward: Bool

    public init(needs: [Need], months: Int = 1, plate: String? = nil, isReward: Bool = false) {
        (self.needs, self.months, self.plate, self.isReward) = (needs, max(1, months), plate, isReward)
    }

    /// The people it takes, when that's all it takes, which makes it a milestone of the city's growth.
    public var milestone: Int? {
        guard needs.count == 1, months == 1, needs[0].condition == .population, case .above(let limit) = needs[0].limit else { return nil }
        return Self.goal(above: limit)
    }

    /// More than 4,999 is 5,000 or more, which is how anyone would say it.
    public static func goal(above limit: Int) -> Int { (limit + 1).isMultiple(of: 10) ? limit + 1 : limit }

    /// The name a building of the engine's own is unlocked by, or nil for a use that isn't one.
    public static func name(of use: TileUse) -> String? { BuildAction.allCases.first { $0.use == use && $0.placesBuilding && !$0.namesBuilding }?.fileName }
}

extension BuildStroke {
    /// The name what it places is unlocked by, or nil for a stroke that places no building.
    var unlockName: String? { action.namesBuilding ? type : UnlockSpec.name(of: action.use) }
}

/// What a city has unlocked, and how it's doing on the rest. What's unlocked stays so, whatever becomes of the city.
///
/// Things go by the names the `build` order has for them, such as `Stadium`, and a building by its id. No id has a
/// capital in it, so the two never meet.
struct CityUnlocks: Hashable, Sendable {
    var earned: Set<String> = []
    /// How many months in a row the needs of the rest have been met, for those with any.
    var months: [String: Int] = [:]
}

/// How a city is doing on something it can unlock.
public struct UnlockProgress: Hashable, Sendable {
    public struct Need: Hashable, Sendable {
        public let need: UnlockSpec.Need
        /// How the city stands on it now.
        public let standing: Int
        public var isMet: Bool { need.limit.isMet(by: standing) }

        /// How near it is to being met, from 0 to 1, which only one that's met is.
        public var share: Double {
            if isMet { return 1 }
            let share: Double = switch need.limit {
            case .above(let limit) where limit > 0: Double(standing) / Double(limit)
            case .below(let limit) where standing > 0: Double(limit) / Double(standing)
            default: 0
            }
            return min(max(share, 0), 0.99)
        }
    }

    /// Its name, as the `build` order has it, or a building's id.
    public let name: String
    public let spec: UnlockSpec
    public let isEarned: Bool
    public let needs: [Need]
    /// How many months in a row they've been met.
    public let months: Int

    /// How near it is to being unlocked, from 0 to 1: by the months when it takes several, or else by the need
    /// that's furthest off.
    public var share: Double {
        if isEarned { return 1 }
        return spec.months > 1 ? Double(months) / Double(spec.months) : needs.map(\.share).min() ?? 0
    }
}

extension CitySimulation {
    /// Whether the city may have something, by its name: it has unlocked it, or nothing ever locked it.
    public func isUnlocked(_ name: String) -> Bool { definitions.unlocks[name] == nil || unlocks.earned.contains(name) }

    /// How the city is doing on something, by its name, or nil for what nothing ever locked.
    public func unlockProgress(of name: String) -> UnlockProgress? {
        guard let spec = definitions.unlocks[name] else { return nil }
        return UnlockProgress(
            name: name, spec: spec, isEarned: unlocks.earned.contains(name),
            needs: spec.needs.map { .init(need: $0, standing: standing(on: $0.condition)) }, months: unlocks.months[name] ?? 0)
    }

    /// Looks at what's still locked, once a month.
    func earnUnlocks() {
        var new: [String] = []
        for (name, spec) in definitions.unlocks where !unlocks.earned.contains(name) {
            let isMet = spec.needs.allSatisfy { $0.limit.isMet(by: standing(on: $0.condition)) }
            let months = isMet ? unlocks.months[name, default: 0] + 1 : 0
            unlocks.months[name] = months == 0 ? nil : months
            if months >= spec.months {
                earn(name)
                new.append(name)
            } else if stands(name) {
                earn(name)
            }
        }
        if !new.isEmpty { onEvent?(.unlocked(definitions.unlockNames.filter(new.contains))) }
    }

    /// Unlocks something now, for trying things out, and says whether it was locked.
    func unlock(_ name: String) -> Bool {
        guard !isUnlocked(name) else { return false }
        earn(name)
        onEvent?(.unlocked([name]))
        return true
    }

    /// Unlocks what already stands, as a city is opened: it may have been built before anything locked it, and
    /// the mayor could bulldoze it before the month is out.
    func earnWhatStands() {
        for name in definitions.unlocks.keys where !unlocks.earned.contains(name) && stands(name) { earn(name) }
    }

    private func earn(_ name: String) {
        unlocks.earned.insert(name)
        unlocks.months[name] = nil
    }

    /// Whether the city has one standing, by its name. It looks over the map, so ask of a few and not of them all.
    public func stands(_ name: String) -> Bool {
        if let use = BuildAction.allCases.first(where: { UnlockSpec.name(of: $0.use) == name })?.use {
            return anyTile { map[$0, $1].isBuildingCenter && map[$0, $1].use == use }
        }
        guard let index = map.typeIDs.firstIndex(of: name) else { return false }
        return anyTile { map[$0, $1].type == index + 1 }
    }

    private func anyTile(where matches: (Int, Int) -> Bool) -> Bool {
        for y in 0..<map.height {
            for x in 0..<map.width where matches(x, y) { return true }
        }
        return false
    }
}

extension CityDefinitions {
    /// Whether something, by its name, is a gift once it's earned: free, and one to a city.
    public func isReward(_ name: String) -> Bool { unlocks[name]?.isReward == true }

    /// Whether a building is one the player can pick up: one with a price, or a reward. The rest only come with a deal.
    public func isForSale(_ building: BuildingSpec) -> Bool { building.price != nil || isReward(building.id) }

    /// The names of everything that has to be unlocked: the milestones of a city's growth first, by the people they
    /// take, and then the rest, by name.
    public var unlockNames: [String] {
        unlocks.sorted { ($0.value.milestone ?? .max, $0.key) < ($1.value.milestone ?? .max, $1.key) }.map(\.key)
    }
}
