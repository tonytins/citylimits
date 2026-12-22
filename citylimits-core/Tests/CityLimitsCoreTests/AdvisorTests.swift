import Testing

@testable import CityLimitsCore

struct AdvisorDeskTests {
    // Bridgeport has people in it, and `topics` are all there is to raise.
    private func bridgeport(_ topics: [AdvisorTopic]) throws -> CitySimulation {
        var definitions = CityDefinitions.base
        definitions.advisorTopics = topics
        return try CityFiles.read(Fixtures.bridgeport, definitions: definitions).city
    }

    @Test func aTopicIsRaisedOnceItHasLasted() throws {
        let taxes = AdvisorTopic(id: "taxes", advisor: "kit", condition: .taxRate, limit: .above(12))
        let city = try bridgeport([taxes])
        var desk = AdvisorDesk()
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect((0..<5).map { _ in desk.lookOver(city) } == [[], [], [taxes], [], []])
        // It has to stop holding, and last again, to be raised again.
        #expect(city.perform(.setTaxRate(7)) == .done)
        #expect(desk.lookOver(city).isEmpty)
        #expect(city.perform(.setTaxRate(15)) == .done)
        #expect((0..<3).map { _ in desk.lookOver(city) } == [[], [], [taxes]])
    }

    @Test func aCityWithNobodyInItHasNothingToRaise() {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        city.perform(.setTaxRate(20))
        var desk = AdvisorDesk()
        #expect((0..<4).allSatisfy { _ in desk.lookOver(city).isEmpty })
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
