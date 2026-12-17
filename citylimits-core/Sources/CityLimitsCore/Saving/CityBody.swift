import CityLimitsFiles

/// The numbers a city keeps in the Micropolis city its file starts with, where Micropolis keeps
/// them: the histories, the settings, and the map.
enum CityBody {
    // Each setting's place in the block. Money, time, and the funding levels are 32 bits, in two.
    private static let residentsAt = 2, commerceAt = 3, industryAt = 4
    private static let residentialValveAt = 5, commercialValveAt = 6, industrialValveAt = 7
    private static let cityTimeAt = 8, crimeTrendAt = 10, pollutionTrendAt = 11
    private static let landValueAverageAt = 12, crimeAverageAt = 13, pollutionAverageAt = 14
    private static let fundsAt = 50, autoBulldozeAt = 52, autoBudgetAt = 53, autoGotoAt = 54, soundAt = 55
    private static let taxAt = 56, speedAt = 57, policeFundingAt = 58, fireFundingAt = 60, roadFundingAt = 62

    private static let wordMax = Int(Int16.max)
    private static let fullFundingFixed = 65536
    private static let fastSpeed = 3
    // Micropolis' cash flow history is centred on this, which is no gain and no loss.
    private static let noCashFlow = 128
    // The people each unit of Micropolis' populations stands for, as its evaluation counts them.
    private static let peoplePerResident = 20, peoplePerBusiness = 160

    // MARK: Writing

    /// A city as Micropolis keeps it. What CityLimits has no use for is set as Micropolis sets it
    /// in a new city, so the body opens there as it is. Throws during a disaster: the body would keep
    /// the fires and the flooding, but not how long the water rises, or a tornado or a monster.
    static func body(of city: CitySimulation) throws(FormatError) -> MicropolisBody {
        guard !city.holdsSaving else { throw FormatError("The city can't be saved during a disaster.") }
        let map = city.map
        guard map.width == MicropolisBody.width, map.height == MicropolisBody.height else {
            throw FormatError("A saved city is \(MicropolisBody.width) by \(MicropolisBody.height) tiles, and this one is \(map.width) by \(map.height).")
        }
        guard city.cityTime <= Int(Int32.max) else { throw FormatError("The city is too old to save: its file has no room for its date.") }

        func word(_ value: Int) -> Int { min(max(value, 0), wordMax) }
        func history(_ months: [Int]) -> [Int] {
            months.map(word) + Array(repeating: 0, count: MicropolisBody.historyLength - months.count)
        }
        func flat(_ value: Int) -> [Int] { Array(repeating: value, count: MicropolisBody.historyLength) }

        var settings = Array(repeating: 0, count: MicropolisBody.settingsLength)
        func setSigned(_ at: Int, _ value: Int) { settings[at] = Int(UInt16(bitPattern: Int16(clamping: value))) }
        func setLong(_ at: Int, _ value: Int) {
            let bits = Int(UInt32(bitPattern: Int32(clamping: value)))
            (settings[at], settings[at + 1]) = (bits >> 16, bits & 0xFFFF)
        }
        func setFunding(_ at: Int, _ percent: Int) {
            setLong(at, (percent * fullFundingFixed + CityBudget.fullFunding / 2) / CityBudget.fullFunding)
        }
        setSigned(residentsAt, city.census.residentPopulation / peoplePerResident)
        setSigned(commerceAt, city.census.commercialPopulation / peoplePerBusiness)
        setSigned(industryAt, city.census.industrialPopulation / peoplePerBusiness)
        setSigned(residentialValveAt, city.demand.residential)
        setSigned(commercialValveAt, city.demand.commercial)
        setSigned(industrialValveAt, city.demand.industrial)
        setLong(cityTimeAt, city.cityTime)
        for at in [crimeTrendAt, crimeAverageAt] { setSigned(at, city.maps.crimeAverage) }
        for at in [pollutionTrendAt, pollutionAverageAt] { setSigned(at, city.maps.pollutionAverage) }
        setSigned(landValueAverageAt, city.maps.landValueAverage)
        setLong(fundsAt, city.treasury.funds)
        for at in [autoBulldozeAt, autoBudgetAt, autoGotoAt, soundAt] { settings[at] = 1 }
        setSigned(taxAt, city.budget.taxRate)
        settings[speedAt] = fastSpeed
        setFunding(policeFundingAt, city.budget.policeFunding)
        setFunding(fireFundingAt, city.budget.fireFunding)
        setFunding(roadFundingAt, city.budget.roadFunding)

        return try MicropolisBody(
            histories: [
                history(city.census.residentialHistory), history(city.census.commercialHistory), history(city.census.industrialHistory),
                flat(0), flat(0), flat(noCashFlow),
            ],
            settings: settings, map: MicropolisTiles.words(map, city.hazards, city.traffic))
    }

    // MARK: Reading

    private static func signed(_ body: MicropolisBody, _ at: Int) -> Int { Int(Int16(truncatingIfNeeded: body.settings[at])) }
    private static func long(_ body: MicropolisBody, _ at: Int) -> Int { Int(Int32(truncatingIfNeeded: body.settings[at] << 16 | body.settings[at + 1])) }

    static func cityTime(_ body: MicropolisBody) -> Int { max(0, long(body, cityTimeAt)) }
    static func funds(_ body: MicropolisBody) -> Int { long(body, fundsAt) }

    /// The people in each kind of zone.
    static func populations(_ body: MicropolisBody) -> (residents: Int, commerce: Int, industry: Int) {
        (max(0, signed(body, residentsAt)) * peoplePerResident, max(0, signed(body, commerceAt)) * peoplePerBusiness,
         max(0, signed(body, industryAt)) * peoplePerBusiness)
    }

    /// Sets what a body holds over a save. Many real cities have leftovers in their settings, so
    /// a number out of range is put right rather than refused, as Micropolis does.
    static func lay(_ body: MicropolisBody, over save: JSON) -> JSON {
        func within(_ value: Int, _ limit: Int) -> JSON { .int(min(max(value, -limit), limit)) }
        func history(_ index: Int) -> JSON {
            .array(body.histories[index].prefix(CityCensus.historyMonths).map { .int(max(0, Int(Int16(truncatingIfNeeded: $0)))) })
        }
        func funding(_ at: Int) -> JSON {
            let fixed = long(body, at)
            guard (0...fullFundingFixed).contains(fixed) else { return .int(CityBudget.fullFunding) }
            return .int((fixed * CityBudget.fullFunding + fullFundingFixed / 2) / fullFundingFixed)
        }
        let tax = signed(body, taxAt)
        let taxRate = (0...CityBudget.maxTaxRate).contains(tax) ? tax : CityBudget.defaultTaxRate
        let people = populations(body)
        let changes: [(String, JSON)] = [
            ("cityTime", .int(cityTime(body))), ("tick", .int(cityTime(body) * CityCalendar.stepsPerCount)), ("funds", .int(funds(body))),
            ("budget.taxRate", .int(taxRate)), ("budget.taxEffect", .int(taxRate)),
            ("budget.roadFunding", funding(roadFundingAt)), ("budget.fireFunding", funding(fireFundingAt)),
            ("budget.policeFunding", funding(policeFundingAt)),
            ("census.residentPopulation", .int(people.residents)), ("census.commercialPopulation", .int(people.commerce)),
            ("census.industrialPopulation", .int(people.industry)),
            ("census.residentialHistory", history(0)), ("census.commercialHistory", history(1)), ("census.industrialHistory", history(2)),
            ("demand.residential", within(signed(body, residentialValveAt), CityDemand.residentialLimit)),
            ("demand.commercial", within(signed(body, commercialValveAt), CityDemand.businessLimit)),
            ("demand.industrial", within(signed(body, industrialValveAt), CityDemand.businessLimit)),
            ("cityMaps.landValueAverage", .int(min(max(signed(body, landValueAverageAt), 0), CityMaps.maxLandValue))),
        ]
        return changes.reduce(save) { $0.setting($1.0, to: $1.1) }
    }
}
