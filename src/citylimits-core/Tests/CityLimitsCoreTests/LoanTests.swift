import Foundation
import Testing

@testable import CityLimitsCore

struct LoanTests {
    // A city with nobody in it, where a road and two stations cost $270 a year and a coal plant $60.
    private static func city(funds: Int = 100_000, plant: Bool = false) -> CitySimulation {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 100_000)
        var road = BuildStroke(.road, 5, 5)
        road.drag(to: 104, 5)
        city.builder.apply(road)
        city.builder.apply(.policeStation, 10, 10)
        city.builder.apply(.fireStation, 20, 10)
        if plant { city.builder.apply(.coalPowerPlant, 30, 10) }
        city.perform(.setDisasters([]))
        city.run(steps: CityCalendar.stepsPerCount * 2)
        have(funds, in: city)
        return city
    }

    private static func have(_ funds: Int, in city: CitySimulation) { city.treasury.settle(funds - city.treasury.funds) }
    private static func runYear(_ city: CitySimulation) { city.run(steps: CityCalendar.stepsPerYear) }

    @Test func threeLendersAskTheSame() {
        let lenders = CityDefinitions.base.economy.lenders
        #expect(lenders.map(\.amount) == [1000, 2500, 5000])
        #expect(lenders.map(\.payBack) == [1200, 3000, 6000])
        #expect(lenders.map(\.payment) == [120, 300, 600])
        // What doesn't divide evenly is made up in a last payment that's smaller.
        #expect(LenderSpec(id: "a", name: "A", amount: 7, interest: 10, years: 3).payBack == 8)
        #expect(LenderSpec(id: "a", name: "A", amount: 7, interest: 10, years: 3).payment == 3)
    }

    /// The year it's taken in has no payment, and the ten after it have one each.
    @Test func aLoanIsPaidUpInTenFullYears() {
        let city = Self.city()
        var news: [LoanNews] = []
        city.onEvent = { if case .loan(let loan) = $0 { news.append(loan) } }
        #expect(city.perform(.borrow("acorn")) == .done && city.treasury.funds == 101_000)
        #expect(city.firstLoanPaymentYear == 1901 && city.budgetOutlook().yearEnd.loanCost == 0)
        Self.runYear(city)
        #expect(city.budget.lastYear?.loanCost == 0 && city.budget.loans["acorn"]?.owed == 1200)
        let outlook = city.budgetOutlook()
        #expect(outlook.yearEnd.loanCost == 120 && outlook.soFar.loanCost == 0)
        Self.runYear(city)
        #expect(city.treasury.funds == outlook.fundsAtYearEnd)
        #expect(city.budget.lastYear?.loanCost == 120 && city.budget.loans["acorn"]?.yearsLeft == 9)
        for _ in 0..<8 { Self.runYear(city) }
        #expect(city.budget.loans["acorn"]?.owed == 120)
        Self.runYear(city)
        #expect(city.budget.loans.isEmpty)
        #expect(news == [.taken(CityDefinitions.base.economy.lenders[0]), .paidUp(lender: "acorn")])
    }

    /// A new city's first count settles a year too, and it isn't the one a loan waits for.
    @Test(arguments: [1900, 1950]) func aLoanTakenAtFoundingIsDueAtTheEndOfTheFirstYear(start: Int) {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 5000, startYear: start)
        city.perform(.borrow("acorn"))
        #expect(city.firstLoanPaymentYear == start && city.budgetOutlook().yearEnd.loanCost == 120)
        city.run(steps: CityCalendar.stepsPerCount)
        #expect(city.budget.loans.owed == 1200 && city.firstLoanPaymentYear == start + 1)
        Self.runYear(city)
        #expect(city.budget.loans.owed == 1080)
    }

    @Test func aLenderHasOneLoanWithTheCity() {
        let city = Self.city()
        #expect(city.perform(.borrow("acorn")).wasTaken)
        #expect(city.perform(.borrow("acorn")) == .refused(.loanStanding))
        #expect(city.perform(.borrow("shark")) == .refused(.noLender))
        #expect(city.perform(.borrow("burrow")).wasTaken && city.perform(.borrow("hoard")).wasTaken)
        #expect(city.budget.loans.owed == 10_200 && city.treasury.funds == 108_500)
    }

    @Test func nobodyLendsDuringADisaster() {
        let city = Self.city()
        city.hazards.ignite(50, 50)
        #expect(city.perform(.borrow("acorn")) == .refused(.disasterUnderWay))
        #expect(city.budget.loans.isEmpty)
    }

    @Test func aLoanCanBePaidOffWithAllItsInterest() {
        let city = Self.city(funds: 100)
        city.perform(.borrow("acorn"))
        #expect(city.perform(.payOff("acorn")) == .refused(.notEnoughMoney))
        Self.have(1200, in: city)
        #expect(city.perform(.payOff("burrow")) == .refused(.noLoan))
        #expect(city.perform(.payOff("acorn")) == .done)
        #expect(city.treasury.funds == 0 && city.budget.loans.isEmpty)
        #expect(city.perform(.borrow("acorn")).wasTaken)
    }

    /// The payment comes after everything else. What's missed costs a fee once, and it's made up first.
    @Test func aShortYearMissesItsPayment() throws {
        let city = Self.city()
        var news: [LoanNews] = []
        city.perform(.borrow("acorn"))
        Self.runYear(city)
        city.onEvent = { if case .loan(let loan) = $0 { news.append(loan) } }
        Self.have(300, in: city)
        #expect(city.budgetOutlook().yearEnd.loanMissed == 90 && city.standing(on: .loanTrouble) == 1)
        Self.runYear(city)
        // $270 went to the services, so $30 was left of the $120.
        #expect(city.treasury.funds == 0 && city.budget.lastYear?.loanCost == 30 && city.budget.lastYear?.cut == false)
        #expect(news == [.missed(90, fee: 9)])
        #expect(city.budget.loans["acorn"]?.overdue == 99 && city.budget.loans.owed == 1179)
        #expect(city.perform(.borrow("burrow")) == .refused(.loanOverdue))

        Self.have(10_000, in: city)
        Self.runYear(city)
        #expect(news.last == .caughtUp && city.budget.lastYear?.loanCost == 219)
        #expect(city.budget.loans.owed == 960 && city.budget.loans.yearsBehind == 0)
        #expect(city.perform(.borrow("burrow")).wasTaken)
    }

    /// After two years the lenders have a share of the income before the roads, until the city has caught up.
    @Test func twoYearsBehindPutTheLendersFirst() throws {
        let city = Self.city()
        var news: [LoanNews] = []
        city.perform(.borrow("hoard"))
        Self.runYear(city)
        city.onEvent = { if case .loan(let loan) = $0 { news.append(loan) } }
        for year in 1...2 {
            Self.have(270, in: city)
            Self.runYear(city)
            #expect(city.budget.loans.yearsBehind == year)
        }
        #expect(news == [.missed(600, fee: 60), .missed(600, fee: 60), .comesFirst])
        #expect(city.budget.loans.overdue == 1312)
        #expect(city.budget.loans.comeFirst)

        // With no income there's no share of it, so they have what the services leave of $400.
        Self.have(400, in: city)
        Self.runYear(city)
        let year = try #require(city.budget.lastYear)
        #expect(year.roadFunded > 0 && year.loanCost == 400 - year.roadFunded - year.fireFunded - year.policeFunded)
        #expect(city.treasury.funds == 0 && news.filter { $0 == .comesFirst }.count == 1)

        Self.have(100_000, in: city)
        Self.runYear(city)
        #expect(news.last == .caughtUp && !city.budget.loans.comeFirst)
    }

    /// The lenders' share stops at half the income. What's due beyond it waits for what the rest leaves.
    @Test func theLendersLeaveHalfTheIncome() {
        let budget = CityBudget()
        var loan = CityLoan(lender: "hoard", owed: 6000, payment: 600)
        (loan.overdue, loan.waits) = (1400, false)
        budget.loans.standing = [loan]
        func year(roads: Int, funds: Int = 0) -> BudgetYear {
            budget.estimate(population: 12_000, landValueAverage: 10, roadTiles: roads, fireStations: 0, policeStations: 0, funds: funds, dealIncome: 200)
        }
        // Not yet behind for long, they have only what the roads leave.
        budget.loans.yearsBehind = 1
        let income = year(roads: 0).income
        #expect(income == 9800 + 200)
        #expect(year(roads: 14_000).loanCost == 200)

        budget.loans.yearsBehind = 2
        loan.overdue = 5400
        budget.loans.standing = [loan]
        let short = year(roads: 14_000)
        #expect(short.loanCost == 5000 && short.roadFunded == 5000 && short.cut && short.loanMissed == 1000)
        // Money to spare goes to them too, so a city that has it catches up at once.
        #expect(year(roads: 5000).loanCost == 6000 && year(roads: 14_000, funds: 20_000).loanMissed == 0)
    }

    /// Never paid, a loan grows by its fees and no more.
    @Test func whatIsOwedStopsGrowing() {
        let city = Self.city(funds: 0)
        city.perform(.borrow("acorn"))
        Self.have(0, in: city)
        for _ in 0..<30 { Self.runYear(city) }
        #expect(city.budget.loans.owed == 1320 && city.budget.loans.overdue == 1320)
        #expect(city.budget.loans["acorn"]?.yearsLeft == 0)
    }

    /// Bringing what's overdue to nothing by paying off the loan behind ends the lenders' turn too.
    @Test func payingOffTheLoanBehindCatchesUp() {
        let city = Self.city(funds: 0)
        city.perform(.borrow("acorn"))
        Self.have(0, in: city)
        for _ in 0..<3 { Self.runYear(city) }
        #expect(city.budget.loans.comeFirst)
        Self.have(5000, in: city)
        #expect(city.perform(.payOff("acorn")).wasTaken && !city.budget.loans.comeFirst)
    }

    @Test func borrowedMoneyMeetsNoGoal() {
        let city = Self.city(funds: 1000)
        city.perform(.borrow("hoard"))
        #expect(city.treasury.funds == 6000 && ScenarioRunner.measure(.funds, in: city) == 0)
    }

    @Test func loansAreSavedAndOldCitiesHaveNone() throws {
        let city = Self.city(funds: 100)
        let before = CitySnapshot(of: city)
        city.perform(.borrow("acorn"))
        city.perform(.borrow("burrow"))
        Self.have(0, in: city)
        Self.runYear(city)
        Self.runYear(city)
        #expect(city.budget.loans.overdue > 0)
        let loaded = try CitySnapshot(of: city).city().city
        #expect(loaded.budget.loans == city.budget.loans && loaded.budget.lastYear == city.budget.lastYear)
        #expect(CitySnapshot(of: loaded).checksum == CitySnapshot(of: city).checksum)
        // A city without a loan has the checksum it had before there were any.
        #expect(try before.city().city.budget.loans == CityLoans())
    }

    @Test func aModChangesALenderAndAddsNone() throws {
        let file = SpecFile("t.xml", #"<definitions version="1"><economy><lender id="acorn" name="Nut Trust" amount="800" interest="50" years="4"/></economy></definitions>"#)
        let changed = try CityDefinitions.base.applying([file])
        #expect(changed.lender("acorn") == LenderSpec(id: "acorn", name: "Nut Trust", amount: 800, interest: 50, years: 4))
        #expect(changed.lender("acorn")?.payment == 300 && changed.lender("hoard") == CityDefinitions.base.lender("hoard"))
        #expect(try CityDefinitions.base.applying(changed.specFiles()) == changed)
        #expect(throws: FormatError.self) {
            try CityDefinitions.base.applying([SpecFile("t.xml", #"<definitions version="1"><economy><lender id="shark" amount="800"/></economy></definitions>"#)])
        }
    }

    /// The advice goes by the city's own figures, the easiest way out first.
    @Test func theAdviceIsToDoWithout() throws {
        let lender = try #require(CityDefinitions.base.lender("acorn"))
        #expect(Self.city(funds: 1000).loanAdvice(on: lender) == .hasTheMoney)
        // Nobody lives there, so nothing brings money in.
        let city = Self.city(funds: 0)
        #expect(city.loanAdvice(on: lender) == .needsIt)
        city.demand.taxablePopulation = 100
        city.maps.landValueAverage = 120
        // 7% of it is $980 a year, and $710 once the services are paid.
        #expect(city.loanAdvice(on: lender) == .waits(years: 2))
        Self.have(500, in: city)
        #expect(city.loanAdvice(on: lender) == .waits(years: 1))
        city.demand.taxablePopulation = 25
        #expect(city.estimateBudget().cashFlow == -25)
        #expect(city.loanAdvice(on: lender) == .raisesTaxes(35))
        // At 9% it's as high as he'd have it, and $45 a year takes too long.
        city.perform(.setTaxRate(9))
        #expect(city.loanAdvice(on: lender) == .needsIt)
    }
}

struct LoanBackupTests {
    /// A city's backup takes the place of its own last one and nobody else's, and is found after a rename.
    @Test func aBackupIsTheCitysOwn() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func city() -> CitySimulation {
            let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5)
            city.perform(.rename("Joffburg"))
            return city
        }
        let (mine, other) = (city(), city())
        let first = try LoanBackup.file(in: folder, for: mine)
        #expect(first.lastPathComponent == "Joffburg (before loan).ctyx" && LoanBackup.isBackup(first) && !Autosave.isAutosave(first))
        #expect(LoanBackup.find(in: folder, for: mine) == nil)
        try CityFiles.write(mine, to: first)
        #expect(try LoanBackup.file(in: folder, for: mine) == first)
        #expect(try LoanBackup.file(in: folder, for: other).lastPathComponent == "Joffburg (before loan 2).ctyx")
        #expect(LoanBackup.find(in: folder, for: other) == nil)
        mine.perform(.rename("Newburg"))
        #expect(LoanBackup.find(in: folder, for: mine)?.lastPathComponent == first.lastPathComponent)
    }
}
