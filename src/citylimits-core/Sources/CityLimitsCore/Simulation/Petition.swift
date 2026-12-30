/// Something the mayor is asked for: by the city's residents, or by someone with a deal to offer.
public enum Petition: Hashable, Sendable {
    case ordinance(OrdinanceSpec)
    case taxCut(TaxCut)
    /// A building someone would put in the city for free.
    case deal(BuildingSpec, DealSpec)

    /// What a tax cut goes by where an ordinance has its id, so no ordinance can have it.
    public static let taxCutID = "taxCut"

    // An ordinance's id has no hyphen, so none can be taken for a deal.
    private static let dealPrefix = "deal-"

    /// What a building's deal goes by, such as `deal-tpaw-warehouse`.
    public static func dealID(of building: String) -> String { dealPrefix + building }

    /// The building a deal's id is for, or nil when it isn't one's.
    public static func buildingID(ofDeal id: String) -> String? {
        guard id.hasPrefix(dealPrefix) else { return nil }
        let building = String(id.dropFirst(dealPrefix.count))
        return SpecFormat.isValidId(building) ? building : nil
    }

    public var id: String {
        switch self {
        case .ordinance(let ordinance): ordinance.id
        case .taxCut: Self.taxCutID
        case .deal(let building, _): Self.dealID(of: building.id)
        }
    }

    /// When it's asked for, or nil for an ordinance nobody asks for.
    public var spec: PetitionSpec? {
        switch self {
        case .ordinance(let ordinance): ordinance.petition
        case .taxCut(let cut): cut.spec
        case .deal(_, let deal): deal.petition
        }
    }
}

/// What an answer to a petition takes off the mayor's rating, and which answer does.
public struct RatingCost: Hashable, Sendable {
    public let points: Int
    /// Whether it's for saying yes, or else for turning it down.
    public let isForAccepting: Bool
}

/// What came of a deal over a building.
public struct DealNews: Hashable, Sendable {
    public enum Kind: Sendable {
        /// The mayor placed the building.
        case agreed
        /// The mayor bulldozed it, and paid the fee.
        case backedOut
        /// A disaster destroyed it, which ends the deal at no cost.
        case lost
    }

    public var building: BuildingSpec
    public var kind: Kind
}

/// A cut in the tax rate, as the residents would have it.
public struct TaxCut: Hashable, Sendable {
    /// The highest rate that holds no demand back. Nobody asks for less than this.
    public static let lowTax = 7
    // How much they ask for at once, in percent.
    private static let points = 2

    public let from: Int
    public let to: Int
    public let spec: PetitionSpec

    /// Nil when taxes are already low.
    init?(from rate: Int, spec: PetitionSpec) {
        guard rate > Self.lowTax else { return nil }
        (from, to, self.spec) = (rate, max(Self.lowTax, rate - Self.points), spec)
    }

    /// What it does for demand, in an ordinance's units.
    public var effects: [OrdinanceEffect: Int] {
        let more = CityDemand.taxPush[to] - CityDemand.taxPush[from]
        return [.residentialDemand: more, .commercialDemand: more, .industrialDemand: more]
    }
}

extension CitySimulation {
    /// The tax cut residents would ask for now, or nil when taxes are low or nobody asks for one.
    var possibleTaxCut: TaxCut? { definitions.economy.taxCut.flatMap { TaxCut(from: budget.taxRate, spec: $0) } }

    /// The deals the city may take: each for a building that isn't there yet, in a city big enough
    /// to be asked for things, and not turned down. Whether one is pressing isn't asked, so that a
    /// mayor who's looking for a place for it still can when the trouble it came with is over.
    var openDeals: [Petition] {
        guard census.cityPopulation >= CityOrdinances.petitionPopulation else { return [] }
        return definitions.buildings.compactMap { building in
            guard let deal = building.deal, isUnlocked(building.id), !ordinances.turnedDown.contains(Petition.dealID(of: building.id)),
                !buildingTally.kinds.contains(building.id)
            else { return nil }
            return .deal(building, deal)
        }
    }

    /// What residents ask the mayor for now: the most wanted ordinance, or a tax cut when that's more pressing.
    var mostWanted: Petition? {
        guard census.cityPopulation >= CityOrdinances.petitionPopulation else { return nil }
        let ordinance = ordinances.mostWanted(population: census.cityPopulation, standing: standing(on:)).map(Petition.ordinance)
        let taxCut = ordinances.turnedDown.contains(Petition.taxCutID) ? nil : possibleTaxCut.map(Petition.taxCut)
        return mostPressing(of: [ordinance, taxCut].compactMap { $0 })
    }

    /// The deal the mayor is offered now. It's apart from what residents ask for, so an offer nobody
    /// answers keeps no petition of theirs waiting.
    var mostWantedDeal: Petition? { mostPressing(of: openDeals) }

    // The first of those as pressing as each other.
    private func mostPressing(of petitions: [Petition]) -> Petition? {
        var wanted: Petition?
        for petition in petitions {
            guard let spec = petition.spec, spec.limit.isMet(by: standing(on: spec.condition)), spec.priority > wanted?.spec?.priority ?? 0 else { continue }
            wanted = petition
        }
        return wanted
    }

    /// Turns down a deal that's open, and says whether it was.
    func declineDeal(_ id: String) -> Bool { openDeals.contains { $0.id == id } && ordinances.quiet(id) }

    /// Uses a tool, and sees to the deals it began or ended: placing a deal's building takes the
    /// deal, and bulldozing the last of them backs out, for its fee, after which it isn't offered again until as
    /// long has gone by as after a refusal. A stroke can be undone until time moves, but not one that
    /// a deal hangs on, nor what came before it: residents have had their say.
    func build(_ stroke: BuildStroke) -> BuildResult {
        let before = buildingTally.kinds
        var change: StrokeChange?
        let result = builder.apply(stroke) { change = self.change(planned: $0) }
        if let change { strokes.add(change, at: tickCount) }
        // The scenario editor makes no deals.
        guard result.changed, !builder.buildsForFree else { return result }
        if let change { tellOfBuildings(change.tiles.lazy.map { ($0.x, $0.y, $0.before, $0.after) }) }
        let after = buildingTally.kinds
        for building in definitions.buildings where building.deal != nil && before.contains(building.id) != after.contains(building.id) {
            strokes.clear()
            let isAgreed = after.contains(building.id)
            if isAgreed {
                rating.hold(-(building.deal?.rating ?? 0), on: .deals)
            } else {
                _ = ordinances.quiet(Petition.dealID(of: building.id))
            }
            onEvent?(.deal(DealNews(building: building, kind: isAgreed ? .agreed : .backedOut)))
        }
        return result
    }

    /// What an answer to a petition would take off the mayor's rating, or nil when neither would:
    /// residents mind their own being turned down, and some deals being taken.
    public func ratingCost(of petition: Petition) -> RatingCost? {
        let (points, topic): (Int, RatingTopic) = if case .deal(_, let deal) = petition { (-deal.rating, .deals) } else { (MayorRating.petitionPoints, .petitions) }
        let cost = rating.cost(of: points, on: topic)
        return cost > 0 ? RatingCost(points: cost, isForAccepting: topic == .deals) : nil
    }

    /// What a petition would earn the city in a year, or cost it below zero, at its size today.
    public func yearlyMoney(of petition: Petition) -> Int {
        switch petition {
        case .ordinance(let ordinance): return ordinance.yearlyMoney(population: census.cityPopulation)
        case .deal(let building, _): return building.money
        case .taxCut(let cut):
            func income(_ rate: Int) -> Int {
                CityBudget.taxIncome(population: demand.taxablePopulation, landValueAverage: maps.landValueAverage, rate: rate)
            }
            return income(cut.to) - income(cut.from)
        }
    }

    /// Cuts taxes to the rate the residents ask for, and says whether they ask for it. They don't
    /// ask again until as long has gone by as after a refusal.
    func cutTax(to rate: Int) -> Bool {
        guard possibleTaxCut?.to == rate, ordinances.quiet(Petition.taxCutID) else { return false }
        return budget.setTaxRate(rate)
    }
}
