/// How much of the city each public service reaches, worked out from the map when it's asked for. It
/// keeps nothing a save needs: the same city always gives the same answer.
final class PublicServiceCover {
    /// How strong a service's cover has to be at a block for who lives there to be near enough. A
    /// building at a station's strength and reach covers about 16 tiles, and fewer when it's unpowered
    /// or off the road.
    static let reachesFrom = 12

    // What the map gives, as of a tick.
    private struct Count {
        var residents: [Int]
        var everyone = 0
        // How strongly each kind of building covers the blocks it stands in, before that spreads.
        var raw: [String: [Int]]
        // How strongly each service covers each block at full funding, and who lives near enough, in percent.
        var cover: [String: [Int]] = [:]
        var percents: [String: Int] = [:]
    }

    private let map: TileMap
    private let definitions: CityDefinitions
    let width: Int
    private let height: Int
    // The last count, until the map changes. Power only changes with a tick.
    private var count: Count?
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
        (current(at: tick).percents[service] ?? 0) * effect / CityBudget.fullServiceEffect
    }

    /// How strongly a service covers each block at full funding, a row at a time, or nil when it has no building.
    func grid(of service: String, at tick: Int) -> [Int]? { current(at: tick).cover[service] }

    /// The same with one more building in a block, with power and a road, and the share of residents that would reach.
    func grid(adding building: BuildingSpec, provided: ProvidedService, inBlock block: Int, at tick: Int) -> (cover: [Int], percent: Int) {
        let count = current(at: tick)
        var raw = count.raw
        raw[building.id, default: Array(repeating: 0, count: width * height)][block] += Self.strength(CityBudget.fullServiceEffect, provided)
        let cover = spread(raw, for: provided.service) ?? []
        return (cover, percent(cover, count))
    }

    private func current(at tick: Int) -> Count {
        if let count, countedAt == tick { return count }
        var made = scan()
        made.everyone = made.residents.reduce(0, +)
        for service in definitions.publicServices {
            guard let cover = spread(made.raw, for: service.id) else { continue }
            made.cover[service.id] = cover
            made.percents[service.id] = percent(cover, made)
        }
        (count, countedAt) = (made, tick)
        return made
    }

    // Each kind of building spreads as far as its own reach, then they add up.
    private func spread(_ raw: [String: [Int]], for service: String) -> [Int]? {
        var total: [Int]?, scratch = Array(repeating: 0, count: width * height)
        for building in definitions.buildings {
            guard let provided = building.provides, provided.service == service, var grid = raw[building.id] else { continue }
            spreadBlocks(&grid, scratch: &scratch, width: width, height: height, passes: provided.reach)
            total = total.map { zip($0, grid).map(+) } ?? grid
        }
        return total
    }

    private func percent(_ cover: [Int], _ count: Count) -> Int {
        guard count.everyone > 0 else { return 0 }
        return zip(cover, count.residents).reduce(0) { $0 + ($1.0 >= Self.reachesFrom ? $1.1 : 0) } * 100 / count.everyone
    }

    private static func strength(_ strength: Int, _ provided: ProvidedService) -> Int { strength * provided.strength / ServiceSpec.micropolisStrength }

    // Who lives in each block, and how strongly each kind of building covers the blocks it stands in.
    private func scan() -> Count {
        let empty = Array(repeating: 0, count: width * height)
        var (residents, raw) = (empty, [String: [Int]]())
        guard !definitions.publicServices.isEmpty else { return Count(residents: residents, raw: raw) }
        for y in 0..<map.height {
            for x in 0..<map.width {
                let state = map[x, y], block = (y / ServiceCoverage.blockSize) * width + x / ServiceCoverage.blockSize
                if state.isZoneCenter && state.use == .residential {
                    residents[block] += definitions.zone(of: state, on: map).population(on: map, centerX: x, centerY: y)
                } else if let building = definitions.building(of: state, on: map), let provided = building.provides {
                    let strength = ServiceCoverage.strength(fundingEffect: CityBudget.fullServiceEffect, powered: state.powered, served: map.isReached(x, y))
                    raw[building.id, default: empty][block] += Self.strength(strength, provided)
                }
            }
        }
        return Count(residents: residents, raw: raw)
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

    /// How strongly a public service covers a tile, as a fire station's cover is counted, or 0 where who lives
    /// there is out of its reach. Its funding counts for the strength, and not for how far it reaches.
    public func coverStrength(of service: String, _ x: Int, _ y: Int) -> Int {
        let size = ServiceCoverage.blockSize
        guard map.contains(x, y), let grid = publicServiceCover.grid(of: service, at: tickCount) else { return 0 }
        let strength = grid[(y / size) * publicServiceCover.width + x / size]
        return strength >= PublicServiceCover.reachesFrom ? strength * budget.effect(ofPublicService: service) / CityBudget.fullServiceEffect : 0
    }

    /// What one of the definitions' buildings would add to its public service, centred on a tile, with power
    /// and a road to it. Nil for one that provides none, and off the map.
    public func coverIfBuilt(_ building: BuildingSpec, _ x: Int, _ y: Int) -> CoverPreview? {
        guard map.contains(x, y), let provided = building.provides, let service = definitions.publicService(provided.service) else { return nil }
        let block = (y / ServiceCoverage.blockSize) * publicServiceCover.width + x / ServiceCoverage.blockSize
        // What it's funded at counts from the next count, even when nothing of it stands yet.
        let effect = min(budget.effect(ofPublicService: service.id), budget.funding(ofPublicService: service.id) * CityBudget.fullServiceEffect / CityBudget.fullFunding)
        let after = publicServiceCover.grid(adding: building, provided: provided, inBlock: block, at: tickCount)
        let before = publicServiceCover.grid(of: service.id, at: tickCount)
        return CoverPreview(
            service: service, percentNow: cover(of: service.id), percent: after.percent * effect / CityBudget.fullServiceEffect,
            blocks: after.cover.indices.map { index in
                if let before, before[index] >= PublicServiceCover.reachesFrom { return .reached }
                return after.cover[index] >= PublicServiceCover.reachesFrom ? .gained : .outOfReach
            }, columns: publicServiceCover.width)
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

/// How much further a public service would reach with one more building.
public struct CoverPreview: Equatable, Sendable {
    public enum Block: Sendable {
        case outOfReach
        /// Near enough to a building that's there.
        case reached
        /// Near enough only to the new one.
        case gained
    }

    public let service: PublicServiceSpec
    /// The share of the city's residents it reaches now, and would, in percent.
    public let percentNow: Int
    public let percent: Int
    /// Each `ServiceCoverage.blockSize` square of tiles, a row at a time.
    public let blocks: [Block]
    public let columns: Int
}
