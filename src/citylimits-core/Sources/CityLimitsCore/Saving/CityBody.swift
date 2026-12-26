import CityLimitsFiles

/// The numbers a city keeps in the Micropolis city its file starts with, where Micropolis keeps
/// them: the histories, the settings, and the map. Micropolis' own are always 120 by 100 tiles;
/// these can be any size.
struct CityBody: Equatable, Sendable {
    let width: Int
    let height: Int
    let histories: [[Int]]
    let settings: [Int]
    let map: [Int]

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

    /// A city as Micropolis keeps it, for a file. Throws during a disaster: it would keep the fires
    /// and the flooding, but not how long the water rises, or a tornado or a monster.
    static func micropolis(_ city: CitySimulation) throws(FormatError) -> MicropolisBody {
        guard !city.holdsSaving else { throw FormatError("The city can't be saved during a disaster.") }
        let map = city.map
        guard map.width == MicropolisBody.width, map.height == MicropolisBody.height else {
            throw FormatError("A saved city is \(MicropolisBody.width) by \(MicropolisBody.height) tiles, and this one is \(map.width) by \(map.height).")
        }
        guard city.cityTime <= Int(Int32.max) else { throw FormatError("The city is too old to save: its file has no room for its date.") }
        let body = CityBody(of: city)
        return try MicropolisBody(histories: body.histories, settings: body.settings, map: body.map)
    }

    /// What CityLimits has no use for is set as Micropolis sets it in a new city, so it opens
    /// there as it is.
    init(of city: CitySimulation) {
        func word(_ value: Int) -> Int { min(max(value, 0), Self.wordMax) }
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
            setLong(at, (percent * Self.fullFundingFixed + CityBudget.fullFunding / 2) / CityBudget.fullFunding)
        }
        setSigned(Self.residentsAt, city.census.residentPopulation / Self.peoplePerResident)
        setSigned(Self.commerceAt, city.census.commercialPopulation / Self.peoplePerBusiness)
        setSigned(Self.industryAt, city.census.industrialPopulation / Self.peoplePerBusiness)
        setSigned(Self.residentialValveAt, city.demand.residential)
        setSigned(Self.commercialValveAt, city.demand.commercial)
        setSigned(Self.industrialValveAt, city.demand.industrial)
        setLong(Self.cityTimeAt, city.cityTime)
        for at in [Self.crimeTrendAt, Self.crimeAverageAt] { setSigned(at, city.maps.crimeAverage) }
        for at in [Self.pollutionTrendAt, Self.pollutionAverageAt] { setSigned(at, city.maps.pollutionAverage) }
        setSigned(Self.landValueAverageAt, city.maps.landValueAverage)
        setLong(Self.fundsAt, city.treasury.funds)
        for at in [Self.autoBulldozeAt, Self.autoBudgetAt, Self.autoGotoAt, Self.soundAt] { settings[at] = 1 }
        setSigned(Self.taxAt, city.budget.taxRate)
        settings[Self.speedAt] = Self.fastSpeed
        setFunding(Self.policeFundingAt, city.budget.policeFunding)
        setFunding(Self.fireFundingAt, city.budget.fireFunding)
        setFunding(Self.roadFundingAt, city.budget.roadFunding)

        (width, height) = (city.map.width, city.map.height)
        histories = [
            history(city.census.residentialHistory), history(city.census.commercialHistory), history(city.census.industrialHistory),
            flat(0), flat(0), flat(Self.noCashFlow),
        ]
        self.settings = settings
        map = MicropolisTiles.words(city.map, city.hazards, city.traffic)
    }

    // MARK: Reading

    init(_ body: MicropolisBody) {
        (width, height) = (MicropolisBody.width, MicropolisBody.height)
        (histories, settings, map) = (body.histories, body.settings, body.map)
    }

    private func signed(_ at: Int) -> Int { Int(Int16(truncatingIfNeeded: settings[at])) }
    private func long(_ at: Int) -> Int { Int(Int32(truncatingIfNeeded: settings[at] << 16 | settings[at + 1])) }

    var cityTime: Int { max(0, long(Self.cityTimeAt)) }
    var funds: Int { long(Self.fundsAt) }

    /// The people in each kind of zone.
    var residents: Int { max(0, signed(Self.residentsAt)) * Self.peoplePerResident }
    var commerce: Int { max(0, signed(Self.commerceAt)) * Self.peoplePerBusiness }
    var industry: Int { max(0, signed(Self.industryAt)) * Self.peoplePerBusiness }

    /// Puts what it holds, but for the map, on a city that has just been made with that map. Many
    /// real cities have leftovers in their settings, so a number out of range is put right rather
    /// than refused, as Micropolis does.
    func lay(on city: CitySimulation) {
        func within(_ at: Int, _ limit: Int) -> Int { min(max(signed(at), -limit), limit) }
        func history(_ index: Int) -> [Int] {
            histories[index].prefix(CityCensus.historyMonths).map { max(0, Int(Int16(truncatingIfNeeded: $0))) }
        }
        func funding(_ at: Int) -> Int {
            let fixed = long(at)
            guard (0...Self.fullFundingFixed).contains(fixed) else { return CityBudget.fullFunding }
            return (fixed * CityBudget.fullFunding + Self.fullFundingFixed / 2) / Self.fullFundingFixed
        }
        city.cityTime = cityTime
        city.tickCount = cityTime * CityCalendar.stepsPerCount
        city.treasury.restore(funds)

        let tax = signed(Self.taxAt)
        city.budget.taxRate = (0...CityBudget.maxTaxRate).contains(tax) ? tax : CityBudget.defaultTaxRate
        city.budget.taxEffect = city.budget.taxRate
        city.budget.roadFunding = funding(Self.roadFundingAt)
        city.budget.fireFunding = funding(Self.fireFundingAt)
        city.budget.policeFunding = funding(Self.policeFundingAt)

        (city.census.residentPopulation, city.census.commercialPopulation, city.census.industrialPopulation) = (residents, commerce, industry)
        city.census.countPeople()
        city.census.residentialHistory = history(0)
        city.census.commercialHistory = history(1)
        city.census.industrialHistory = history(2)

        city.demand.residential = within(Self.residentialValveAt, CityDemand.residentialLimit)
        city.demand.commercial = within(Self.commercialValveAt, CityDemand.businessLimit)
        city.demand.industrial = within(Self.industrialValveAt, CityDemand.businessLimit)
        city.maps.landValueAverage = min(max(signed(Self.landValueAverageAt), 0), CityMaps.maxLandValue)
    }
}
