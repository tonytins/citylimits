/// Something a city's residents ask the mayor for.
public enum Petition: Hashable, Sendable {
    case ordinance(OrdinanceSpec)
    case taxCut(TaxCut)

    /// What a tax cut goes by where an ordinance has its id, so no ordinance can have it.
    public static let taxCutID = "taxCut"

    public var id: String {
        switch self {
        case .ordinance(let ordinance): ordinance.id
        case .taxCut: Self.taxCutID
        }
    }

    /// When it's asked for, or nil for an ordinance nobody asks for.
    public var spec: PetitionSpec? {
        switch self {
        case .ordinance(let ordinance): ordinance.petition
        case .taxCut(let cut): cut.spec
        }
    }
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

    /// What residents ask for now: the most wanted ordinance, or a tax cut when that's more pressing.
    var mostWanted: Petition? {
        let ordinance = ordinances.mostWanted(population: census.cityPopulation, standing: standing(on:))
        guard census.cityPopulation >= CityOrdinances.petitionPopulation, !ordinances.turnedDown.contains(Petition.taxCutID),
            let cut = possibleTaxCut, cut.spec.limit.isMet(by: standing(on: cut.spec.condition)),
            cut.spec.priority > ordinance?.petition?.priority ?? 0
        else { return ordinance.map(Petition.ordinance) }
        return .taxCut(cut)
    }

    /// What a petition would earn the city in a year, or cost it below zero, at its size today.
    public func yearlyMoney(of petition: Petition) -> Int {
        switch petition {
        case .ordinance(let ordinance): return ordinance.yearlyMoney(population: census.cityPopulation)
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
