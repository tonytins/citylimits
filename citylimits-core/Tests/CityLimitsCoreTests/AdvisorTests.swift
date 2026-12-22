import Testing

@testable import CityLimitsCore

struct AdvisorDeskTests {
    // Bridgeport has people in it, and `topics` are all there is to raise.
    private func bridgeport(_ topics: [AdvisorTopic]) throws -> CitySimulation {
        var definitions = CityDefinitions.base
        definitions.advisorTopics = topics
        return try CityFiles.read(Fixtures.bridgeport, definitions: definitions).city
    }

    /// Looks over the city every second from `start`, and gives what's raised and when.
    private func listen(_ desk: inout AdvisorDesk, to city: CitySimulation, from start: Int, for seconds: Int) -> [String] {
        (start..<(start + seconds)).compactMap { second in desk.lookOver(city, at: Double(second)).map { "\(second) \($0.id)" } }
    }

    private static let taxes = AdvisorTopic(id: "taxes", advisor: "kit", condition: .taxRate, limit: .above(12))

    @Test func aTopicIsRaisedOnceItHasLasted() throws {
        let city = try bridgeport([])
        var desk = AdvisorDesk(topics: [Self.taxes])
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect(listen(&desk, to: city, from: 0, for: 20).isEmpty && desk.standing(in: city).isEmpty)
        // A moment without it and it has to last again.
        #expect(city.perform(.setTaxRate(7)) == .done)
        #expect(listen(&desk, to: city, from: 20, for: 1).isEmpty)
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect(listen(&desk, to: city, from: 21, for: 400) == ["51 taxes"])
        #expect(desk.standing(in: city) == [Self.taxes])
        // What's put right is no longer said, even before the next look.
        #expect(city.perform(.setTaxRate(7)) == .done)
        #expect(desk.standing(in: city).isEmpty)
    }

    @Test func aTopicThatComesBackRestsAYearOfPlay() throws {
        let city = try bridgeport([])
        var desk = AdvisorDesk(topics: [Self.taxes])
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect(listen(&desk, to: city, from: 0, for: 40) == ["30 taxes"])
        #expect(city.perform(.setTaxRate(7)) == .done)
        #expect(listen(&desk, to: city, from: 40, for: 10).isEmpty)
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect(listen(&desk, to: city, from: 50, for: 300) == ["222 taxes"])
    }

    @Test func advisorsTakeTurns() throws {
        let more = AdvisorTopic(id: "more", advisor: "zack", condition: .taxRate, limit: .above(9))
        let city = try bridgeport([])
        var desk = AdvisorDesk(topics: [Self.taxes, more])
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect(listen(&desk, to: city, from: 0, for: 200) == ["30 taxes", "50 more"])
    }

    @Test func aTopicCanWaitForACityOfSomeSize() throws {
        let city = try bridgeport([])
        let people = city.census.cityPopulation
        var topic = Self.taxes
        #expect(city.perform(.setTaxRate(15)) == .done)
        topic.people = people
        #expect(topic.holds(in: city))
        topic.people = people + 1
        #expect(!topic.holds(in: city))
    }

    @Test func aCityWithNobodyInItHasNothingToRaise() {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        city.perform(.setTaxRate(20))
        var desk = AdvisorDesk(topics: [Self.taxes])
        #expect(listen(&desk, to: city, from: 0, for: 100).isEmpty)
    }

    @Test func aConditionsWorstPlaceIsWhereTheMapHasTheMostOfIt() throws {
        let city = try bridgeport([])
        for _ in 0..<CityCalendar.stepsPerYear { city.tick() }
        let (map, maps) = (city.map, city.maps)
        let tiles = (0..<map.height).flatMap { y in (0..<map.width).map { ($0, y) } }
        let crime = try #require(city.worstPlace(for: .crime)), pollution = try #require(city.worstPlace(for: .pollution))
        let traffic = try #require(city.worstPlace(for: .traffic))
        #expect(maps.crime(crime.x, crime.y) == tiles.map { maps.crime($0.0, $0.1) }.max())
        #expect(maps.pollution(pollution.x, pollution.y) == tiles.map { maps.pollution($0.0, $0.1) }.max())
        #expect(city.traffic.density(traffic.x, traffic.y) == city.traffic.busiest)
        #expect(CityCondition.allCases.filter { [.taxRate, .population, .roadFunding, .residentialDemand].contains($0) }.allSatisfy { city.worstPlace(for: $0) == nil })
    }

    @Test func aBrownoutIsShownAtABuildingInTheDark() throws {
        // A zone with no plant to power it.
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        #expect(city.worstPlace(for: .brownout) == nil && city.worstPlace(for: .fires) == nil)
        city.builder.apply(BuildStroke(.zoneResidential, 5, 6))
        #expect(city.worstPlace(for: .brownout) == CityPlace(x: 4, y: 5, size: 3))
        for _ in 0..<CityCalendar.stepsPerMonth { city.tick() }
        #expect(city.figure(for: .brownout) == 1)
    }

    @Test func fundingIsTheShareOfItsUpkeepAServiceWasPaid() throws {
        let city = try bridgeport([])
        for share in [100, 50, 0] {
            #expect(city.perform(.setFunding(roads: share, fire: share, police: share)) == .done)
            let year = city.date.year
            while city.date.year == year { city.tick() }
            city.tick()
            for condition in [CityCondition.roadFunding, .fireFunding, .policeFunding] { #expect(city.standing(on: condition) == share, "\(condition)") }
        }
        #expect(city.standing(on: .traffic) == city.traffic.average)
    }

    @Test func aScenarioTellsOfWhatAdvisorsWouldRaise() throws {
        let scenario = try ScenarioLoader.parse(DemoTown.text)
        var raised: [String] = []
        var runner = ScenarioRunner()
        let quiet = try runner.run(scenario, source: "demo").json()
        runner.onAdvice = { topic, _ in raised.append(topic.id) }
        // Hearing them changes nothing in the run.
        #expect(try runner.run(scenario, source: "demo").json() == quiet)
        #expect(Set(raised).isSubset(of: Set(CityDefinitions.base.advisorTopics.map(\.id))))
    }
}
