import Testing

@testable import CityLimitsCore

/// The rules behind stations, funding, and the ports, each on its own, with the C# build's numbers.
/// `SimulationParityTests` holds whole cities to them.
struct ServiceTests {
    private static func city(size: Int = 48) -> CitySimulation {
        CitySimulation(map: TileMap(width: size, height: size, terrain: Array(repeating: .grass, count: size * size)), seed: 1, funds: 1_000_000)
    }

    // Stops a step short of the next count, which starts counting afresh.
    private static func run(_ city: CitySimulation, counts: Int) {
        for _ in 0..<counts * CityCalendar.stepsPerCount - 1 { city.tick() }
    }

    /// A station in the middle of a city, with a plant and a road beside it, or without either.
    private static func station(_ action: BuildAction, isPowered: Bool = true, isServed: Bool = true, funding: Int = 100) -> CitySimulation {
        let city = city()
        city.builder.apply(action, 20, 20)
        if isPowered { city.builder.apply(.coalPowerPlant, 23, 20) }
        if isServed {
            var road = BuildStroke(.road, 18, 22)
            road.drag(to: 21, 22)
            city.builder.apply(road)
        }
        city.budget.setFunding(roads: 100, fire: funding, police: funding)
        return city
    }

    // MARK: Cover

    /// One block of 1000, smoothed three times: 500, 312, then 218, and the block beside it 125, 125, then 111.
    @Test func aStationsCoverFadesWithDistanceAsMicropolisDoes() {
        let fire = Self.station(.fireStation)
        Self.run(fire, counts: 2)
        #expect(fire.services.fireStations == 1 && fire.services.policeStations == 0)
        #expect(fire.services.fireCoverage(20, 20) == 218 && fire.services.fireCoverage(28, 20) == 111)
        #expect(fire.services.fireCoverage(20, 28) == 111 && (1..<111).contains(fire.services.fireCoverage(36, 20)))
        #expect(fire.services.fireCoverage(4, 44) == 0 && fire.services.policeCoverage(20, 20) == 0)
        #expect(fire.services.fireCoverage(-1, 20) == 0 && fire.services.fireCoverage(20, 48) == 0)

        let police = Self.station(.policeStation)
        Self.run(police, counts: 2)
        #expect(police.services.policeCoverage(20, 20) == 218 && police.services.fireCoverage(20, 20) == 0)
    }

    @Test(arguments: [(true, false, 100, 500), (false, true, 100, 500), (false, false, 100, 250), (true, true, 50, 500), (true, false, 50, 250), (true, true, 0, 0)])
    func noPowerNoRoadAndLessMoneyEachCutAStationsCover(isPowered: Bool, isServed: Bool, funding: Int, strength: Int) {
        let city = Self.station(.fireStation, isPowered: isPowered, isServed: isServed, funding: funding)
        Self.run(city, counts: 3)
        #expect(city.services.fireRaw.max() == strength)
        // The same smoothing as a station at its best, whole numbers and all.
        let expected = [500: 108, 250: 53, 0: 0]
        #expect(abs(city.services.fireCoverage(20, 20) - (expected[strength] ?? -100)) <= 2)
    }

    @Test func stationsInOneBlockAddUp() {
        let services = ServiceCoverage(map: Self.city().map)
        for _ in 0..<2 { services.addStation(20, 20, use: .policeStation, fundingEffect: 1000, powered: true, served: true) }
        services.spreadPolice()
        #expect(services.policeStations == 2 && services.policeCoverage(20, 20) == 437)
        services.startCount()
        #expect(services.policeStations == 0 && services.policeCoverage(20, 20) == 437)
        services.spreadPolice()
        #expect(services.policeCoverage(20, 20) == 0)
    }

    // MARK: Funding

    @Test func fundingScalesWhatIsPaid() {
        let budget = CityBudget()
        budget.setFunding(roads: 50, fire: 100, police: 25)
        let year = budget.estimate(population: 0, landValueAverage: 0, roadTiles: 20, fireStations: 2, policeStations: 3, funds: 10_000)
        #expect(year.roadRequest == 14 && year.roadFunded == 7)
        #expect(year.fireRequest == 200 && year.fireFunded == 200)
        #expect(year.policeRequest == 300 && year.policeFunded == 75)
        #expect(!year.cut)
        budget.accrue(year)
        #expect(budget.roadEffect == 16 && budget.fireEffect == 1000 && budget.policeEffect == 250)
    }

    @Test(arguments: [(30, 30, 0, 0), (120, 70, 50, 0), (200, 70, 100, 30)])
    func shortMoneyGoesToRoadsThenFireThenPolice(funds: Int, roads: Int, fire: Int, police: Int) {
        let budget = CityBudget()
        let year = budget.estimate(population: 0, landValueAverage: 0, roadTiles: 100, fireStations: 1, policeStations: 1, funds: funds)
        #expect(year.cut && year.roadFunded == roads && year.fireFunded == fire && year.policeFunded == police)
        budget.accrue(year)
        #expect(budget.fireEffect == fire * 10 && budget.policeEffect == police * 10)
    }

    /// A city with none of a service isn't short of it.
    @Test func whatNeedsNoMoneyIsFullyFunded() {
        let budget = CityBudget()
        budget.setFunding(roads: 0, fire: 0, police: 0)
        budget.accrue(budget.estimate(population: 0, landValueAverage: 0, roadTiles: 0, fireStations: 0, policeStations: 1, funds: 0))
        #expect(budget.roadEffect == CityBudget.fullRoadEffect && budget.fireEffect == CityBudget.fullServiceEffect && budget.policeEffect == 0)
    }

    // MARK: The stadium and the ports

    // Runs to the step that weighs what the city lacks, which comes round once in 64 counts, with
    // the census counted as given, and says what the city was told.
    private static func weigh(_ city: CitySimulation, at count: Int, residential: Int = 0, commercial: Int = 0, industrial: Int = 0) -> [CityMessage] {
        while !(city.cityTime % 64 == count && city.tickCount % CityCalendar.stepsPerCount == 9) { city.tick() }
        (city.census.residential, city.census.commercial, city.census.industrial) = (residential, commercial, industrial)
        var heard: [CityMessage] = []
        city.onEvent = { if case .message(let message) = $0 { heard.append(message) } }
        city.tick()
        return heard
    }

    /// Each is wanted once the city is past its size, and not at it, and one standing answers it.
    @Test func aCityPastItsSizeIsHeldBackUntilItBuildsWhatItLacks() {
        let wants: [(BuildAction, count: Int, size: Int, CityMessage, DemandCaps)] = [
            (.stadium, 26, 500, .needStadium, .residential), (.seaport, 28, 70, .needSeaport, .industrial), (.airport, 30, 100, .needAirport, .commercial),
        ]
        func weigh(_ city: CitySimulation, _ cap: DemandCaps, at count: Int, _ size: Int) -> [CityMessage] {
            switch cap {
            case .residential: Self.weigh(city, at: count, residential: size)
            case .industrial: Self.weigh(city, at: count, industrial: size)
            default: Self.weigh(city, at: count, commercial: size)
            }
        }
        for (action, count, size, message, cap) in wants {
            let atSize = Self.city(size: 32)
            #expect(!weigh(atSize, cap, at: count, size).contains(message) && atSize.facilities.caps == [])
            let past = Self.city(size: 32)
            #expect(weigh(past, cap, at: count, size + 1).contains(message) && past.facilities.caps == cap)
            // One is enough, with no power, and lifts a hold there was.
            past.builder.apply(action, 10, 10)
            past.tick()
            #expect(!weigh(past, cap, at: count, size + 1).contains(message) && past.facilities.caps == [])
        }
    }

    @Test func aDemandHeldBackStopsRisingAndStillFalls() {
        let census = CityCensus()
        let free = CityDemand(), held = CityDemand()
        free.update(census: census)
        held.update(census: census, caps: .residential)
        #expect(free.residential > 0 && held.residential == 0)
        #expect(held.industrial == free.industrial && free.industrial > 0)
        held.update(census: census, taxRate: 20, caps: .residential)
        #expect(held.residential < 0)
        let ports = CityDemand()
        ports.update(census: census, caps: .industrial)
        #expect(ports.industrial == 0 && ports.residential == free.residential)
    }
}
