import Testing

@testable import CityLimitsCore

/// What the budget window shows of a year that isn't over.
struct BudgetOutlookTests {
    // A city with a road and stations, and nobody in it, so nothing but the mayor changes its money.
    private static func city(funds: Int = 100_000) -> CitySimulation {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: funds)
        var road = BuildStroke(.road, 5, 5)
        road.drag(to: 104, 5)
        city.builder.apply(road)
        city.builder.apply(.policeStation, 10, 10)
        city.builder.apply(.fireStation, 20, 10)
        city.builder.apply(.coalPowerPlant, 30, 10)
        city.perform(.setDisasters([]))
        // Past the first year, which is one count long.
        city.run(steps: CityCalendar.stepsPerCount * 2)
        return city
    }

    @Test(arguments: [0, 3, 8, 9, 15, 16 * 20, 16 * 46 + 8])
    func theYearEndsAsItSaid(steps: Int) throws {
        let city = Self.city()
        city.run(steps: steps)
        let outlook = city.budgetOutlook()
        #expect(outlook.yearEnd.expenses == 330 && outlook.yearEnd.powerCost == 60)
        #expect(outlook.fundsAtYearEnd == city.treasury.funds - 330)
        #expect(outlook.soFar.expenses < 330)

        var settled: BudgetYear?
        city.onEvent = { if case .yearSettled(let year) = $0 { settled = settled ?? year } }
        city.run(steps: CityCalendar.stepsPerYear)
        let year = try #require(settled)
        #expect(year.expenses == outlook.yearEnd.expenses && year.roadFunded == outlook.yearEnd.roadFunded)
    }

    @Test func aChangeHalfwayThroughCountsForWhatIsLeft() {
        let city = Self.city()
        // Half the year has been set aside.
        city.run(steps: CityCalendar.stepsPerCount * 23)
        #expect(city.budgetOutlook().soFar.policeFunded == 50)
        let levels = BudgetLevels(taxRate: 7, roads: 100, fire: 100, police: 0)
        let tried = city.budgetOutlook(at: levels)
        #expect(tried.yearEnd.policeFunded == 50 && tried.yearEnd.fireFunded == 100)
        // Trying a level changes nothing.
        #expect(city.budget.policeFunding == 100 && city.budgetOutlook().yearEnd.policeFunded == 100)
        city.perform(.setFunding(roads: 100, fire: 100, police: 0))
        #expect(city.budgetOutlook() == tried)
    }

    /// A new city's first year is settled at its first count, and isn't the one to show.
    @Test func aCityJustFoundedShowsAWholeYear() {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 100_000)
        city.builder.apply(.coalPowerPlant, 30, 10)
        #expect(city.budgetOutlook().yearEnd.powerCost == 60 && city.budgetOutlook().soFar.powerCost == 0)
    }

    @Test func moneyThatRunsOutIsSaid() {
        #expect(!Self.city().budgetOutlook().yearEnd.cut)
        let poor = Self.city()
        poor.treasury.settle(100 - poor.treasury.funds)
        #expect(poor.budgetOutlook().yearEnd.cut)
    }

    @Test func aYearIsWorseOnlyWhenWhatWentWrongIs() {
        var year = Self.city().budgetOutlook().yearEnd
        #expect(year.trouble == .overspent)
        #expect(year.isWorse(than: nil) && !year.isWorse(than: .overspent) && !year.isWorse(than: .cut))
        year.loanMissed = 10
        #expect(year.trouble == .loanMissed && year.isWorse(than: .overspent) && !year.isWorse(than: .loanMissed))
        year.cut = true
        #expect(year.trouble == .cut && year.isWorse(than: .loanMissed) && !year.isWorse(than: .cut))
        (year.cut, year.loanMissed, year.taxIncome) = (false, 0, 1000)
        #expect(year.trouble == nil && !year.isWorse(than: nil) && !year.needsAttention)
    }
}
