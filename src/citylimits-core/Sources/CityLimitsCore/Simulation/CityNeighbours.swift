/// A side of the map, and the neighbouring city beyond it.
public enum Side: Int, CaseIterable, Sendable {
    case north
    case east
    case south
    case west

    /// Its name in saves and specs.
    public var name: String {
        switch self {
        case .north: "north"
        case .east: "east"
        case .south: "south"
        case .west: "west"
        }
    }

    public init?(name: String) {
        guard let side = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = side
    }

    public var opposite: Side {
        switch self {
        case .north: .south
        case .east: .west
        case .south: .north
        case .west: .east
        }
    }
}

/// What runs from the city to a neighbour across a side of the map.
public struct Connections: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let road = Connections(rawValue: 1)
    public static let rail = Connections(rawValue: 2)
    public static let power = Connections(rawValue: 4)

    /// Each with its name in saves and commands.
    static let named: [(Connections, name: String)] = [(.road, "road"), (.rail, "rail"), (.power, "power")]

    var names: [String] { Self.named.filter { contains($0.0) }.map(\.name) }

    /// Nil for a name that isn't one, or one that's there twice.
    init?(names: [String]) {
        self = []
        for name in names {
            guard let each = Self.named.first(where: { $0.name == name })?.0, !contains(each) else { return nil }
            insert(each)
        }
    }
}

/// Which way the power goes in a deal.
public enum DealKind: Sendable {
    case cityBuys
    case citySells
}

/// A neighbouring city: who it is and how big, picked by the seed, after SimCity 3000's, and how it deals.
public struct Neighbour: Hashable, Sendable {
    public let side: Side
    /// Its town's, in the definitions, or that of one they no longer have.
    public let id: String
    public let name: String
    /// Its people when the city has none.
    public let start: Int
    /// How much it grows with the city, in percent of the city's people.
    public let share: Int
    /// What it pays and charges in a year for 100 power, and how long it holds a grudge.
    public let pays: Int
    public let charges: Int
    public let grudgeYears: Int

    public func population(beside population: Int) -> Int { start + max(0, population) * share / 100 }
}

/// A region's city next door, as it was when the region last told of it, which is once a month.
public struct CityNextDoor: Hashable, Sendable {
    public static let mostPeople = Int(Int32.max)

    public let name: String
    public let people: Int
    /// What runs across the border, meeting on both sides of it.
    public let joined: Connections

    public init(name: String, people: Int, joined: Connections) { (self.name, self.people, self.joined) = (name, people, joined) }

    var isValid: Bool { CitySimulation.isValidName(name) && (0...Self.mostPeople).contains(people) }
}

/// The money that has crossed a side of the map, to and from the real city there. Both only grow,
/// so a region can always tell what's still on its way.
public struct MoneyCrossed: Hashable, Sendable {
    /// More than could ever be sent.
    public static let most = 1_000_000_000_000_000
    /// What a treasury can be filled to this way, well within what a save can hold.
    static let mostFunds = 1_000_000_000

    public var sent = 0
    public var received = 0

    public init(sent: Int = 0, received: Int = 0) { (self.sent, self.received) = (sent, received) }
}

/// Money sent to a real city next door, or received from it.
public struct MoneyNews: Hashable, Sendable {
    public let side: Side
    /// The other city's name.
    public let name: String
    public let amount: Int
    public let isReceived: Bool
}

/// A power deal in force, until its end step.
public struct Deal: Hashable, Sendable {
    public var side: Side
    public var kind: DealKind
    /// Tiles' worth of power.
    public var power: Int
    /// A year's money.
    public var money: Int
    public var endStep: Int
}

/// A deal a neighbour has offered, open until it's answered, or withdrawn by whoever keeps the
/// player's time.
public struct Offer: Hashable, Sendable {
    public var side: Side
    public var kind: DealKind
    public var power: Int
    public var money: Int
    public var years: Int
    /// When it lapsed by the city's own calendar, up to 0.8.602, which still reads it from a save.
    public var expiresStep: Int
}

/// What the news about a neighbour is.
public enum NeighbourNewsKind: Sendable {
    case offer
    /// An offer to go on with a deal that's nearly over.
    case renewal
    case accepted
    case declined
    case lapsed
    case ended
    case broken
}

public struct NeighbourNews: Hashable, Sendable {
    public var neighbour: Neighbour
    public var kind: NeighbourNewsKind
    public var deal: DealKind
    public var power: Int
    public var money: Int
}

/// The cities beyond the map's edges, after SimCity 3000's neighbours: roads and rail to them lift
/// demand, and a power line to one lets the city trade power under deals they offer. In a region a
/// side may have a real city instead, which offers none of those; a deal made there before it came
/// runs to its end.
public final class CityNeighbours {
    public static let dealPopulation = 2000
    public static let termYears = 10
    public static let offerCounts = CityCalendar.countsPerMonth * 3
    /// What a town that says nothing else has.
    public static let grudgeYears = 5
    public static let powerSold = 300
    public static let buyPricePer100 = 60
    public static let sellPricePer100 = 40
    public static let leastSpare = 400
    public static let mostBought = 500
    public static let roadDemand = 20
    public static let railDemand = 30

    private let map: TileMap
    private let seed: Int32
    private let definitions: CityDefinitions
    // The sides with a line that's joined to a power plant, and how the map stood when that was worked out.
    private var linesUp: (sides: Set<Side>, builtChanges: Int)?
    // Every town there is, for how each deals.
    private let towns: [NeighbourSpec]
    /// The four made-up neighbours, by side, real city there or not.
    public private(set) var all: [Neighbour]
    public internal(set) var deals: [Deal] = []
    public internal(set) var offer: Offer?
    var grudgeUntil = [0, 0, 0, 0]
    /// Whether a deal whose term is up starts another on the same terms, which is a cheat.
    public internal(set) var renewsDeals = false
    /// The sides whose neighbour has asked to go on with the deal there, which is asked once.
    var renewalsAsked: Set<Side> = []
    /// The region's cities, on the sides that have one.
    public internal(set) var nextDoor: [Side: CityNextDoor] = [:]
    /// What has been sent and received, on the sides where anything has.
    public internal(set) var money: [Side: MoneyCrossed] = [:]

    /// The power contracts with the region's cities, and the offers of them, on the sides that have had any.
    public internal(set) var power: [Side: PowerDealings] = [:]

    /// Forgets the real cities next door and what's between them, for a city that's played on its own.
    public func leaveRegion() { (nextDoor, money, power) = ([:], [:], [:]) }

    public init(map: TileMap, seed: Int32, definitions: CityDefinitions = .base) {
        (self.map, self.seed, self.definitions) = (map, seed, definitions)
        let towns = definitions.neighbours
        self.towns = towns.count < Side.allCases.count ? NeighbourSpec.first : towns
        all = Self.picked(by: seed, from: self.towns)
    }

    // Four towns, none twice, and a size for each, from a hash of the seed alone.
    private static func picked(by seed: Int32, from towns: [NeighbourSpec]) -> [Neighbour] {
        var taken = Set<Int>()
        return Side.allCases.map { side in
            let hash = hash(of: side, seed)
            var index = Int(hash % UInt64(towns.count))
            while !taken.insert(index).inserted { index = (index + 1) % towns.count }
            return neighbour(on: side, seed, towns[index])
        }
    }

    private static func hash(of side: Side, _ seed: Int32) -> UInt64 { mix(UInt64(UInt32(bitPattern: seed)) << 2 | UInt64(side.rawValue)) }

    private static func neighbour(on side: Side, _ seed: Int32, _ town: NeighbourSpec) -> Neighbour {
        let hash = hash(of: side, seed)
        return Neighbour(
            side: side, id: town.id, name: town.name, start: 2000 + Int((hash >> 16) % 8001), share: 50 + Int((hash >> 32) % 101),
            pays: town.pays, charges: town.charges, grudgeYears: town.grudgeYears)
    }

    /// Who is on each side, for the save, or nothing when they're those a city that doesn't say has.
    var recorded: [(side: Side, id: String, name: String)] {
        let first = Self.picked(by: seed, from: NeighbourSpec.first)
        return zip(all, first).allSatisfy { $0.id == $1.id && $0.name == $1.name } ? [] : all.map { ($0.side, $0.id, $0.name) }
    }

    /// Puts back who a save says is on each side, by the name they had then. The rest are those a city that doesn't say
    /// has. Each deals as its town does now, or as most do when there's no such town any more, as with its mod gone.
    func restore(_ recorded: [Side: (id: String, name: String)]) {
        all = Self.picked(by: seed, from: NeighbourSpec.first).map { first in
            let (id, name) = recorded[first.side] ?? (first.id, first.name)
            var town = towns.first { $0.id == id } ?? NeighbourSpec(id: id, name: name)
            town.name = name
            return Self.neighbour(on: first.side, seed, town)
        }
    }

    public func neighbour(_ side: Side) -> Neighbour { all[side.rawValue] }

    public func deal(with side: Side) -> Deal? { deals.first { $0.side == side } }

    /// Whether a neighbour won't deal for a while after the city broke a deal with it.
    public func holdsGrudge(_ side: Side, at step: Int) -> Bool { step < grudgeUntil[side.rawValue] }

    /// The step until which it won't.
    public func grudgeUntil(_ side: Side) -> Int { grudgeUntil[side.rawValue] }

    /// What runs off the map on one side.
    public func connections(to side: Side) -> Connections {
        (0..<Self.length(of: side, map)).reduce(into: []) { $0.formUnion(Self.network(at: $1, on: side, map)) }
    }

    /// Whether power can cross a side: a line runs off the map there, and it's joined to one of the city's plants.
    /// A brownout doesn't part them. A line that leads nowhere is no way to sell power, nor to bring any in.
    public func hasLiveLine(to side: Side) -> Bool {
        if let linesUp, linesUp.builtChanges == map.builtChanges { return linesUp.sides.contains(side) }
        let lines = Side.allCases.map { (side: $0, tiles: powerLines(on: $0)) }.filter { !$0.tiles.isEmpty }
        var sides: Set<Side> = []
        if !lines.isEmpty {
            let grid = PowerGrid.joinedToPlants(map, definitions: definitions)
            sides = Set(lines.filter { $0.tiles.contains { grid.hasPower($0.x, $0.y) } }.map(\.side))
        }
        linesUp = (sides, map.builtChanges)
        return sides.contains(side)
    }

    /// What runs on from a city to the one on a side of it, each tile of the border against the one
    /// across it.
    public static func joined(_ map: TileMap, _ side: Side, _ other: TileMap) -> Connections {
        (0..<min(length(of: side, map), length(of: side.opposite, other))).reduce(into: []) { joined, index in
            joined.formUnion(network(at: index, on: side, map).intersection(network(at: index, on: side.opposite, other)))
        }
    }

    /// Each tile along a side's edge that a road, rail, or power line runs off the map from.
    public func crossings(on side: Side, _ body: (_ x: Int, _ y: Int, _ what: Connections) -> Void) {
        for index in 0..<Self.length(of: side, map) {
            let what = Self.network(at: index, on: side, map)
            guard !what.isEmpty else { continue }
            let tile = Self.tile(at: index, on: side, map)
            body(tile.x, tile.y, what)
        }
    }

    /// The power lines along a side's edge.
    func powerLines(on side: Side) -> [(x: Int, y: Int)] {
        (0..<Self.length(of: side, map)).map { Self.tile(at: $0, on: side, map) }.filter { map[$0.x, $0.y].hasPowerLine }
    }

    // The tile that many along the edge, from the north or the west.
    private static func tile(at index: Int, on side: Side, _ map: TileMap) -> (x: Int, y: Int) {
        switch side {
        case .north: (index, 0)
        case .south: (index, map.height - 1)
        case .west: (0, index)
        case .east: (map.width - 1, index)
        }
    }

    private static func length(of side: Side, _ map: TileMap) -> Int { side == .north || side == .south ? map.width : map.height }

    private static func network(at index: Int, on side: Side, _ map: TileMap) -> Connections {
        let tile = tile(at: index, on: side, map)
        let state = map[tile.x, tile.y]
        var found: Connections = []
        if state.hasRoad { found.insert(.road) }
        if state.isRail { found.insert(.rail) }
        if state.hasPowerLine { found.insert(.power) }
        return found
    }

    /// What roads and rail to the neighbours add to demand each time it moves.
    func demandNudge() -> (residential: Int, commercial: Int, industrial: Int) {
        var (commercial, industrial) = (0, 0)
        for side in Side.allCases {
            let connections = connections(to: side)
            if connections.contains(.road) {
                commercial += Self.roadDemand
                industrial += Self.roadDemand
            }
            if connections.contains(.rail) { industrial += Self.railDemand }
        }
        return (0, commercial, industrial)
    }

    /// The power the deals and contracts bring in, or send out below zero. A deal's lines have to be
    /// joined to a plant still, and the region sees to a contract's.
    func powerTraded() -> Int {
        deals.filter { hasLiveLine(to: $0.side) }
            .reduce(0) { $0 + ($1.kind == .cityBuys ? $1.power : -$1.power) }
            + power.values.compactMap(\.contract).reduce(0) { $0 + ($1.terms.kind == .cityBuys ? $1.delivered : -$1.delivered) }
    }

    /// A year's money from the deals over lines still joined to a plant.
    func yearlyMoney() -> (income: Int, cost: Int) {
        var (income, cost) = (0, 0)
        for deal in deals where hasLiveLine(to: deal.side) {
            if deal.kind == .cityBuys { cost += deal.money } else { income += deal.money }
        }
        return (income, cost)
    }

    /// Ends the deals whose term is up. One that renews itself goes on, unless a real city has taken the neighbour's place.
    func expire(at step: Int) -> [Deal] {
        if renewsDeals {
            for index in deals.indices where step >= deals[index].endStep && nextDoor[deals[index].side] == nil {
                // From the day it was up, not the day it's noticed, unless that was longer ago than a whole term.
                let term = Self.termYears * CityCalendar.stepsPerYear
                deals[index].endStep = max(deals[index].endStep, step - term + 1) + term
            }
        }
        let ended = deals.filter { step >= $0.endStep }
        deals.removeAll { step >= $0.endStep }
        renewalsAsked.subtract(ended.map(\.side))
        return ended
    }

    /// A neighbour with a power line to the city offers to sell it power in a brownout, or to buy
    /// its spare. Those who could take turns, by `turn`, which goes up by one each time.
    func propose(population: Int, brownedOut: Bool, capacity: Int, used: Int, turn: Int = 0, at step: Int) -> Offer? {
        guard offer == nil, population >= Self.dealPopulation else { return nil }
        let spare = capacity - used
        let (kind, power): (DealKind, Int)
        if brownedOut {
            (kind, power) = (.cityBuys, Self.powerSold)
        } else if spare >= Self.leastSpare {
            (kind, power) = (.citySells, min(Self.mostBought, spare / 2 / 50 * 50))
        } else {
            return nil
        }
        let willing = Side.allCases.filter {
            nextDoor[$0] == nil && deal(with: $0) == nil && !holdsGrudge($0, at: step) && hasLiveLine(to: $0)
        }
        guard !willing.isEmpty else { return nil }
        offer = newOffer(willing[turn % willing.count], kind, power, at: step)
        return offer
    }

    /// What there is to tell of an offer.
    public func news(of offer: Offer) -> NeighbourNews {
        NeighbourNews(neighbour: neighbour(offer.side), kind: asksToRenew(offer.side) ? .renewal : .offer, deal: offer.kind, power: offer.power, money: offer.money)
    }

    /// Takes the offer off the table, whoever it was that let it go.
    func removeOffer() -> Offer? {
        defer { offer = nil }
        return offer
    }

    func breakDeal(with side: Side, at step: Int) -> Deal? {
        guard let index = deals.firstIndex(where: { $0.side == side }) else { return nil }
        renewalsAsked.remove(side)
        grudgeUntil[side.rawValue] = step + neighbour(side).grudgeYears * CityCalendar.stepsPerYear
        return deals.remove(at: index)
    }

    // SplitMix64's finaliser: the same number from the same seed, on every machine.
    private static func mix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
