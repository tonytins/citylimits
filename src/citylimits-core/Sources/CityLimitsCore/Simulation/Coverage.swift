/// Smooths a grid of 8 by 8 tile blocks, as Micropolis spreads a station's coverage: each pass, a
/// block becomes half of itself plus an eighth of its four neighbours.
func spreadBlocks(_ grid: inout [Int], scratch: inout [Int], width: Int, height: Int, passes: Int) {
    for _ in 0..<passes {
        for y in 0..<height {
            for x in 0..<width {
                var edge = 0
                if x > 0 { edge += grid[y * width + x - 1] }
                if x + 1 < width { edge += grid[y * width + x + 1] }
                if y > 0 { edge += grid[(y - 1) * width + x] }
                if y + 1 < height { edge += grid[(y + 1) * width + x] }
                scratch[y * width + x] = (edge / 4 + grid[y * width + x]) / 2
            }
        }
        swap(&grid, &scratch)
    }
}

/// How well fire and police stations cover the city, in 8 by 8 tile blocks, as Micropolis keeps it.
public final class ServiceCoverage {
    public static let blockSize = 8

    private let fireSpec: ServiceSpec
    private let policeSpec: ServiceSpec
    let width: Int
    let height: Int
    var fireRaw: [Int]
    var policeRaw: [Int]
    var fire: [Int]
    var police: [Int]
    private var scratch: [Int]

    public internal(set) var fireStations = 0
    public internal(set) var policeStations = 0

    public init(map: TileMap, definitions: CityDefinitions = .base) {
        fireSpec = definitions.service(.fireStation)
        policeSpec = definitions.service(.policeStation)
        width = (map.width + Self.blockSize - 1) / Self.blockSize
        height = (map.height + Self.blockSize - 1) / Self.blockSize
        let blocks = Array(repeating: 0, count: width * height)
        (fireRaw, policeRaw, fire, police, scratch) = (blocks, blocks, blocks, blocks, blocks)
    }

    public func fireCoverage(_ x: Int, _ y: Int) -> Int { at(fire, x, y) }
    public func policeCoverage(_ x: Int, _ y: Int) -> Int { at(police, x, y) }

    public func startCount() {
        for index in fireRaw.indices {
            fireRaw[index] = 0
            policeRaw[index] = 0
        }
        fireStations = 0
        policeStations = 0
    }

    /// How strongly a station covers its block: its funding's effect, halved without power and
    /// again without a road beside it.
    static func strength(fundingEffect: Int, powered: Bool, served: Bool) -> Int {
        let strength = powered ? fundingEffect : fundingEffect / 2
        return served ? strength : strength / 2
    }

    /// Adds a station's cover to its block.
    public func addStation(_ x: Int, _ y: Int, use: TileUse, fundingEffect: Int, powered: Bool, served: Bool) {
        let strength = Self.strength(fundingEffect: fundingEffect, powered: powered, served: served)
        let block = (y / Self.blockSize) * width + x / Self.blockSize
        switch use {
        case .fireStation:
            fireStations += 1
            fireRaw[block] += Self.scaled(strength, fireSpec)
        case .policeStation:
            policeStations += 1
            policeRaw[block] += Self.scaled(strength, policeSpec)
        default:
            preconditionFailure("\(use) is not a station")
        }
    }

    public func spreadPolice() {
        police = policeRaw
        spreadBlocks(&police, scratch: &scratch, width: width, height: height, passes: policeSpec.reach)
    }

    public func spreadFire() {
        fire = fireRaw
        spreadBlocks(&fire, scratch: &scratch, width: width, height: height, passes: fireSpec.reach)
    }

    // Micropolis' station is 100; a spec's strength scales it.
    private static func scaled(_ strength: Int, _ spec: ServiceSpec) -> Int {
        spec.strength == ServiceSpec.micropolisStrength ? strength : strength * spec.strength / ServiceSpec.micropolisStrength
    }

    private func at(_ grid: [Int], _ x: Int, _ y: Int) -> Int {
        x >= 0 && y >= 0 && x / Self.blockSize < width && y / Self.blockSize < height
            ? grid[(y / Self.blockSize) * width + x / Self.blockSize] : 0
    }
}

/// What powered stadiums, seaports, and airports, and the definitions' buildings, do to the land value, crime, and pollution around
/// them, spread over 8 by 8 tile blocks as a station's coverage is.
public final class FacilityInfluences {
    private let map: TileMap
    private let definitions: CityDefinitions
    private let facilities: [FacilitySpec]
    // Each kind's influences: the facilities', and then the buildings'.
    private let kinds: [[InfluenceSpec]]
    private let width: Int
    private let height: Int
    // For each effect, what every facility together does, as of the last time it was worked out.
    private var totals: [InfluenceEffect: [Int]] = [:]
    // For each kind, its blocks' strength before it spreads.
    private var raw: [[Int]]
    private var scratch: [Int]

    public init(map: TileMap, definitions: CityDefinitions = .base) {
        self.map = map
        self.definitions = definitions
        facilities = definitions.facilities.values.sorted { $0.use < $1.use }
        kinds = facilities.map(\.influences) + definitions.buildings.map(\.influences)
        width = (map.width + ServiceCoverage.blockSize - 1) / ServiceCoverage.blockSize
        height = (map.height + ServiceCoverage.blockSize - 1) / ServiceCoverage.blockSize
        let blocks = Array(repeating: 0, count: width * height)
        for effect in [InfluenceEffect.landValue, .crime, .pollution] { totals[effect] = blocks }
        raw = kinds.map { _ in blocks }
        scratch = blocks
    }

    public func at(_ effect: InfluenceEffect, _ x: Int, _ y: Int) -> Int {
        let size = ServiceCoverage.blockSize
        guard x >= 0, y >= 0, x / size < width, y / size < height, let total = totals[effect] else { return 0 }
        return total[(y / size) * width + x / size]
    }

    /// `funding` is how well a public service is funded, out of `CityBudget.fullServiceEffect`, which its
    /// buildings' influences go by.
    public func update(_ effect: InfluenceEffect, funding: (String) -> Int = { _ in CityBudget.fullServiceEffect }) {
        var total = Array(repeating: 0, count: width * height)
        defer { totals[effect] = total }
        guard kinds.contains(where: { Self.influence(on: effect, of: $0) != nil }) else { return }

        for kind in raw.indices {
            for block in raw[kind].indices { raw[kind][block] = 0 }
        }
        let size = ServiceCoverage.blockSize
        let share = facilities.map { _ in CityBudget.fullServiceEffect }
            + definitions.buildings.map { $0.provides.map { funding($0.service) } ?? CityBudget.fullServiceEffect }
        for y in 0..<map.height {
            for x in 0..<map.width {
                let state = map[x, y]
                guard state.isBuildingCenter, state.powered, let kind = kind(of: state), let influence = Self.influence(on: effect, of: kinds[kind])
                else { continue }
                raw[kind][(y / size) * width + x / size] += influence.strength * share[kind] / CityBudget.fullServiceEffect
            }
        }

        // Each kind spreads as far as its own reach, then they add up.
        for kind in kinds.indices {
            guard let influence = Self.influence(on: effect, of: kinds[kind]) else { continue }
            spreadBlocks(&raw[kind], scratch: &scratch, width: width, height: height, passes: influence.reach)
            for block in total.indices { total[block] += raw[kind][block] }
        }
    }

    /// What one more building centred on a tile, with power, would do by an influence, at `effect` out of
    /// `CityBudget.fullServiceEffect`.
    func ifBuilt(_ influence: InfluenceSpec, _ x: Int, _ y: Int, effect: Int) -> Added {
        var blocks = Array(repeating: 0, count: width * height), scratch = blocks
        blocks[(y / ServiceCoverage.blockSize) * width + x / ServiceCoverage.blockSize] = influence.strength * effect / CityBudget.fullServiceEffect
        spreadBlocks(&blocks, scratch: &scratch, width: width, height: height, passes: influence.reach)
        return Added(blocks: blocks, width: width)
    }

    struct Added {
        fileprivate let blocks: [Int]
        fileprivate let width: Int

        func at(_ x: Int, _ y: Int) -> Int { blocks[(y / ServiceCoverage.blockSize) * width + x / ServiceCoverage.blockSize] }
    }

    private func kind(of center: TileState) -> Int? {
        if center.use.isFacility { return facilities.firstIndex { $0.use == center.use } }
        guard let building = definitions.building(of: center, on: map) else { return nil }
        return definitions.buildings.firstIndex { $0.id == building.id }.map { facilities.count + $0 }
    }

    private static func influence(on effect: InfluenceEffect, of kind: [InfluenceSpec]) -> InfluenceSpec? { kind.first { $0.effect == effect } }
}

/// Which of the definitions' buildings stand in the city, and what they earn and cost in a year, added
/// up from the map when it has changed since. One without power earns nothing, and costs as much. What
/// one that provides a public service costs is that service's, and what one that makes power costs is
/// `UpkeepTally`'s, so neither is in the city's total.
final class BuildingTally {
    private let map: TileMap
    private let definitions: CityDefinitions
    private var isStale = true
    private var total = (income: 0, cost: 0)
    private var services: [String: Int] = [:]
    private var standing = Set<String>()

    init(map: TileMap, definitions: CityDefinitions) {
        (self.map, self.definitions) = (map, definitions)
        map.watch { [weak self] _, _ in self?.isStale = true }
    }

    /// The ids of those that stand.
    var kinds: Set<String> {
        count()
        return standing
    }

    var yearly: (income: Int, cost: Int) {
        count()
        return total
    }

    /// What each public service's buildings cost at full funding, in the order of the definitions, for
    /// those that cost something.
    var serviceUpkeep: [(service: String, upkeep: Int)] {
        count()
        return definitions.publicServices.compactMap { service in services[service.id].map { (service.id, $0) } }
    }

    private func count() {
        guard isStale else { return }
        (total, services, standing, isStale) = ((0, 0), [:], [], false)
        guard !map.typeIDs.isEmpty else { return }
        for y in 0..<map.height {
            for x in 0..<map.width {
                let state = map[x, y]
                guard state.type > 0, let building = definitions.building(of: state, on: map) else { continue }
                standing.insert(building.id)
                if building.costsForPower { continue }
                if building.money < 0, let provided = building.provides {
                    services[provided.service, default: 0] -= building.money
                } else if building.money < 0 {
                    total.cost -= building.money
                } else if state.powered {
                    total.income += building.money
                }
            }
        }
    }
}

/// What the city's power plants cost to keep in a year, and its parks, stadiums, and ports, added up
/// from the map when it has changed since.
final class UpkeepTally {
    private static let parkTilesPerUpkeep = 10

    private let map: TileMap
    private let definitions: CityDefinitions
    private var isStale = true
    private var total = (power: 0, venues: 0)

    init(map: TileMap, definitions: CityDefinitions) {
        (self.map, self.definitions) = (map, definitions)
        map.watch { [weak self] _, _ in self?.isStale = true }
    }

    var yearly: (power: Int, venues: Int) {
        if isStale { count() }
        return total
    }

    private func count() {
        (total, isStale) = ((0, 0), false)
        var parkTiles = 0
        for y in 0..<map.height {
            for x in 0..<map.width {
                let state = map[x, y]
                if state.use == .park { parkTiles += 1 }
                guard state.isBuildingCenter else { continue }
                if state.use.isPowerPlant { total.power += definitions.plant(state.use).upkeep }
                if let building = definitions.building(of: state, on: map), building.costsForPower { total.power -= building.money }
                if state.use.isFacility { total.venues += definitions.facility(state.use).upkeep }
            }
        }
        total.venues += parkTiles * definitions.infrastructure.parkUpkeep / Self.parkTilesPerUpkeep
    }
}

/// How many stadiums, seaports, and airports the scan found this count, and which demands their
/// absence holds back, as in Micropolis.
public final class Facilities {
    public internal(set) var stadiums = 0
    public internal(set) var seaports = 0
    public internal(set) var airports = 0
    public internal(set) var caps: DemandCaps = []

    public init() {}

    func startCount() { (stadiums, seaports, airports) = (0, 0, 0) }

    func count(_ use: TileUse) {
        switch use {
        case .stadium: stadiums += 1
        case .seaport: seaports += 1
        case .airport: airports += 1
        default: break
        }
    }

    /// Whether the city has outgrown its want of a stadium, and holds residential demand if so.
    func checkStadium(_ census: CityCensus, cap: Int) -> Bool { hold(.residential, census.residential > cap && stadiums == 0) }
    func checkSeaport(_ census: CityCensus, cap: Int) -> Bool { hold(.industrial, census.industrial > cap && seaports == 0) }
    func checkAirport(_ census: CityCensus, cap: Int) -> Bool { hold(.commercial, census.commercial > cap && airports == 0) }

    private func hold(_ cap: DemandCaps, _ held: Bool) -> Bool {
        if held { caps.insert(cap) } else { caps.remove(cap) }
        return held
    }
}
