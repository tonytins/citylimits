/// One year's money, estimated or settled.
public struct BudgetYear: Hashable, Sendable {
    public var taxRate: Int
    public var taxIncome: Int
    public var roadRequest: Int
    public var roadFunded: Int
    public var fireRequest: Int
    public var fireFunded: Int
    public var policeRequest: Int
    public var policeFunded: Int
    /// Whether the city couldn't pay all it funded, so something went unpaid.
    public var cut: Bool
    /// What the power plants cost, and the venues: the parks, stadiums, seaports, and airports.
    public var powerCost = 0
    public var venueCost = 0
    public var ordinanceIncome = 0
    public var ordinanceCost = 0
    /// What the deals with neighbours, and the definitions' buildings, earned and cost.
    public var dealIncome = 0
    public var dealCost = 0
    /// What the year's rating earned, all of it as the year is settled.
    public var grantIncome = 0
    /// What was paid on the loans, and what was due on them and wasn't, from this year or before.
    public var loanCost = 0
    public var loanMissed = 0

    /// What each public service's buildings cost at full funding, and what they were paid, for those that
    /// cost something. A year that's over has only what was paid.
    public var publicServices: [PublicServicePay] = []

    public struct PublicServicePay: Hashable, Sendable {
        public var service: String
        public var request: Int
        public var funded: Int
    }

    /// What the mods' effects earned and cost, a line for each that did.
    public var mods: [ModPay] = []

    public struct ModPay: Hashable, Sendable {
        /// Whose line it is, by the mod's id and the effect's. It's the same one all year, whatever it's called.
        public struct Line: Hashable, Sendable {
            public var mod: String
            public var id: String
        }

        public var mod: String
        public var id: String
        public var name: String
        public var income: Int
        public var cost: Int

        public var line: Line { Line(mod: mod, id: id) }
    }

    public var modIncome: Int { mods.reduce(0) { $0 + $1.income } }
    public var modCost: Int { mods.reduce(0) { $0 + $1.cost } }

    /// What the public services were paid between them.
    public var publicServiceCost: Int { publicServices.reduce(0) { $0 + $1.funded } }

    public var expenses: Int { roadFunded + fireFunded + policeFunded + publicServiceCost + powerCost + venueCost + ordinanceCost + dealCost + modCost + loanCost }
    public var income: Int { taxIncome + ordinanceIncome + dealIncome + grantIncome + modIncome }
    public var cashFlow: Int { income - expenses }
    public var isDeficit: Bool { expenses > income }
    public var needsAttention: Bool { trouble != nil }

    /// The worst of what went wrong with the year, or nil for one that went well.
    public var trouble: BudgetTrouble? {
        if cut { return .cut }
        if loanMissed > 0 { return .loanMissed }
        return isDeficit ? .overspent : nil
    }

    /// Whether the year went worse than the one before, which may not have gone badly at all.
    public func isWorse(than before: BudgetTrouble?) -> Bool {
        guard let trouble else { return false }
        return before.map { trouble > $0 } ?? true
    }
}

/// What can go wrong with a year's money, from bad to worst.
public enum BudgetTrouble: Int, Comparable, Sendable {
    /// The city spent more than it made.
    case overspent
    /// A loan went unpaid.
    case loanMissed
    /// The money ran out, and what it pays for was cut.
    case cut

    public static func < (lhs: BudgetTrouble, rhs: BudgetTrouble) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// What a mayor sets in the budget: the tax rate, and the funding of roads, fire, police, and the public
/// services, all in percent.
public struct BudgetLevels: Hashable, Sendable {
    public var taxRate: Int
    public var roads: Int
    public var fire: Int
    public var police: Int
    // The public services not at full funding, by id.
    private var publicServices: [String: Int]

    public init(taxRate: Int, roads: Int, fire: Int, police: Int, publicServices: [String: Int] = [:]) {
        (self.taxRate, self.roads, self.fire, self.police, self.publicServices) = (taxRate, roads, fire, police, publicServices)
    }

    /// A public service's funding, by its id.
    public subscript(publicService id: String) -> Int {
        get { publicServices[id] ?? CityBudget.fullFunding }
        set { publicServices[id] = newValue == CityBudget.fullFunding ? nil : newValue }
    }
}

/// How the year is going: what has been set aside of it, and what it comes to if the city stays as it is.
public struct BudgetOutlook: Hashable, Sendable {
    public var soFar: BudgetYear
    public var yearEnd: BudgetYear
    /// The treasury once the year is settled, with what power contracts pay until then.
    public var fundsAtYearEnd: Int
}

/// The city's taxes and upkeep, as Micropolis keeps them at Easy: a 48th of a full-year estimate
/// is set aside each count, and the year settles into the treasury once a year. The upkeep of power
/// plants and venues is CityLimits' own, and so are the ordinances, the deals, the mods' effects, and the loans, which are
/// paid from what's left as the year is settled.
public final class CityBudget {
    public static let defaultTaxRate = 7
    public static let maxTaxRate = 20
    public static let fullFunding = 100
    public static let countsPerYear = CityCalendar.countsPerYear
    /// How well funded roads are, at full funding.
    public static let fullRoadEffect = 32
    /// How well funded a service is, at full funding.
    public static let fullServiceEffect = 1000

    // Tax income is population times average land value over this, times the tax rate, times
    // Easy's factor; road upkeep is the road count times Easy's factor. They are Micropolis'.
    private static let landValueDivisor = 120
    private static let easyTaxFactor = 1.4
    private static let easyRoadFactor = 0.7

    private let fireStationUpkeep: Int
    private let policeStationUpkeep: Int

    // The year so far, in full-year estimates added up once a count.
    var taxFund = 0
    var roadFund = 0
    var fireFund = 0
    var policeFund = 0
    var powerFund = 0
    var venueFund = 0
    var ordinanceIncomeFund = 0
    var ordinanceCostFund = 0
    var dealIncomeFund = 0
    var dealCostFund = 0
    /// What each public service has been paid of the year so far, by id.
    var publicServiceFunds: [String: Int] = [:]
    /// What the mods' effects have earned and cost of the year so far.
    var modFunds: [BudgetYear.ModPay] = []
    var cutThisYear = false
    public internal(set) var loans = CityLoans()

    public internal(set) var taxRate = CityBudget.defaultTaxRate
    public internal(set) var roadFunding = CityBudget.fullFunding
    public internal(set) var fireFunding = CityBudget.fullFunding
    public internal(set) var policeFunding = CityBudget.fullFunding
    /// The funding of the public services not at full, in percent, by id. One the definitions don't
    /// have, as when its mod isn't installed, is saved again.
    var publicServiceFunding: [String: Int] = [:]
    /// The tax rate in force, which demand reads; it takes a change at the next count.
    public internal(set) var taxEffect = CityBudget.defaultTaxRate
    public internal(set) var roadEffect = CityBudget.fullRoadEffect
    public internal(set) var fireEffect = CityBudget.fullServiceEffect
    public internal(set) var policeEffect = CityBudget.fullServiceEffect
    /// How well the public services short of full funding are funded, by id.
    var publicServiceEffects: [String: Int] = [:]
    /// What the mayor has set.
    public var levels: BudgetLevels { BudgetLevels(taxRate: taxRate, roads: roadFunding, fire: fireFunding, police: policeFunding, publicServices: publicServiceFunding) }
    public internal(set) var lastYear: BudgetYear?
    public internal(set) var estimated: BudgetYear?

    public init(fireStationUpkeep: Int = 100, policeStationUpkeep: Int = 100) {
        precondition(fireStationUpkeep >= 0 && policeStationUpkeep >= 0, "upkeep is never negative")
        self.fireStationUpkeep = fireStationUpkeep
        self.policeStationUpkeep = policeStationUpkeep
    }

    /// Sets the tax rate, and says whether it was in range.
    @discardableResult
    func setTaxRate(_ rate: Int) -> Bool {
        guard (0...Self.maxTaxRate).contains(rate) else { return false }
        taxRate = rate
        return true
    }

    /// Sets the funding of roads, fire, and police, each in percent, and says whether they were
    /// all in range.
    @discardableResult
    func setFunding(roads: Int, fire: Int, police: Int) -> Bool {
        let range = 0...Self.fullFunding
        guard range.contains(roads), range.contains(fire), range.contains(police) else { return false }
        (roadFunding, fireFunding, policeFunding) = (roads, fire, police)
        return true
    }

    /// How well funded a public service is, in percent.
    public func funding(ofPublicService id: String) -> Int { publicServiceFunding[id] ?? Self.fullFunding }

    /// How well a public service is funded, out of `fullServiceEffect`, as of the last count.
    func effect(ofPublicService id: String) -> Int { publicServiceEffects[id] ?? Self.fullServiceEffect }

    /// Sets a public service's funding, in percent, and says whether it was in range.
    func setFunding(ofPublicService id: String, _ percent: Int) -> Bool {
        guard (0...Self.fullFunding).contains(percent) else { return false }
        publicServiceFunding[id] = percent == Self.fullFunding ? nil : percent
        return true
    }

    /// What a full year of taxes would bring in at a rate.
    static func taxIncome(population: Int, landValueAverage: Int, rate: Int) -> Int {
        // As in Micropolis, the population and land value are divided as whole numbers first.
        round(Double(population * landValueAverage / landValueDivisor * rate) * easyTaxFactor)
    }

    /// What a full year would bring in and cost at today's numbers, at the levels set or at others.
    public func estimate(
        at others: BudgetLevels? = nil,
        population: Int, landValueAverage: Int, roadTiles: Int, fireStations: Int, policeStations: Int, funds: Int,
        powerUpkeep: Int = 0, venueUpkeep: Int = 0,
        ordinanceIncome: Int = 0, ordinanceCost: Int = 0, dealIncome: Int = 0, dealCost: Int = 0,
        publicServices: [(service: String, upkeep: Int)] = [], mods: [BudgetYear.ModPay] = []
    ) -> BudgetYear {
        let levels = others ?? self.levels
        let taxIncome = Self.taxIncome(population: population, landValueAverage: landValueAverage, rate: levels.taxRate)
        let roadRequest = Self.round(Double(roadTiles) * Self.easyRoadFactor)
        let fireRequest = fireStationUpkeep * fireStations
        let policeRequest = policeStationUpkeep * policeStations

        let modIncome = mods.reduce(0) { $0 + $1.income }
        // The money there is pays roads first, then fire, then police; the rest goes unpaid.
        // CityLimits' own come after them: public services, power plants, venues, ordinances, deals, and mods' effects. The last
        // three earn with the taxes. A plant or a venue that goes unpaid runs on as it was.
        var available = max(0, funds + taxIncome + ordinanceIncome + dealIncome + modIncome)
        var cut = false
        // The loans are paid from what's left. Once the city has been behind for years, they have a
        // share of its income first of all.
        let loansDue = loans.due()
        let paidFirst = min(loansDue, available, loans.paidFirst(ofIncome: taxIncome + ordinanceIncome + dealIncome + modIncome))
        available -= paidFirst
        func pay(_ wanted: Int) -> Int {
            if cut { return 0 }
            if wanted <= available {
                available -= wanted
                return wanted
            }
            defer { available = 0 }
            cut = true
            return available
        }
        let roadFunded = pay(Self.round(Double(roadRequest * levels.roads) / 100))
        let fireFunded = pay(Self.round(Double(fireRequest * levels.fire) / 100))
        let policeFunded = pay(Self.round(Double(policeRequest * levels.police) / 100))
        let servicesPaid = publicServices.map { service, upkeep in
            BudgetYear.PublicServicePay(
                service: service, request: upkeep, funded: pay(Self.round(Double(upkeep * levels[publicService: service]) / 100)))
        }
        let powerPaid = pay(powerUpkeep)
        let venuesPaid = pay(venueUpkeep)
        let ordinancesPaid = pay(ordinanceCost)
        let dealsPaid = pay(dealCost)
        let modsPaid = mods.map { line in
            var line = line
            line.cost = pay(line.cost)
            return line
        }
        let loanCost = paidFirst + min(loansDue - paidFirst, available)

        return BudgetYear(
            taxRate: levels.taxRate, taxIncome: taxIncome, roadRequest: roadRequest, roadFunded: roadFunded,
            fireRequest: fireRequest, fireFunded: fireFunded, policeRequest: policeRequest, policeFunded: policeFunded,
            cut: cut, powerCost: powerPaid, venueCost: venuesPaid, ordinanceIncome: ordinanceIncome, ordinanceCost: ordinancesPaid, dealIncome: dealIncome, dealCost: dealsPaid,
            loanCost: loanCost, loanMissed: loansDue - loanCost, publicServices: servicesPaid, mods: modsPaid)
    }

    /// Sets a count's share of an estimate aside, and puts its funding into effect.
    public func accrue(_ estimate: BudgetYear) {
        taxFund += estimate.taxIncome
        roadFund += estimate.roadFunded
        fireFund += estimate.fireFunded
        policeFund += estimate.policeFunded
        for paid in estimate.publicServices { publicServiceFunds[paid.service, default: 0] += paid.funded }
        powerFund += estimate.powerCost
        venueFund += estimate.venueCost
        ordinanceIncomeFund += estimate.ordinanceIncome
        ordinanceCostFund += estimate.ordinanceCost
        dealIncomeFund += estimate.dealIncome
        dealCostFund += estimate.dealCost
        modFunds = Self.adding(estimate.mods, to: modFunds)
        cutThisYear = cutThisYear || estimate.cut
        estimated = estimate

        taxEffect = estimate.taxRate
        roadEffect = Self.effect(estimate.roadFunded, estimate.roadRequest, Self.fullRoadEffect)
        fireEffect = Self.effect(estimate.fireFunded, estimate.fireRequest, Self.fullServiceEffect)
        policeEffect = Self.effect(estimate.policeFunded, estimate.policeRequest, Self.fullServiceEffect)
        publicServiceEffects = [:]
        for paid in estimate.publicServices where paid.funded < paid.request {
            publicServiceEffects[paid.service] = Self.effect(paid.funded, paid.request, Self.fullServiceEffect)
        }
    }

    /// The year so far, or what it comes to after `counts` more at an estimate, which is what
    /// settling it then would give, but for the loans. `lasting` is how many counts the mods' effects that end have left.
    func year(after counts: Int = 0, at estimate: BudgetYear? = nil, lasting: [BudgetYear.ModPay.Line: Int] = [:]) -> BudgetYear {
        func share(_ fund: Int, _ line: KeyPath<BudgetYear, Int>) -> Int {
            (fund + (estimate?[keyPath: line] ?? 0) * counts) / Self.countsPerYear
        }
        let paid = Dictionary((estimate?.publicServices ?? []).map { ($0.service, $0.funded) }, uniquingKeysWith: +)
        let services = Set(publicServiceFunds.keys).union(paid.keys).sorted().map { id in
            BudgetYear.PublicServicePay(
                service: id, request: 0, funded: (publicServiceFunds[id, default: 0] + paid[id, default: 0] * counts) / Self.countsPerYear)
        }
        let mods = Self.adding(estimate?.mods ?? [], times: { min(counts, lasting[$0.line] ?? counts) }, to: modFunds).map { fund in
            var line = fund
            (line.income, line.cost) = (fund.income / Self.countsPerYear, fund.cost / Self.countsPerYear)
            return line
        }
        return BudgetYear(
            taxRate: estimate?.taxRate ?? taxEffect, taxIncome: share(taxFund, \.taxIncome), roadRequest: 0, roadFunded: share(roadFund, \.roadFunded),
            fireRequest: 0, fireFunded: share(fireFund, \.fireFunded), policeRequest: 0, policeFunded: share(policeFund, \.policeFunded),
            cut: cutThisYear || estimate?.cut == true, powerCost: share(powerFund, \.powerCost), venueCost: share(venueFund, \.venueCost),
            ordinanceIncome: share(ordinanceIncomeFund, \.ordinanceIncome), ordinanceCost: share(ordinanceCostFund, \.ordinanceCost),
            dealIncome: share(dealIncomeFund, \.dealIncome), dealCost: share(dealCostFund, \.dealCost),
            publicServices: services, mods: mods)
    }

    // A line keeps its place, and goes by the last name it had.
    private static func adding(
        _ lines: [BudgetYear.ModPay], times counts: (BudgetYear.ModPay) -> Int = { _ in 1 }, to funds: [BudgetYear.ModPay]
    ) -> [BudgetYear.ModPay] {
        var sum = funds
        for line in lines {
            var added = line
            (added.income, added.cost) = (line.income * counts(line), line.cost * counts(line))
            if let index = sum.firstIndex(where: { $0.line == line.line }) {
                (added.income, added.cost) = (added.income + sum[index].income, added.cost + sum[index].cost)
                sum[index] = added
            } else {
                sum.append(added)
            }
        }
        return sum
    }

    /// A year as it's settled with this much in the treasury, its loan payments made or missed.
    /// `countingNew` has the loans taken this year pay too.
    func withLoans(_ year: BudgetYear, funds: Int, countingNew: Bool = false) -> BudgetYear {
        var year = year
        let due = loans.due(countingNew: countingNew)
        let paidFirst = min(loans.paidFirst(ofIncome: year.income), funds + year.income)
        year.loanCost = max(0, min(due, max(paidFirst, funds + year.cashFlow)))
        year.loanMissed = due - year.loanCost
        return year
    }

    /// Settles the year into the treasury and starts the next. Gives what came of the loans too.
    @discardableResult
    public func settle(into treasury: Treasury, grant: Int = 0) -> (year: BudgetYear, loans: LoanYear) {
        var year = year()
        year.grantIncome = grant
        year = withLoans(year, funds: treasury.funds)
        let settled = loans.settle(paid: year.loanCost)
        treasury.settle(year.cashFlow)
        (taxFund, roadFund, fireFund, policeFund, cutThisYear) = (0, 0, 0, 0, false)
        (powerFund, venueFund, ordinanceIncomeFund, ordinanceCostFund, dealIncomeFund, dealCostFund) = (0, 0, 0, 0, 0, 0)
        (publicServiceFunds, modFunds) = ([:], [])
        lastYear = year
        return (year, settled)
    }

    private static func effect(_ funded: Int, _ request: Int, _ full: Int) -> Int {
        request == 0 ? full : Int((Double(full) * Double(funded) / Double(request)).rounded(.down))
    }

    // Micropolis rounds halves up.
    private static func round(_ value: Double) -> Int { Int((value + 0.5).rounded(.down)) }
}
