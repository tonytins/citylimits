/// How much of the city each public service reaches, worked out from the map when it's asked for. It
/// keeps nothing a save needs: the same city always gives the same answer.
final class PublicServiceCover {
    /// How strong a service's cover has to be at a block for who lives there to be near enough. A
    /// building at a station's strength and reach covers about 16 tiles, and fewer when it's unpowered
    /// or off the road.
    static let reachesFrom = 12

    private let map: TileMap
    private let definitions: CityDefinitions
    private let width: Int
    private let height: Int
    // Who lives near enough to each service at a tick, in percent, until the map changes. Power only
    // changes with a tick.
    private var percents: [String: Int] = [:]
    private var countedAt: Int?

    init(map: TileMap, definitions: CityDefinitions) {
        (self.map, self.definitions) = (map, definitions)
        width = (map.width + ServiceCoverage.blockSize - 1) / ServiceCoverage.blockSize
        height = (map.height + ServiceCoverage.blockSize - 1) / ServiceCoverage.blockSize
        guard !definitions.publicServices.isEmpty else { return }
        map.watch { [weak self] _, _ in self?.countedAt = nil }
    }

    /// The share of the city's residents a service reaches, in percent, or 0 when nobody lives there.
    /// Where its buildings stand decides who could be reached, and `effect`, how well it's funded out
    /// of `CityBudget.fullServiceEffect`, how many of them are. Funding would hardly count if it only
    /// weakened the cover, since most homes near a building are well inside it.
    func percent(of service: String, at tick: Int, effect: Int) -> Int {
        if countedAt != tick {
            count()
            countedAt = tick
        }
        return (percents[service] ?? 0) * effect / CityBudget.fullServiceEffect
    }

    private func count() {
        percents = [:]
        guard !map.typeIDs.isEmpty else { return }
        let (residents, raw) = scan()
        let everyone = residents.reduce(0, +)
        guard everyone > 0 else { return }

        // Each kind of building spreads as far as its own reach, then they add up.
        var cover: [String: [Int]] = [:], scratch = residents
        for building in definitions.buildings {
            guard let provided = building.provides, var grid = raw[building.id] else { continue }
            spreadBlocks(&grid, scratch: &scratch, width: width, height: height, passes: provided.reach)
            let others = cover[provided.service]
            cover[provided.service] = others.map { zip($0, grid).map(+) } ?? grid
        }
        percents = cover.mapValues { grid in
            zip(grid, residents).reduce(0) { $0 + ($1.0 >= Self.reachesFrom ? $1.1 : 0) } * 100 / everyone
        }
    }

    // Who lives in each block, and how strongly each kind of building covers the blocks it stands in.
    private func scan() -> (residents: [Int], raw: [String: [Int]]) {
        let empty = Array(repeating: 0, count: width * height)
        var (residents, raw) = (empty, [String: [Int]]())
        for y in 0..<map.height {
            for x in 0..<map.width {
                let state = map[x, y], block = (y / ServiceCoverage.blockSize) * width + x / ServiceCoverage.blockSize
                if state.isZoneCenter && state.use == .residential {
                    residents[block] += definitions.zone(of: state, on: map).population(on: map, centerX: x, centerY: y)
                } else if let building = definitions.building(of: state, on: map), let provided = building.provides {
                    let strength = ServiceCoverage.strength(fundingEffect: CityBudget.fullServiceEffect, powered: state.powered, served: map.isReached(x, y))
                    raw[building.id, default: empty][block] += strength * provided.strength / ServiceSpec.micropolisStrength
                }
            }
        }
        return (residents, raw)
    }
}

extension TileMap {
    /// Whether a road or rail runs beside the zone or building centred here. Read from the map, as the
    /// road network waits for the city's next tick to take in a new road.
    func isReached(_ x: Int, _ y: Int) -> Bool {
        (-1...1).contains { d in
            [(d, -2), (d, 2), (-2, d), (2, d)].contains { state(atOrDefault: x + $0.0, y + $0.1).carriesTrips }
        }
    }
}

extension CitySimulation {
    /// The share of the city's residents a public service reaches, in percent.
    public func cover(of service: String) -> Int {
        publicServiceCover.percent(of: service, at: tickCount, effect: budget.effect(ofPublicService: service))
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
