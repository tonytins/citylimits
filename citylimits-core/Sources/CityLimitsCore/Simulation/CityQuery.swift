/// What the Query tool tells of something the city has built: where it stands and how it's doing.
public struct CityQuery: Hashable, Sendable {
    /// How a place stands on one of the city's maps, whose scores have no unit.
    public enum Grade: Hashable, Sendable {
        case none
        case low
        case medium
        case high

        // Micropolis' own words for a place change at these.
        static func landValue(_ value: Int) -> Grade { value < 80 ? .low : value < 150 ? .medium : .high }
        static func trouble(_ value: Int) -> Grade { value <= 0 ? .none : value < 64 ? .low : value < 128 ? .medium : .high }
    }

    /// What's wrong at a place, the most pressing first.
    public enum Condition: Hashable, Sendable {
        case burning
        case flooded
        case radioactive
        case damaged
    }

    /// What a building does for its public service.
    public struct ServicePart: Hashable, Sendable {
        /// The service's id and name.
        public let id: String
        public let name: String
        /// The share of the service's upkeep it was paid, how much of its cover the building gives, and how
        /// many of the city's residents the whole service reaches, in percent.
        public let funding: Int
        public let cover: Int
        public let reached: Int
    }

    /// What a building that makes power adds: how many tiles it can power, and what the whole city uses and has.
    public struct PowerPart: Hashable, Sendable {
        public let supplies: Int
        public let used: Int
        public let capacity: Int
    }

    /// What only this kind of thing has to tell.
    public enum Details: Hashable, Sendable {
        /// How far a zone has grown, the houses on one with no building yet, and its people, as the
        /// city counts them.
        case zone(level: Int, levels: Int, houses: Int, people: Int)
        /// What a plant costs a year, how many tiles it can power, and what the whole city uses and has.
        case plant(upkeep: Int, supplies: Int, used: Int, capacity: Int)
        /// What a station costs a year at full funding, the share of that it was paid, and how
        /// much of its cover it gives: less when it's underfunded, unpowered, or off the road.
        /// Both shares are in percent.
        case station(upkeep: Int, funding: Int, cover: Int)
        /// What one of the definitions' buildings is making a year now, or below zero what it costs,
        /// or nil for one with no money in it, what backing out of the deal it stands by costs, if any,
        /// what it does for the public service it's part of, if it is, and the power it makes, if it does.
        case building(money: Int?, fee: Int?, service: ServicePart? = nil, power: PowerPart? = nil)
        /// What a stadium, seaport, or airport costs a year, and the kind of zone it lets go on growing.
        case facility(upkeep: Int, serves: TileUse)
        /// A road's traffic, or nil for rail alone, and the share of its upkeep it was paid, in percent.
        case way(traffic: TrafficLevel?, funding: Int)
        case nothingMore
    }

    /// A reading a mod gave this kind of place, as it stands.
    public struct Extra: Hashable, Sendable {
        public enum Value: Hashable, Sendable {
            case words(String)
            case number(Int)
            case percent(Int)
            case yesOrNo(Bool)
        }

        public let label: String
        public let value: Value
    }

    /// The centre of the zone or building, or the tile itself.
    public let x: Int
    public let y: Int
    public let state: TileState
    /// What's wrong with any part of it, or nil when nothing is.
    public let condition: Condition?
    /// Whether it has power, or nil for what neither needs it nor carries it.
    public let isPowered: Bool?
    /// Whether a road or rail reaches it, or nil for what works without one.
    public let isReached: Bool?
    public let details: Details
    public let landValue: Grade
    public let crime: Grade
    public let pollution: Grade
    /// A number for picking who drew it up, the same for as long as it stands there, or nil when
    /// there's no building. It means nothing to the city.
    public let architect: UInt64?
    /// What mods say of it, and the readings they gave it.
    public let description: String?
    public let extras: [Extra]

    /// Reads what's built at a tile, or whose wreckage it is; nil for bare land and off the map.
    public init?(_ city: CitySimulation, _ x: Int, _ y: Int) {
        let map = city.map
        guard map.contains(x, y) else { return nil }
        let center = city.hazards.holeOwner(x, y) ?? map.centerOf(x, y)
        guard map.contains(center.x, center.y) else { return nil }
        let state = map[center.x, center.y]
        guard state.use != .none else { return nil }
        (self.x, self.y, self.state) = (center.x, center.y, state)
        condition = Self.condition(of: state, city.hazards, center.x, center.y)
        // What makes power powers itself.
        isPowered = city.definitions.power(of: state, on: map) != nil ? nil : state.hasFootprint ? state.powered : state.hasPowerLine ? city.power.hasPower(center.x, center.y) : nil
        let provides = city.definitions.building(of: state, on: map)?.provides != nil
        isReached = state.isZoned || state.use.isService || provides ? map.isReached(center.x, center.y) : nil
        details = Self.details(of: state, in: city, center.x, center.y, isReached: isReached)
        landValue = .landValue(city.maps.landValue(center.x, center.y))
        crime = .trouble(city.maps.crime(center.x, center.y))
        pollution = .trouble(city.maps.pollution(center.x, center.y))

        let isBuilt = if case .zone(_, _, _, let people) = details { people > 0 } else { state.hasFootprint }
        if isBuilt {
            var hash = FNV1a()
            for number in [Int(city.seed), center.x, center.y, state.use.rawValue] { hash.add(number: UInt64(bitPattern: Int64(number))) }
            architect = hash.value
        } else {
            architect = nil
        }

        let notes = city.definitions.notes(of: state, on: map)
        description = notes.description
        extras = notes.readings.compactMap { Self.extra($0, of: state, in: city) }
    }

    // A reading by level has nothing to say of a zone with no building yet.
    private static func extra(_ reading: PlaceNotes.Reading, of state: TileState, in city: CitySimulation) -> Extra? {
        let value: Extra.Value
        switch reading.source {
        case .words(let words): value = .words(words)
        case .levels(let numbers):
            guard state.development > 0, let number = numbers.indices.contains(state.development - 1) ? numbers[state.development - 1] : numbers.last else { return nil }
            value = .number(number)
        case .city(let condition):
            let standing = city.standing(on: condition)
            value = switch condition {
            case .brownout, .budgetTrouble, .loanTrouble: .yesOrNo(standing != 0)
            case .taxRate, .roadFunding, .fireFunding, .policeFunding, .cover: .percent(standing)
            default: .number(standing)
            }
        }
        return Extra(label: reading.label, value: value)
    }

    private static func details(of state: TileState, in city: CitySimulation, _ x: Int, _ y: Int, isReached: Bool?) -> Details {
        let definitions = city.definitions
        if state.isZoned {
            let spec = definitions.zone(of: state, on: city.map)
            let population = spec.population(on: city.map, centerX: x, centerY: y)
            return .zone(
                level: min(state.development, spec.levels), levels: spec.levels, houses: state.development > 0 ? 0 : population,
                people: CityCensus.people(population, in: state.use))
        }
        if state.use.isPowerPlant {
            return .plant(
                upkeep: definitions.plant(state.use).upkeep,
                supplies: max(0, city.ordinances.scaled(.powerCapacity, definitions.plant(state.use).capacity)),
                used: city.power.poweredTileCount, capacity: city.power.capacity)
        }
        if state.use.isService {
            let isFire = state.use == .fireStation
            let strength = ServiceCoverage.strength(
                fundingEffect: isFire ? city.budget.fireEffect : city.budget.policeEffect, powered: state.powered, served: isReached ?? false)
            return .station(
                upkeep: definitions.service(state.use).upkeep, funding: city.standing(on: isFire ? .fireFunding : .policeFunding),
                cover: strength * 100 / CityBudget.fullServiceEffect)
        }
        if let building = definitions.building(of: state, on: city.map) {
            return .building(
                money: money(of: building, isPowered: state.powered, in: city), fee: building.deal?.fee,
                service: part(of: building, isPowered: state.powered, isReached: isReached ?? false, in: city),
                power: building.power > 0
                    ? PowerPart(
                        supplies: max(0, city.ordinances.scaled(.powerCapacity, building.power)), used: city.power.poweredTileCount, capacity: city.power.capacity)
                    : nil)
        }
        switch state.use {
        case .stadium: return .facility(upkeep: definitions.facility(.stadium).upkeep, serves: .residential)
        case .seaport: return .facility(upkeep: definitions.facility(.seaport).upkeep, serves: .industrial)
        case .airport: return .facility(upkeep: definitions.facility(.airport).upkeep, serves: .commercial)
        default: break
        }
        guard state.hasRoad || state.isRail else { return .nothingMore }
        return .way(traffic: state.hasRoad ? city.traffic.level(x, y) : nil, funding: city.standing(on: .roadFunding))
    }

    private static func part(of building: BuildingSpec, isPowered: Bool, isReached: Bool, in city: CitySimulation) -> ServicePart? {
        guard let provided = building.provides, let service = city.definitions.publicService(provided.service) else { return nil }
        let effect = city.budget.effect(ofPublicService: service.id)
        return ServicePart(
            id: service.id, name: service.name, funding: effect * 100 / CityBudget.fullServiceEffect,
            cover: ServiceCoverage.strength(fundingEffect: effect, powered: isPowered, served: isReached) * 100 / CityBudget.fullServiceEffect,
            reached: city.cover(of: service.id))
    }

    // What a building is making a year now, or below zero what it's paid.
    private static func money(of building: BuildingSpec, isPowered: Bool, in city: CitySimulation) -> Int? {
        if building.money == 0 { return nil }
        if building.money > 0 { return isPowered ? building.money : 0 }
        guard let provided = building.provides else { return building.money }
        return building.money * city.budget.effect(ofPublicService: provided.service) / CityBudget.fullServiceEffect
    }

    /// Whether this is what `other` read, however it has changed since.
    public func isSameBuilding(as other: CityQuery) -> Bool {
        (x, y) == (other.x, other.y) && state.use == other.state.use && state.type == other.state.type
    }

    private static func condition(of state: TileState, _ hazards: Hazards, _ x: Int, _ y: Int) -> Condition? {
        let size = state.use.footprint
        let tiles = size == 1 ? [(x, y)] : (0..<Footprint.parts(size)).map { part in
            let offset = Footprint.offsetFromCenter(part: part, size: size)
            return (x + offset.dx, y + offset.dy)
        }
        if tiles.contains(where: { hazards.isBurning($0.0, $0.1) }) { return .burning }
        if tiles.contains(where: { hazards.isFlooded($0.0, $0.1) }) { return .flooded }
        if tiles.contains(where: { hazards.isRadioactive($0.0, $0.1) }) { return .radioactive }
        return tiles.contains { hazards.isHole($0.0, $0.1) } ? .damaged : nil
    }
}
