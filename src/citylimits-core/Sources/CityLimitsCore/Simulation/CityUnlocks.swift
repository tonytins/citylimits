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

    public init(needs: [Need], months: Int = 1) { (self.needs, self.months) = (needs, max(1, months)) }

    /// The name a building of the engine's own is unlocked by, or nil for a use that isn't one.
    static func name(of use: TileUse) -> String? { BuildAction.allCases.first { $0.use == use && $0.placesBuilding && !$0.namesBuilding }?.fileName }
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

extension CitySimulation {
    /// Whether the city may have something, by its name: it has unlocked it, or nothing ever locked it.
    public func isUnlocked(_ name: String) -> Bool { definitions.unlocks[name] == nil || unlocks.earned.contains(name) }

    /// Looks at what's still locked, once a month.
    func earnUnlocks() {
        for (name, spec) in definitions.unlocks where !unlocks.earned.contains(name) {
            let isMet = spec.needs.allSatisfy { $0.limit.isMet(by: standing(on: $0.condition)) }
            let months = isMet ? unlocks.months[name, default: 0] + 1 : 0
            unlocks.months[name] = months == 0 ? nil : months
            if months >= spec.months || stands(name) { earn(name) }
        }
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

    private func stands(_ name: String) -> Bool {
        if let use = BuildAction.allCases.first(where: { UnlockSpec.name(of: $0.use) == name })?.use { return countBuildings([use]) > 0 }
        guard let index = map.typeIDs.firstIndex(of: name) else { return false }
        return countTiles { x, y in map[x, y].type == index + 1 } > 0
    }
}
