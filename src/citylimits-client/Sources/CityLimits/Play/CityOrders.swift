import CityLimitsCore

/// Where everything the player does to a city goes, so a window needn't know whether the city is
/// on this computer alone. Played here, the city does it at once. In a region, the host is asked,
/// and the answer comes a moment later, once the player's copy of the city has done it too.
@MainActor
final class CityOrders {
    /// What came of an order, or nil when it was never carried out, which whoever took it says.
    typealias Answer = (CommandResult?) -> Void

    let city: CitySimulation
    /// Whether the city can be changed at all. One that's only visited can't, so nothing offers to.
    let canBeGiven: Bool
    private let carryOut: (CityCommand, @escaping Answer) -> Void

    /// Orders the city carries out at once.
    convenience init(city: CitySimulation) {
        self.init(city: city) { command, answer in answer(city.perform(command)) }
    }

    /// Orders that `carryOut` takes somewhere else, and answers when it hears back.
    init(city: CitySimulation, carryOut: @escaping (CityCommand, @escaping Answer) -> Void) {
        (self.city, self.carryOut, canBeGiven) = (city, carryOut, true)
    }

    /// None at all, for a city the player only looks at.
    init(visiting city: CitySimulation) {
        (self.city, carryOut, canBeGiven) = (city, { _, answer in answer(nil) }, false)
    }

    func give(_ command: CityCommand, then answer: @escaping Answer = { _ in }) { carryOut(command, answer) }
}
