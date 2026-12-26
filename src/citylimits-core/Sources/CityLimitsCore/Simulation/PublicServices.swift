extension CitySimulation {
    /// The share of the city's residents a public service reaches, in percent.
    public func cover(of service: String) -> Int { cover(of: .publicService(service)) }

    /// How strongly a public service covers a tile, as a fire station's cover is counted, or 0 where who lives
    /// there is out of its reach. Its funding counts for the strength, and not for how far it reaches.
    public func coverStrength(of service: String, _ x: Int, _ y: Int) -> Int {
        let size = ServiceCoverage.blockSize
        guard map.contains(x, y), let grid = reach.grid(of: .publicService(service), at: tickCount) else { return 0 }
        let strength = grid[(y / size) * reach.width + x / size]
        return strength >= CityReach.reachesFrom ? strength * budget.effect(ofPublicService: service) / CityBudget.fullServiceEffect : 0
    }

    /// The public services the city is big enough for its residents to expect.
    var expectedServices: [PublicServiceSpec] {
        definitions.publicServices.filter { service in service.expectedFrom.map { census.cityPopulation >= $0 } ?? false }
    }

    /// The public service residents mind being without the most, when they mind it more than how
    /// the roads, fire, and police are kept up. Nil when it's those, or nothing.
    public var mostMissedService: PublicServiceSpec? {
        let missed = expectedServices.map { (service: $0, points: missedPoints(for: $0)) }
        guard let worst = missed.min(by: { $0.points < $1.points }), worst.points < min(0, stationPoints) else { return nil }
        return worst.service
    }

    /// What residents hold against the mayor for a service they expect and don't have, at most 0.
    func missedPoints(for service: PublicServiceSpec) -> Int { RatingScale.publicService.points(for: cover(of: service.id)) }
}
