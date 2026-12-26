/// A service that covers the land around its buildings, for who lives there to be near enough to.
public enum CoveringService: Hashable, Sendable {
    case fire
    case police
    /// One the definitions add, by its id.
    case publicService(String)
}

/// How much of the city each service reaches, worked out from the map when it's asked for. It
/// keeps nothing a save needs: the same city always gives the same answer.
final class CityReach {
    /// How strong a service's cover has to be at a block for who lives there to be near enough. A
    /// building at a station's strength and reach covers about 16 tiles, and fewer when it's unpowered
    /// or off the road.
    static let reachesFrom = 12

    // A kind of building that provides a service, by its use and, for one the definitions add, its id.
    private struct Kind: Hashable {
        var use: TileUse
        var building: String?
    }

    private struct Provider {
        var kind: Kind
        var service: CoveringService
        var strength: Int
        var reach: Int

        // How strongly one covers its block, scaled from a station's strength there.
        func cover(_ station: Int) -> Int { station * strength / ServiceSpec.micropolisStrength }
    }

    // What the map gives, as of a tick.
    private struct Count {
        var homes: [(x: Int, y: Int, residents: Int)] = []
        var everyone = 0
        // How strongly each kind of building covers the blocks it stands in, before that spreads.
        var raw: [Kind: [Int]] = [:]
        // How strongly each service covers each block at full funding, and who lives near enough, in percent.
        var cover: [CoveringService: [Int]] = [:]
        var percents: [CoveringService: Int] = [:]
    }

    private let map: TileMap
    private let definitions: CityDefinitions
    private let providers: [Provider]
    let width: Int
    private let height: Int
    // The last count, until the map changes. Power only changes with a tick.
    private var count: Count?
    private var countedAt: Int?

    init(map: TileMap, definitions: CityDefinitions) {
        (self.map, self.definitions) = (map, definitions)
        width = (map.width + ServiceCoverage.blockSize - 1) / ServiceCoverage.blockSize
        height = (map.height + ServiceCoverage.blockSize - 1) / ServiceCoverage.blockSize
        let stations = [(TileUse.fireStation, CoveringService.fire), (.policeStation, .police)].map { use, service in
            let spec = definitions.service(use)
            return Provider(kind: Kind(use: use), service: service, strength: spec.strength, reach: spec.reach)
        }
        providers = stations + definitions.buildings.compactMap { building in
            building.provides.map {
                Provider(kind: Kind(use: building.standsOn, building: building.id), service: .publicService($0.service), strength: $0.strength, reach: $0.reach)
            }
        }
        map.watch { [weak self] _, _ in self?.countedAt = nil }
    }

    /// The share of the city's residents a service reaches, in percent, or 0 when nobody lives there.
    /// Where its buildings stand decides who could be reached, and `effect`, how well it's funded out
    /// of `CityBudget.fullServiceEffect`, how many of them are. Funding would hardly count if it only
    /// weakened the cover, since most homes near a building are well inside it.
    func percent(of service: CoveringService, at tick: Int, effect: Int) -> Int {
        (current(at: tick).percents[service] ?? 0) * effect / CityBudget.fullServiceEffect
    }

    /// How strongly a service covers each block at full funding, a row at a time, or nil when it has no building.
    func grid(of service: CoveringService, at tick: Int) -> [Int]? { current(at: tick).cover[service] }

    /// The service a kind of building provides, and that service's cover with one more of them at a tile,
    /// with power and a road, and the share of residents it would reach. Nil for one that provides none.
    func adding(_ use: TileUse, building: String?, _ x: Int, _ y: Int, at tick: Int) -> (service: CoveringService, cover: [Int], percent: Int)? {
        let kind = Kind(use: use, building: building)
        guard let provider = providers.first(where: { $0.kind == kind }) else { return nil }
        let count = current(at: tick)
        var raw = count.raw
        raw[kind, default: Array(repeating: 0, count: width * height)][block(x, y)] += provider.cover(CityBudget.fullServiceEffect)
        let cover = spread(raw, for: provider.service) ?? []
        return (provider.service, cover, share(of: count) { cover[block($0, $1)] >= Self.reachesFrom })
    }

    /// The share of the city's residents whose homes are centred where `isIn` says, in percent.
    func residents(at tick: Int, where isIn: (_ x: Int, _ y: Int) -> Bool) -> Int { share(of: current(at: tick), where: isIn) }

    private func block(_ x: Int, _ y: Int) -> Int { (y / ServiceCoverage.blockSize) * width + x / ServiceCoverage.blockSize }

    private func share(of count: Count, where isIn: (_ x: Int, _ y: Int) -> Bool) -> Int {
        guard count.everyone > 0 else { return 0 }
        return count.homes.reduce(0) { $0 + (isIn($1.x, $1.y) ? $1.residents : 0) } * 100 / count.everyone
    }

    private func current(at tick: Int) -> Count {
        if let count, countedAt == tick { return count }
        var made = scan()
        made.everyone = made.homes.reduce(0) { $0 + $1.residents }
        for service in Set(providers.map(\.service)) {
            guard let cover = spread(made.raw, for: service) else { continue }
            made.cover[service] = cover
            made.percents[service] = share(of: made) { cover[block($0, $1)] >= Self.reachesFrom }
        }
        (count, countedAt) = (made, tick)
        return made
    }

    // Each kind of building spreads as far as its own reach, then they add up.
    private func spread(_ raw: [Kind: [Int]], for service: CoveringService) -> [Int]? {
        var total: [Int]?, scratch = Array(repeating: 0, count: width * height)
        for provider in providers where provider.service == service {
            guard var grid = raw[provider.kind] else { continue }
            spreadBlocks(&grid, scratch: &scratch, width: width, height: height, passes: provider.reach)
            total = total.map { zip($0, grid).map(+) } ?? grid
        }
        return total
    }

    // Who lives where, and how strongly each kind of building covers the blocks it stands in.
    private func scan() -> Count {
        let empty = Array(repeating: 0, count: width * height)
        let byKind = Dictionary(uniqueKeysWithValues: providers.map { ($0.kind, $0) })
        var made = Count()
        for y in 0..<map.height {
            for x in 0..<map.width {
                let state = map[x, y]
                if state.isZoneCenter && state.use == .residential {
                    made.homes.append((x, y, definitions.zone(of: state, on: map).population(on: map, centerX: x, centerY: y)))
                } else if state.isBuildingCenter, let provider = byKind[Kind(use: state.use, building: definitions.building(of: state, on: map)?.id)] {
                    let strength = ServiceCoverage.strength(fundingEffect: CityBudget.fullServiceEffect, powered: state.powered, served: map.isReached(x, y))
                    made.raw[provider.kind, default: empty][block(x, y)] += provider.cover(strength)
                }
            }
        }
        return made
    }
}

extension TileMap {
    /// Whether a road or rail runs beside the zone or building centred here, which is 3 by 3, or 2 by 2. Read from the map, as the
    /// road network waits for the city's next tick to take in a new road.
    func isReached(_ x: Int, _ y: Int) -> Bool {
        // How far past the centre its last row and column are.
        let last = state(atOrDefault: x, y).use == .smallBuilding ? 0 : 1
        return (-1...last).contains { d in
            [(d, -2), (d, last + 1), (-2, d), (last + 1, d)].contains { state(atOrDefault: x + $0.0, y + $0.1).carriesTrips }
        }
    }
}

extension CitySimulation {
    /// The share of the city's residents near enough to a fire or police station, or to a public service's
    /// building, in percent.
    public func cover(of service: CoveringService) -> Int {
        reach.percent(of: service, at: tickCount, effect: effect(of: service).now)
    }

    /// What a building would reach, with power and a road to it: the residents its service would, and where it
    /// would change the pollution, the crime, and the land value. Nil for a stroke of anything else, for a
    /// building that does nothing around it, and off the map.
    public func reachIfBuilt(_ stroke: BuildStroke) -> ReachPreview? {
        // A stroke can name any place at all, so where it is comes before its tiles are worked out.
        guard stroke.action.placesBuilding, map.contains(stroke.endX, stroke.endY),
            !stroke.action.fillsArea || map.contains(stroke.startX, stroke.startY)
        else { return nil }
        // Of several, it's the last one's.
        let bounds = stroke.lastBuilding
        let (use, x, y) = (stroke.action.use, bounds.x + 1, bounds.y + 1)
        let building = stroke.action.namesBuilding ? stroke.type.flatMap(definitions.building) : nil
        guard !stroke.action.namesBuilding || building != nil else { return nil }

        let added = reach.adding(use, building: building?.id, x, y, at: tickCount)
        // What a service is funded at counts from the next count, even when nothing of it stands yet.
        let effect = added.map { self.effect(of: $0.service).next } ?? CityBudget.fullServiceEffect
        let changes = changesIfBuilt(bounds, use, building, effect: building?.provides == nil ? CityBudget.fullServiceEffect : effect)
        if let added {
            let before = reach.grid(of: added.service, at: tickCount)
            return ReachPreview(
                cover: .init(service: added.service, percentNow: cover(of: added.service), percent: added.percent * effect / CityBudget.fullServiceEffect),
                changes: changes.map(\.change),
                blocks: added.cover.indices.map { index in
                    if let before, before[index] >= CityReach.reachesFrom { return .reached }
                    return added.cover[index] >= CityReach.reachesFrom ? .gained : .outOfReach
                }, columns: reach.width, blockSize: ServiceCoverage.blockSize)
        }
        guard let main = changes.first else { return nil }
        return ReachPreview(
            cover: nil, changes: changes.map(\.change), blocks: main.blocks.map { $0 ? .gained : .outOfReach },
            columns: maps.halfWidth, blockSize: CityMaps.blockSize)
    }

    // What a building would change, those that matter most first, with each of the maps' blocks it would change.
    private func changesIfBuilt(_ bounds: TileRect, _ use: TileUse, _ building: BuildingSpec?, effect: Int) -> [(change: ReachPreview.Change, blocks: [Bool])] {
        let influences = building?.influences ?? (use.isFacility ? definitions.facility(use).influences : [])
        return [InfluenceEffect.pollution, .crime, .landValue].compactMap { kind in
            var amounts = kind == .pollution ? maps.pollutionIfBuilt(use, bounds) : maps.noChange
            if let influence = influences.first(where: { $0.effect == kind }) {
                let grid = self.influences.ifBuilt(influence, bounds.x + 1, bounds.y + 1, effect: effect)
                for block in amounts.indices {
                    amounts[block] += grid.at((block % maps.halfWidth) * CityMaps.blockSize, (block / maps.halfWidth) * CityMaps.blockSize)
                }
            }
            let total = amounts.reduce(0, +)
            guard total != 0 else { return nil }
            let blocks = amounts.map { $0.signum() == total.signum() }
            let percent = reach.residents(at: tickCount) { blocks[($1 / CityMaps.blockSize) * maps.halfWidth + $0 / CityMaps.blockSize] }
            return (.init(effect: kind, rises: total > 0, percent: percent), blocks)
        }
    }

    // How well a service is funded, out of `CityBudget.fullServiceEffect`: now, and from the next count
    // unless the city can't pay for it.
    private func effect(of service: CoveringService) -> (now: Int, next: Int) {
        let (now, funding) = switch service {
        case .fire: (budget.fireEffect, budget.fireFunding)
        case .police: (budget.policeEffect, budget.policeFunding)
        case .publicService(let id): (budget.effect(ofPublicService: id), budget.funding(ofPublicService: id))
        }
        return (now, min(now, funding * CityBudget.fullServiceEffect / CityBudget.fullFunding))
    }
}

/// What a building would reach, and what it would change around it.
public struct ReachPreview: Equatable, Sendable {
    public enum Block: Sendable {
        case outOfReach
        /// Near enough to a building that's there.
        case reached
        /// Only because of the new one.
        case gained
    }

    /// How many more residents its service would reach.
    public struct Cover: Equatable, Sendable {
        public let service: CoveringService
        /// The share of the city's residents it reaches now, and would, in percent.
        public let percentNow: Int
        public let percent: Int
    }

    /// Something it would raise or lower around it.
    public struct Change: Equatable, Sendable {
        public let effect: InfluenceEffect
        public let rises: Bool
        /// The share of the city's residents who live where it does, in percent.
        public let percent: Int

        /// Whether residents would rather it didn't.
        public var isUnwelcome: Bool { rises != (effect == .landValue) }
    }

    /// Nil for a building that provides no service.
    public let cover: Cover?
    /// Those that matter most first.
    public let changes: [Change]
    /// Where its service would reach, or for a building without one, where its first change would. Each is a
    /// square of `blockSize` tiles, a row at a time.
    public let blocks: [Block]
    public let columns: Int
    public let blockSize: Int

    /// Whether the blocks are where the building would do harm.
    public var isUnwelcome: Bool { cover == nil && changes.first?.isUnwelcome == true }
}
