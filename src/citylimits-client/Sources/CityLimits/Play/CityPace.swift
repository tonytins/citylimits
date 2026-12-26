import CityLimitsCore

/// What runs a city's clock, and who sets its speed.
@MainActor
protocol CityPace: AnyObject {
    var speed: GameSpeed { get }
    /// The speed play brings back after a pause.
    var resumeSpeed: GameSpeed { get }
    /// Whether the city stands still while a window holds the screen.
    var waitsForWindows: Bool { get }
    /// The player asks for a speed.
    func choose(_ speed: GameSpeed)
    /// Runs the city for a frame's time.
    func run(_ city: CitySimulation, _ elapsed: Float)
    /// The player has had their time to answer a neighbour's offer.
    func withdrawOffer(from city: CitySimulation)
    /// Residents the player turned down have been quiet long enough.
    func allowPetition(_ ordinance: String, in city: CitySimulation)
}

/// The player's own clock, as when playing alone or editing.
@MainActor
final class OwnPace: CityPace {
    private var clock = GameClock()
    private(set) var speed = GameSpeed.paused
    private(set) var resumeSpeed = GameSpeed.normal
    let waitsForWindows = true

    init(speed: GameSpeed) { choose(speed) }

    func choose(_ chosen: GameSpeed) {
        speed = chosen
        if chosen != .paused { resumeSpeed = chosen }
    }

    func run(_ city: CitySimulation, _ elapsed: Float) {
        guard speed != .paused else { return }
        for _ in 0..<clock.advance(Double(elapsed) * speed.multiplier) { city.tick() }
    }

    func withdrawOffer(from city: CitySimulation) { city.perform(.withdrawOffer) }
    func allowPetition(_ ordinance: String, in city: CitySimulation) { city.perform(.allowPetition(ordinance)) }
}
