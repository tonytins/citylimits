import CityLimitsFiles

/// Everything a city is at one moment, held in memory: what its file would hold, and what a file
/// can't, so it can be taken at any size and during a disaster. Two are equal when their cities
/// would run on the same. Which city it is isn't part of it.
public struct CitySnapshot: Equatable, Sendable {
    let body: CityBody
    /// The boxes' fields, by the boxes' names.
    let parts: [String: JSON]
    /// What a newer version left in the city's file: boxes, and fields in the ones this one knows.
    let keptBoxes: [CityContainer.Box]
    let keptFields: [String: NewerFields]
    // The city's money, which has no limit here and has 32 bits in a file.
    let funds: Int
    let floodCyclesLeft: Int
    let tornado: Tornado?
    let monster: Monster?
    /// Whether the city's money goes by the mayor's rating.
    let ratingCounts: Bool

    public init(of city: CitySimulation) {
        body = CityBody(of: city)
        parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        (keptBoxes, keptFields) = (city.keptBoxes, city.keptFields)
        funds = city.treasury.funds
        floodCyclesLeft = city.hazards.floodCyclesLeft
        (tornado, monster) = (city.menaces.tornado, city.menaces.monster)
        ratingCounts = city.definitions.economy.grant != nil
    }

    /// Another city just like the one it was taken of, with an id of its own.
    public func city(definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        let loaded = try CitySimulation.open(body, parts, fileName: "", definitions: definitions)
        let city = loaded.city
        (city.keptBoxes, city.keptFields) = (keptBoxes, keptFields)
        city.treasury.restore(funds)
        city.hazards.restoreFloodCyclesLeft(floodCyclesLeft)
        (city.menaces.tornado, city.menaces.monster) = (tornado, monster)
        return loaded
    }

    /// A number equal snapshots share, the same on every machine. What a newer version left, the
    /// mayor's name, and the mods the city has used aren't in it, since nothing in the city goes by them. Neither is
    /// the mayor's rating, unless there's a grant for it. It's compared with that of older versions too, in a region
    /// and its logs.
    var checksum: UInt64 {
        var hash = FNV1a()
        func add(_ numbers: [Int]) { for number in numbers { hash.add(number: UInt64(bitPattern: Int64(number))) } }
        add([body.width, body.height])
        for numbers in body.histories + [body.settings, body.map] { add(numbers) }
        for box in CityBoxes.all where box.name != CityBoxes.mods.name && (ratingCounts || box.name != CityBoxes.rating.name) {
            // The most people it's had follows from the rest, and no version before 1.0.702 knows it.
            guard var part = parts[box.name]?.without("mayor").without("mostPeople") else { continue }
            // Left out while there are none, as versions before 0.9.200 know of none.
            if part.field("turnedDown") == .array([]) { part = part.without("turnedDown") }
            // And the same for the upkeep of power plants and venues, before 0.9.919, and for loans, before 0.9.921.
            if part.field("loans") == .array([]) { part = part.without("loans") }
            // And for ordinances at levels, before 1.0.200.
            if part.field("ordinanceLevels") == .array([]) { part = part.without("ordinanceLevels") }
            // And for public services, before 1.0.306 and 1.0.400, mods' effects, before 1.0.604,
            // and for neighbours who asked to renew a deal, before 1.0.710, and who they are, before 1.0.715.
            for name in ["publicServiceFunding", "publicServicePay", "publicServices", "modEffects", "modPay", "renewalsAsked", "towns"] { part = part.without(name, when: .array([])) }
            // Numbers that are 0 without them, the last two for the power buildings make, before 1.0.506, and a grant, before 1.1.
            for name in ["powerCost", "venueCost", "powerFund", "venueFund", "loanCost", "loanMissed", "yearsBehind", "buildingCapacity", "grantIncome"] { part = part.without(name, when: .int(0)) }
            // And for deals that renew themselves, before 1.0.707.
            part = part.without("renewsDeals", when: .bool(false))
            for byte in "\(box.type)\(part.line())".utf8 { hash.add(byte) }
        }
        add([funds, floodCyclesLeft])
        // Each with whether it's there, so one can't pass for the other.
        add(tornado.map { [1, $0.x, $0.y, $0.frame, $0.movesLeft, $0.rising ? 1 : 0] } ?? [0])
        add(monster.map {
            [1, $0.x, $0.y, $0.frame, $0.destinationX, $0.destinationY, $0.homeX, $0.homeY, $0.step, $0.headingHome ? 1 : 0]
        } ?? [0])
        return hash.value
    }
}

extension JSON {
    /// This without a field that has nothing in it, here or in a group in it.
    fileprivate func without(_ name: String, when nothing: JSON) -> JSON {
        guard case .object(let fields) = self else { return self }
        return .object(fields.filter { $0.key != name || $0.value != nothing }.map { ($0.key, $0.value.without(name, when: nothing)) })
    }
}
