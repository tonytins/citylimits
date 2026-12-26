/// Something a mod's script has going in a city, such as a festival: what it does while it lasts, and a line in the
/// budget for what it earns or costs. It's the city's own once it's set, and runs on whether or not the script does,
/// so a replay or a player's copy of a region's city needs only the commands.
public struct ModEffect: Hashable, Sendable {
    /// How many one mod may have going at once.
    public static let mostPerMod = 10
    public static let maxNameLength = 32
    /// How long one may be set for, a hundred years.
    public static let months = 1...1200
    /// The most one may earn or cost in a year, as a building may.
    public static let mostMoney = SpecFormat.maxBuildingMoney

    /// The id of the mod whose it is.
    public var mod: String
    /// What the mod calls it by. Setting another by the same id takes its place.
    public var id: String
    /// What the budget calls it.
    public var name: String
    /// What it earns in a year, or costs below zero, a bit at each count.
    public var money: Int
    /// What it changes, each as an ordinance would.
    public var changes: [OrdinanceEffect: Int]
    /// How many counts it has left, or nil for one that lasts until it's lifted.
    public internal(set) var countsLeft: Int?

    public init(mod: String, id: String, name: String, money: Int = 0, changes: [OrdinanceEffect: Int] = [:], months: Int? = nil) {
        (self.mod, self.id, self.name, self.money, self.changes) = (mod, id, name, money, changes)
        // Only a count that couldn't be one is out of range, so nothing overflows here.
        countsLeft = months.map { Self.months.contains($0) ? $0 * CityCalendar.countsPerMonth : 0 }
    }

    /// The months it has left, the one it's in included, or nil for one that lasts until it's lifted.
    public var monthsLeft: Int? { countsLeft.map { ($0 + CityCalendar.countsPerMonth - 1) / CityCalendar.countsPerMonth } }

    static func isValidName(_ name: String) -> Bool {
        (1...maxNameLength).contains(name.count) && name == name.trimmingWhitespace
            && !name.unicodeScalars.contains { [.control, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) }
    }

    /// What's wrong with it, or nil when a city could have it.
    public var problem: String? {
        guard SpecFormat.isValidId(mod) else { return "'\(mod)' can't name a mod" }
        guard SpecFormat.isValidOrdinanceId(id) else { return "'\(id)' can't name an effect: it needs 1 to 64 letters and digits, starting with a letter" }
        guard Self.isValidName(name) else { return "its name needs 1 to \(Self.maxNameLength) characters, on one line" }
        guard (-Self.mostMoney...Self.mostMoney).contains(money) else { return "its money needs to be from \(-Self.mostMoney) to \(Self.mostMoney)" }
        for (effect, name) in SpecFormat.ordinanceEffects.map({ ($0.value, $0.key) }) {
            let range = SpecFormat.range(of: effect)
            guard changes[effect].map(range.contains) != false else { return "its \(name) needs to be from \(range.lowerBound) to \(range.upperBound)" }
        }
        guard countsLeft.map((1...(Self.months.upperBound * CityCalendar.countsPerMonth)).contains) != false else {
            return "its months need to be from \(Self.months.lowerBound) to \(Self.months.upperBound)"
        }
        return nil
    }
}

extension CitySimulation {
    /// The effects at work, in the order they were set. Those of a mod that isn't installed wait for it, with
    /// the time they had left.
    public var effectsAtWork: [ModEffect] { modEffects.filter { isAtWork($0) } }

    private func isAtWork(_ effect: ModEffect) -> Bool { definitions.mods.contains { $0.id == effect.mod } }

    /// What the ordinances in force and the mods' effects add up to. All the mods' together go no further than one
    /// ordinance may.
    public func effect(_ effect: OrdinanceEffect) -> Int {
        let range = SpecFormat.range(of: effect)
        let mods = effectsAtWork.reduce(0) { $0 + ($1.changes[effect] ?? 0) }
        return ordinances.effect(effect) + min(max(mods, range.lowerBound), range.upperBound)
    }

    /// A value scaled by a percentage effect: 100 with energy conservation's 15 is 115.
    public func scaled(_ effect: OrdinanceEffect, _ value: Int) -> Int { max(0, value * (100 + self.effect(effect)) / 100) }

    /// Sets one going, in place of the one the mod has by that id. Its mod has to be one the city runs on.
    func setEffect(_ effect: ModEffect) -> CommandRefusal? {
        guard effect.problem == nil, isAtWork(effect) else { return .badEffect }
        if let index = modEffects.firstIndex(where: { $0.mod == effect.mod && $0.id == effect.id }) {
            modEffects[index] = effect
        } else {
            guard modEffects.count(where: { $0.mod == effect.mod }) < ModEffect.mostPerMod else { return .tooManyEffects }
            modEffects.append(effect)
        }
        applyEffects()
        return nil
    }

    func liftEffect(_ id: String, of mod: String) -> CommandRefusal? {
        guard let index = modEffects.firstIndex(where: { $0.mod == mod && $0.id == id }) else { return .noEffect }
        modEffects.remove(at: index)
        applyEffects()
        return nil
    }

    /// Takes a count off those at work, once it's been paid for, and lifts the ones that are over.
    func passEffects() {
        var over: [ModEffect] = []
        for index in modEffects.indices where isAtWork(modEffects[index]) {
            guard let left = modEffects[index].countsLeft else { continue }
            modEffects[index].countsLeft = left - 1
            if left <= 1 { over.append(modEffects[index]) }
        }
        guard !over.isEmpty else { return }
        modEffects.removeAll { $0.countsLeft == 0 }
        applyEffects()
        for effect in over { onEvent?(.effectOver(effect)) }
    }
}
