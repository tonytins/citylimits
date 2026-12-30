import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

/// What power plants, parks, stadiums, and ports cost to keep, which is CityLimits' own.
struct UpkeepTests {
    private static func city(funds: Int = 100_000, definitions: CityDefinitions = .base) -> CitySimulation {
        CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: funds,
            definitions: definitions.withoutGameLocks)
    }

    @Test func whatStandsCostsMoneyWithPowerOrWithout() {
        let city = Self.city()
        #expect(city.estimateBudget().expenses == 0)
        city.builder.apply(.coalPowerPlant, 10, 10)
        city.builder.apply(.nuclearPowerPlant, 20, 10)
        #expect(city.estimateBudget().powerCost == 160)
        // None of these are joined to a plant.
        city.builder.apply(.stadium, 40, 10)
        city.builder.apply(.seaport, 50, 10)
        city.builder.apply(.airport, 60, 10)
        #expect(city.estimateBudget().venueCost == 250)

        city.builder.apply(BuildStroke(.bulldoze, 20, 10))
        city.builder.apply(BuildStroke(.bulldoze, 60, 10))
        #expect(city.estimateBudget().powerCost == 60 && city.estimateBudget().venueCost == 100)
    }

    @Test(arguments: [(1, 0), (2, 1), (10, 5), (21, 10)])
    func parksCostFiveDollarsForEveryTenTiles(tiles: Int, cost: Int) {
        let city = Self.city()
        var stroke = BuildStroke(.park, 5, 5)
        stroke.drag(to: 4 + tiles, 5)
        city.builder.apply(stroke)
        #expect(city.estimateBudget().venueCost == cost)
    }

    @Test func aYearOfItComesOutOfTheTreasury() {
        let (city, free) = (Self.city(), Self.city(definitions: .base.withoutUpkeep))
        for each in [city, free] {
            each.builder.apply(.coalPowerPlant, 10, 10)
            each.builder.apply(.stadium, 40, 10)
            // The first year is settled at the very start, and holds one count.
            each.run(steps: CityCalendar.stepsPerYear + CityCalendar.stepsPerCount)
        }
        #expect(city.budget.lastYear?.powerCost == 60 && city.budget.lastYear?.venueCost == 50)
        #expect(free.budget.lastYear?.expenses == 0)
        #expect(city.treasury.funds == free.treasury.funds - 112)
    }

    @Test(arguments: [(370, 60, 50, false), (330, 60, 10, true), (290, 30, 0, true), (230, 0, 0, true)])
    func shortMoneyGoesToServicesBeforePowerAndThenVenues(funds: Int, power: Int, venues: Int, cut: Bool) {
        let year = CityBudget().estimate(
            population: 0, landValueAverage: 0, roadTiles: 86, fireStations: 1, policeStations: 1, funds: funds, powerUpkeep: 60, venueUpkeep: 50)
        #expect(year.roadFunded + year.fireFunded + year.policeFunded == min(funds, 260))
        #expect(year.powerCost == power && year.venueCost == venues && year.cut == cut)
    }

    /// A region keeps the rules it began with, so one from before there was upkeep goes on without it.
    @Test func rulesFromBeforeUpkeepHaveNone() throws {
        let rules = CityDefinitions.base.rules { _ in nil }
        let older = rules.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            line.contains("<service") ? line : line.replacing(#/ upkeep="\d+"/#, with: "")
        }.joined(separator: "\n")
        #expect(older != rules)
        let read = try CityDefinitions(rules: older, art: URL(fileURLWithPath: "/somewhere/art"))
        #expect(read == CityDefinitions.base.withoutUpkeep && read.service(.fireStation).upkeep == 100)
    }

    @Test func modsSetIt() throws {
        func applying(_ entry: String) throws -> CityDefinitions {
            try CityDefinitions.base.applying([SpecFile("all.xml", "<definitions version=\"1\">\(entry)</definitions>")], folder: nil)
        }
        #expect(try applying(#"<plant id="coal" upkeep="0"/>"#).plant(.coalPowerPlant).upkeep == 0)
        #expect(try applying(#"<facility id="airport" upkeep="400"/>"#).facility(.airport).upkeep == 400)
        #expect(try applying(#"<infrastructure id="park" upkeep="30"/>"#).infrastructure.parkUpkeep == 30)
        #expect(throws: FormatError.self) { try applying(#"<infrastructure id="road" upkeep="30"/>"#) }
        #expect(throws: FormatError.self) { try applying(#"<plant id="coal" upkeep="-1"/>"#) }
    }
}
