import Testing

@testable import CityLimitsCore

struct CalendarTests {
    @Test func aYearIs48CountsOf16Steps() {
        #expect(CityCalendar.stepsPerYear == 768)
        #expect(CityCalendar.date(at: 0) == GameDate(year: 1900, month: 1))
        #expect(CityCalendar.date(at: 47) == GameDate(year: 1900, month: 12))
        #expect(CityCalendar.date(at: 48) == GameDate(year: 1901, month: 1))
    }

    @Test func theLastBandTakesTheColumnsLeftOver() {
        #expect(CityCalendar.bandColumns(0, mapWidth: 120) == 0..<15)
        #expect(CityCalendar.bandColumns(7, mapWidth: 123) == 105..<123)
    }

    @Test func datesAddMonthsBothWays() {
        let date = GameDate(year: 1950, month: 3)
        #expect(date.adding(months: 10) == GameDate(year: 1951, month: 1))
        #expect(date.adding(months: -3) == GameDate(year: 1949, month: 12))
        #expect(date.description == "1950-03")
    }

    @Test func theClockCarriesTheRestAndCapsAStall() {
        var clock = GameClock()
        #expect(clock.advance(0.625) == 2)
        #expect(clock.advance(0.125) == 1)
        #expect(clock.advance(10) == GameClock.defaultMaxStepsPerFrame)
        #expect(clock.advance(1e300) == GameClock.defaultMaxStepsPerFrame)
        #expect(clock.advance(.nan) == 0)
        #expect(clock.advance(-1) == 0)
    }
}

struct CitySimulationTests {
    @Test(arguments: [("Springfield", true), ("  Padded  ", true), ("", false), ("   ", false),
                      (String(repeating: "x", count: 33), false), ("Tab\there", false)])
    func namesAreChecked(name: String, valid: Bool) {
        #expect(CitySimulation.isValidName(name) == valid)
    }

    @Test func aRenameTrimsTheName() {
        let city = CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1)
        #expect(city.rename("  Riverton "))
        #expect(city.name == "Riverton")
        #expect(!city.rename(""))
        #expect(city.name == "Riverton")
    }

    @Test func aCityCanMoveItsFoundingOnlyBeforeItStarts() {
        let city = CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1)
        #expect(city.moveFounding(to: 1950))
        #expect(city.date == GameDate(year: 1950, month: 1))
        city.tick()
        #expect(!city.moveFounding(to: 1960))
    }

    @Test func anOrdinanceChangesWhatTheCityReads() {
        let city = CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1)
        var news: [OrdinanceNews] = []
        city.onEvent = { if case .ordinance(let item) = $0 { news.append(item) } }
        #expect(city.setOrdinance("parkingFines", enacted: true))
        #expect(!city.setOrdinance("parkingFines", enacted: true))
        #expect(!city.setOrdinance("noSuchThing", enacted: true))
        #expect(city.traffic.tripPercent == 90)
        #expect(news.map(\.kind) == [.enacted])
        #expect(city.ordinances.yearlyMoney(population: 10_000) == (income: 20, cost: 0))
    }

    // The base game's order, most pressing first, with everything wrong at once and each enacted in turn.
    @Test func residentsAskForTheMostPressingOrdinanceFirst() {
        let ordinances = CityOrdinances(definitions: .base)
        let troubles: [CityCondition: Int] = [
            .brownout: 1, .crime: 101, .pollution: 61, .fires: 1, .budgetTrouble: 1, .commercialDemand: -501, .industrialDemand: -501,
        ]
        var asked: [String] = []
        while let wanted = ordinances.mostWanted(population: 2000, standing: { troubles[$0] ?? 0 }), asked.count < 20 {
            asked.append(wanted.id)
            ordinances.set(wanted.id, enacted: true)
        }
        #expect(asked == [
            "energyConservation", "neighbourhoodWatch", "pollutionControls", "smokeDetectors", "salesTax", "incomeTax", "parkingFines",
            "legalizedGambling", "tourismPromotion", "industrialPromotion",
        ])
        let atTheLimits: [CityCondition: Int] = [.crime: 100, .pollution: 60, .commercialDemand: -500, .industrialDemand: -500]
        let untouched = CityOrdinances(definitions: .base)
        #expect(untouched.mostWanted(population: 2000, standing: { atTheLimits[$0] ?? 0 }) == nil)
        #expect(untouched.mostWanted(population: 1999, standing: { troubles[$0] ?? 0 }) == nil)
    }

    @Test func theNextInLineIsAskedForInPlaceOfOneTurnedDown() {
        let ordinances = CityOrdinances(definitions: .base)
        func wanted() -> String? { ordinances.mostWanted(population: 5000, standing: { $0 == .budgetTrouble || $0 == .brownout ? 1 : 0 })?.id }
        #expect(wanted() == "energyConservation" && ordinances.decline("energyConservation"))
        #expect(wanted() == "salesTax" && ordinances.decline("salesTax"))
        #expect(wanted() == "incomeTax")
        #expect(ordinances.allow("energyConservation") && wanted() == "energyConservation")
        // Enacting what was turned down takes the refusal with it.
        #expect(ordinances.set("salesTax", enacted: true) && ordinances.turnedDown.isEmpty)
        #expect(!ordinances.decline("salesTax"))
    }

    @Test func aModsPetitionReachesTheNews() throws {
        let mod = SpecFile("bikes.xml", """
            <definitions version="1"><ordinance id="bikeLanes" name="Bike lanes" category="environment"><petition when="population" above="1" priority="100"/></ordinance></definitions>
            """)
        let definitions = try CityDefinitions.base.applying([mod])
        let city = CitySimulation(
            map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1, definitions: definitions)
        var asked: [String] = []
        city.onEvent = { if case .petition(let petition) = $0 { asked.append(petition.id) } }
        // Four thousand people, without the town to house them, for half a year.
        for _ in 0..<CityCalendar.stepsPerYear / 2 {
            city.census.residential = 200
            city.tick()
        }
        #expect(asked == ["bikeLanes", "bikeLanes"])
    }

    /// A city of these people at this rate, with nothing wrong but its taxes.
    private func taxed(_ rate: Int, people: Int = 4000, definitions: CityDefinitions = .base) -> CitySimulation {
        let map = TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256))
        let city = CitySimulation(map: map, seed: 1, definitions: definitions)
        city.census.cityPopulation = people
        city.perform(.setTaxRate(rate))
        return city
    }

    @Test func residentsAskForLowerTaxesButNotForLowOnes() throws {
        func asked(_ rate: Int) -> [Int]? { if case .taxCut(let cut)? = taxed(rate).mostWanted { [cut.from, cut.to] } else { nil } }
        #expect((0...8).allSatisfy { asked($0) == nil })
        #expect(asked(9) == [9, 7] && asked(10) == [10, 8] && asked(20) == [20, 18])
        #expect(taxed(20, people: 1999).mostWanted == nil)
        // A mod can have them ask sooner, but never for less than does no harm, or not at all.
        let sooner = try CityDefinitions.base.applying([SpecFile("t.xml", #"<definitions version="1"><economy><taxCut when="population" above="1"/></economy></definitions>"#)])
        #expect(taxed(8, definitions: sooner).mostWanted?.id == "taxCut" && taxed(7, definitions: sooner).mostWanted == nil)
        let never = try CityDefinitions.base.applying([SpecFile("t.xml", #"<definitions version="1"><economy><taxCut when="never"/></economy></definitions>"#)])
        #expect(taxed(20, definitions: never).mostWanted == nil && taxed(20, definitions: never).perform(.declinePetition("taxCut")) == .refused(.noPetition))
        // Money comes first.
        let short = taxed(12)
        short.budget.lastYear = BudgetYear(
            taxRate: 12, taxIncome: 0, roadRequest: 0, roadFunded: 10, fireRequest: 0, fireFunded: 0, policeRequest: 0, policeFunded: 0,
            cut: false, ordinanceIncome: 0, ordinanceCost: 0, dealIncome: 0, dealCost: 0)
        #expect(short.mostWanted?.id == "deal-tpaw-warehouse" && short.perform(.declinePetition("deal-tpaw-warehouse")) == .done)
        #expect(short.mostWanted?.id == "salesTax")
    }

    @Test func aTaxCutIsGivenOnceAndRestsAsARefusalDoes() {
        let city = taxed(12)
        #expect(city.perform(.cutTax(to: 9)) == .refused(.noPetition) && city.perform(.cutTax(to: 10)) == .done)
        #expect(city.budget.taxRate == 10 && city.ordinances.turnedDown == ["taxCut"] && city.mostWanted == nil)
        #expect(city.perform(.cutTax(to: 8)) == .refused(.noPetition) && city.budget.taxRate == 10)
        #expect(city.perform(.allowPetition("taxCut")) == .done && city.mostWanted?.id == "taxCut")
        #expect(city.perform(.declinePetition("taxCut")) == .done && city.perform(.declinePetition("taxCut")) == .refused(.noPetition))
        #expect(city.budget.taxRate == 10 && city.mostWanted == nil)
    }

    /// What the window says a cut costs is what the budget then loses.
    @Test func aTaxCutCostsWhatItSays() throws {
        let city = SimulationParityTests.scriptedTown()
        for _ in 0..<CityCalendar.stepsPerYear { city.tick() }
        city.perform(.setTaxRate(12))
        let before = city.estimateBudget().taxIncome
        let cut = try #require(city.possibleTaxCut)
        #expect(city.perform(.cutTax(to: 10)) == .done && before > 0)
        #expect(city.yearlyMoney(of: .taxCut(cut)) == city.estimateBudget().taxIncome - before)
        #expect(cut.effects == [.residentialDemand: 100, .commercialDemand: 100, .industrialDemand: 100])
    }

    @Test func taxAndFundingStayInRange() {
        let budget = CityBudget()
        #expect(!budget.setTaxRate(21))
        #expect(!budget.setFunding(roads: 101, fire: 100, police: 100))
        #expect(budget.setTaxRate(9))
        #expect(budget.taxRate == 9)
    }

    @Test func roadsArePaidFirstWhenMoneyRunsShort() {
        let budget = CityBudget()
        let year = budget.estimate(population: 0, landValueAverage: 0, roadTiles: 100, fireStations: 1, policeStations: 1, funds: 120)
        #expect(year.roadFunded == 70)
        #expect(year.fireFunded == 50)
        #expect(year.policeFunded == 0)
        #expect(year.cut)
    }
}
