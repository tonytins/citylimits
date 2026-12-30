import CityLimitsContent
import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

struct MayorRatingTests {
    private static let year = CityCalendar.stepsPerYear

    // A town with power and roads, and nothing to strike it.
    private static func town(definitions: CityDefinitions = .base) -> CitySimulation {
        let city = SimulationParityTests.scriptedTown(definitions: definitions)
        city.perform(.setDisasters([]))
        return city
    }

    @Test func aScaleRunsFromItsBestThroughFineToItsWorst() {
        let crime = RatingScale(best: 20, fine: 70, worst: 150, likes: 15, dislikes: 30)
        #expect([0, 20, 45, 70, 110, 150, 250].map(crime.points) == [15, 15, 7, 0, -15, -30, -30])
        let services = RatingScale(best: 100, fine: 70, worst: 20, likes: 15, dislikes: 30)
        #expect([100, 85, 70, 45, 20, 0].map(services.points) == [15, 7, 0, -15, -30, -30])
        // Everything at its best is all of the rating.
        let all: [RatingScale] = [.crime, .pollution, .traffic, .taxes, .jobs, .power, .services]
        #expect(all.reduce(0) { $0 + $1.likes } == MayorRating.range.upperBound)
        #expect(all.map(\.likes).max() == MayorRating.mostLiked && all.map(\.dislikes).max() == MayorRating.mostDisliked)
    }

    @Test func itMovesALittleEachMonthAndGetsThere() {
        for goal in [100, 37, 1, -1, -100, 400, -400] {
            var rating = MayorRating()
            var steps: [Int] = []
            for _ in 0..<48 {
                let before = rating.value
                rating.move(towards: goal)
                steps.append(abs(rating.value - before))
            }
            #expect(rating.value == min(max(goal, -100), 100))
            #expect(steps.max() ?? 0 <= 9 && steps == steps.sorted(by: >))
        }
    }

    @Test func whatTheMayorDidIsForgivenInTime() {
        var rating = MayorRating()
        rating.hold(MayorRating.petitionPoints, on: .petitions)
        #expect(rating.points(on: .petitions) == -6 && rating.points(on: .deals) == 0)
        for _ in 0..<12 { rating.move(towards: 0) }
        #expect((-5...(-1)).contains(rating.points(on: .petitions)))
        for _ in 0..<36 { rating.move(towards: 0) }
        #expect(rating == MayorRating())
        // However often, there's a most.
        for _ in 0..<50 { rating.hold(MayorRating.loanPoints, on: .loans) }
        #expect(rating.points(on: .loans) == -MayorRating.mostPoints)
    }

    @Test func aGoodTownIsLikedAndABadOneIsNot() {
        let (good, bad) = (Self.town(), Self.town())
        bad.perform(.setTaxRate(20))
        bad.perform(.setFunding(roads: 0, fire: 0, police: 0))
        #expect(good.rating.value == 0)
        good.run(steps: 3 * Self.year)
        #expect(good.census.cityPopulation > 0 && good.rating.value > 20)
        bad.run(steps: Self.year / 2)
        #expect(bad.ratingPoints(on: .taxes) == -40 && bad.ratingPoints(on: .services) < 0 && bad.rating.value < 0)
        // Once it has driven everyone out, they don't think any better of the mayor.
        bad.run(steps: 3 * Self.year)
        let left = bad.rating.value
        bad.run(steps: Self.year)
        #expect(bad.census.cityPopulation == 0 && bad.rating.value == left && left < 0)
    }

    @Test func peopleLeavingCountsAgainstTheMayor() {
        let census = CityCensus()
        func left(_ now: Int, of before: Int) -> Int {
            census.residentialHistory[0] = now
            census.residentialHistory[12] = before
            return census.percentWhoLeft
        }
        // A new city, a growing one, and one off, which rounding can make.
        #expect(left(0, of: 0) == 0 && left(9, of: 5) == 0 && left(2, of: 3) == 0 && left(99, of: 100) == 0)
        #expect(left(74, of: 100) == 25 && left(0, of: 2) == 50)
        #expect([0, 5, 15, 25, 90].map(RatingScale.leaving.points) == [0, 0, -20, -40, -40])
    }

    // Fewer people make less crime, traffic, and pollution, which once won back all that the taxes lost.
    @Test func aCityTaxedEmptyDoesntComeToLikeItsMayor() throws {
        let city = try CityFiles.read(GameContent.bundled.cities.appendingPathComponent("Bridgeport.ctyx")).city
        city.perform(.setDisasters([]))
        let before = city.census.cityPopulation
        city.perform(.setTaxRate(20))
        for _ in 0..<5 {
            city.run(steps: Self.year)
            #expect(city.rating.value < 0)
        }
        #expect(city.census.cityPopulation < before / 3)
    }

    @Test func aTownWithoutPowerMinds() {
        let city = Self.town()
        city.run(steps: Self.year)
        // Eight of its 58 buildings are off the grid.
        #expect(city.countUnpowered() == 8 && city.ratingPoints(on: .power) == -14)
        city.perform(.build(BuildStroke(.bulldoze, 3, 7)))
        city.run(steps: CityCalendar.stepsPerCount * 2)
        #expect(city.census.cityPopulation > 0 && city.ratingPoints(on: .power) == -40)
    }

    // The city's own counts start over every sixteen steps, and the rating can be asked for at any.
    @Test func thePointsHoldAllThroughACount() {
        let city = Self.town()
        city.run(steps: Self.year)
        var seen = Set<[Int]>()
        for _ in 0..<CityCalendar.stepsPerCount {
            city.tick()
            seen.insert([city.ratingPoints(on: .power), city.ratingPoints(on: .services)])
        }
        #expect(seen.count == 1)
    }

    @Test func nobodyRatesTheMayorOfAnEmptyCity() {
        let city = CitySimulation(map: TileMap(width: 64, height: 64, terrain: Array(repeating: .grass, count: 64 * 64)), seed: 1)
        city.run(steps: Self.year)
        #expect(city.rating == MayorRating() && RatingTopic.allCases.allSatisfy { city.ratingPoints(on: $0) == 0 })
        #expect(!city.parts().contains { $0.box.type == "RATE" })
    }

    @Test func turningAPetitionDownCountsAndAnswersThatWerentTakenDont() {
        let city = Self.town()
        #expect(city.definitions.ordinances.first.map { city.ratingCost(of: .ordinance($0)) } == RatingCost(points: 6, isForAccepting: false))
        #expect(city.perform(.declinePetition("salesTax")) == .done && city.ratingPoints(on: .petitions) == -6)
        #expect(city.perform(.declinePetition("salesTax")) == .refused(.noPetition))
        #expect(city.perform(.declinePetition("nothing")) == .refused(.noPetition))
        #expect(city.ratingPoints(on: .petitions) == -6)
        #expect(city.perform(.declinePetition(Petition.taxCutID)) == .done && city.ratingPoints(on: .petitions) == -12)
        // Agreeing to something costs nothing, and neither does asking again.
        #expect(city.perform(.setOrdinance("parkingFines", enacted: true)) == .done && city.perform(.allowPetition("salesTax")) == .done)
        #expect(city.ratingPoints(on: .petitions) == -12)
    }

    @Test func breakingADealAndMissingAPaymentCount() {
        let city = Self.town()
        city.neighbours.deals = [Deal(side: .east, kind: .cityBuys, power: 100, money: 50, endStep: city.tickCount + 5 * Self.year)]
        #expect(city.perform(.breakDeal(.north)).wasTaken == false && city.ratingPoints(on: .deals) == 0)
        #expect(city.perform(.breakDeal(.east)) == .done && city.ratingPoints(on: .deals) == -10)

        let broke = Self.town()
        #expect(broke.perform(.borrow("acorn")) == .done)
        broke.perform(.setTaxRate(0))
        broke.run(steps: Self.year)
        #expect(broke.ratingPoints(on: .loans) == 0)
        broke.treasury.settle(-broke.treasury.funds)
        broke.run(steps: Self.year)
        #expect((broke.budget.lastYear?.loanMissed ?? 0) > 0 && broke.ratingPoints(on: .loans) < 0)
    }

    // MARK: In a city's file

    @Test func itIsKeptWithTheCityAndRunsOnTheSame() throws {
        let city = Self.town()
        city.perform(.declinePetition("salesTax"))
        city.run(steps: Self.year + 5)
        let opened = try CitySnapshot(of: city).city().city
        #expect(opened.rating == city.rating && opened.rating.value != 0 && opened.rating.points(on: .petitions) < 0)
        for each in [city, opened] { each.run(steps: Self.year) }
        #expect(opened.rating == city.rating)
    }

    @Test func aCityFromBeforeItStartsAtNothingAndStaysInStep() throws {
        // A region from then has no grant for it.
        let definitions = CityDefinitions.base.withoutGrowthCash
        let city = Self.town(definitions: definitions)
        city.perform(.declinePetition("salesTax"))
        city.run(steps: Self.year)
        let parts = CitySnapshot(of: city).parts.filter { $0.key != "rating" }
        let older = try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: definitions).city
        #expect(older.rating == MayorRating())
        // A region compares its cities with those older versions run, which know of no rating.
        #expect(older.checksum() == city.checksum())
    }

    @Test(arguments: [
        ("value", 101, "rating.value"), ("value", -101, "rating.value"), ("petitions", -1, "rating.petitions"), ("deals", 401, "rating.deals"),
        ("loans", 9999, "rating.loans"),
    ])
    func oneThatCantBeSoIsRefused(field: String, value: Int, at place: String) {
        let part = JSON.object([("value", .int(5)), ("petitions", .int(0)), ("deals", .int(0)), ("loans", .int(0))]).with(field, .int(value))
        let error = #expect(throws: FormatError.self) { try Fixtures.open(Self.town(), with: "rating", as: part) }
        #expect(error?.message.contains(place) == true)
    }

    @Test func anOpinionHasEveryTopicBestFirstAndSaysWhichWayItsGoing() {
        func trend(_ points: Int, _ rating: Int, isLivedIn: Bool = true) -> MayorOpinion.Trend {
            MayorOpinion(points: [.jobs: points], rating: rating, isLivedIn: isLivedIn).trend
        }
        #expect(trend(30, 20) == .rising && trend(20, 30) == .falling)
        #expect(trend(24, 20) == .steady && trend(20, 24) == .steady && trend(25, 20) == .rising)
        // It can't go past the end, and with everyone gone it goes nowhere.
        #expect(trend(-300, -100) == .steady && trend(0, 50, isLivedIn: false) == .steady)

        let city = Self.town()
        city.run(steps: Self.year)
        let opinion = city.mayorOpinion()
        #expect(Set(opinion.topics.map(\.topic)) == Set(RatingTopic.allCases) && opinion.topics.count == RatingTopic.allCases.count)
        #expect(opinion.topics.map(\.points) == opinion.topics.map(\.points).sorted(by: >))
        #expect(opinion.topics.allSatisfy { $0.points == city.ratingPoints(on: $0.topic) })
    }

    @Test func anAnswerCostsLessOnceTheyHoldNearlyAllTheyCan() {
        var rating = MayorRating()
        var costs: [Int] = []
        for _ in 0..<8 {
            costs.append(rating.cost(of: MayorRating.petitionPoints, on: .petitions))
            rating.hold(MayorRating.petitionPoints, on: .petitions)
        }
        #expect(costs == [6, 6, 6, 6, 6, 6, 4, 0])
    }

    // MARK: What goes by it

    @Test func modsAndGoalsCanAskForIt() throws {
        let file = SpecFile("likes.xml", #"""
            <definitions version="1">
              <ordinance id="parade" name="Parade" category="other" money="-1"><petition when="mayorRating" above="20" priority="100"/></ordinance>
              <topic id="disliked" advisor="planning" when="mayorRating" below="-20"><headline>Rated {mayorRating}</headline><advice>Hm.</advice></topic>
            </definitions>
            """#)
        let definitions = try CityDefinitions.base.applying([file])
        let city = Self.town(definitions: definitions)
        city.run(steps: Self.year)
        // Enough people to petition.
        city.census.cityPopulation = 2000
        func wants(_ rating: Int) -> Bool {
            city.rating.value = rating
            #expect(city.standing(on: .mayorRating) == rating && ScenarioRunner.measure(.mayorRating, in: city) == rating)
            return city.mostWanted?.id == "parade"
        }
        #expect(!wants(-21) && !wants(0) && !wants(20) && wants(21))
        #expect(try CityDefinitions.base.applying(definitions.specFiles()) == definitions)
        #expect(throws: FormatError.self) {
            try CityDefinitions.base.applying([SpecFile("likes.xml", #"<definitions version="1"><topic id="crime" when="mayorRating" below="-101"/></definitions>"#)])
        }
    }

    @Test func aGoalIsMetOnceItsReachedAndKeptWithTheCity() throws {
        let city = Self.town()
        city.run(steps: Self.year)
        let goal = ScenarioGoal(index: 0, measure: .mayorRating, atLeast: 10, atMost: nil, text: "Be liked")
        for (rating, isMet) in [(9, false), (10, true), (-10, false)] {
            city.rating.value = rating
            #expect(ScenarioRunner.judge(goal, in: city).met == isMet)
        }
        city.challenge = Challenge(name: "Liked", description: nil, goals: [goal], endStep: city.tickCount + Self.year, actions: [], events: [], won: nil)
        let opened = try CitySnapshot(of: city).city().city
        #expect(opened.challenge?.goals == [goal])
    }

    @Test func reachingARatingIsNewsOnceEachWay() {
        var mark = RatingMark(at: 10)
        func told(_ ratings: Int...) -> [Int?] { ratings.map { mark.move(to: $0) } }
        #expect(told(24, 25, 26, 24, 25, 15, 25) == [nil, 25, nil, nil, nil, nil, nil])
        // Once it has gone well back, it's news again.
        #expect(told(14, 24, 25) == [nil, nil, 25])
        // Past two at once, it's the further one, and coming back towards zero isn't news.
        #expect(told(80, 100, 60, 30, 0) == [75, nil, nil, nil, nil])
        #expect(told(-25, -60, -75, -100, -30, 26) == [-25, -50, -75, nil, nil, 25])
        // A city opened with a rating already there isn't news.
        var opened = RatingMark(at: -52)
        #expect(opened.move(to: -52) == nil && opened.move(to: -55) == nil)
    }

    @Test func theDeskTellsOfItAndReadsTheCityOnly() {
        let city = Self.town()
        city.census.cityPopulation = 100
        let headlines = Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], rating: [25: ["liked"], -50: ["disliked"]], reactive: [:])
        var desk = NewsDesk(city: city, headlines: headlines)
        var random = SeededGenerator(seed: 5)
        func next(_ rating: Int) -> String? {
            city.rating.value = rating
            return desk.next(for: city, mayor: "Mayor", random: &random)?.text
        }
        #expect([0, 25, 25, -25, -50, -50].map(next) == ["flavour", "liked", "flavour", "flavour", "disliked", "flavour"])
    }
}

/// The grant for a year in which the rating never fell too low.
struct RatingGrantTests {
    private static let year = CityCalendar.stepsPerYear

    // A town the residents like, at the start of a year.
    private static func likedTown(grant: RatingGrant?, rating: Int = 60) -> CitySimulation {
        var definitions = CityDefinitions.base
        definitions.economy.grant = grant
        let city = SimulationParityTests.scriptedTown(definitions: definitions)
        city.perform(.setDisasters([]))
        runToNewYear(city)
        city.rating.value = rating
        city.rating.startYear()
        return city
    }

    @discardableResult
    private static func runToNewYear(_ city: CitySimulation) -> BudgetYear? {
        var settled: BudgetYear?
        city.onEvent = { if case .yearSettled(let year) = $0 { settled = year } }
        for _ in 0..<(2 * year) where settled == nil { city.tick() }
        return settled
    }

    @Test func aYearOfAGoodRatingIsPaidForByThePeopleThereAre() throws {
        let grant = RatingGrant(rating: 1, money: 1000)
        let (city, without) = (Self.likedTown(grant: grant), Self.likedTown(grant: nil))
        let (before, beforeWithout) = (city.treasury.funds, without.treasury.funds)
        let year = try #require(Self.runToNewYear(city)), other = try #require(Self.runToNewYear(without))
        #expect(year.grantIncome == city.census.cityPopulation && year.grantIncome > 0 && other.grantIncome == 0)
        // It's in the year's money once, and the rest of the city goes on just the same.
        #expect(year.cashFlow == other.cashFlow + year.grantIncome)
        #expect(city.treasury.funds - before == without.treasury.funds - beforeWithout + year.grantIncome)
        #expect(city.census.cityPopulation == without.census.cityPopulation && city.rating == without.rating)
        #expect(city.budget.lastYear == year)
        #expect(grant.yearlyMoney(population: 12_345) == 12_345 && RatingGrant(rating: 35, money: 10).yearlyMoney(population: 12_345) == 123)
    }

    @Test func oneMonthTooLowLosesTheYearAndNotTheNext() throws {
        let city = Self.likedTown(grant: RatingGrant(rating: 1, money: 1000))
        #expect(city.budgetOutlook().yearEnd.grantIncome == city.census.cityPopulation && city.budgetOutlook().soFar.grantIncome == 0)
        city.run(steps: Self.year / 4)
        city.rating.value = -20
        city.run(steps: CityCalendar.stepsPerCount * CityCalendar.countsPerMonth)
        city.rating.value = 60
        #expect(city.rating.lowestThisYear < 0 && city.budgetOutlook().yearEnd.grantIncome == 0)
        #expect(try #require(Self.runToNewYear(city)).grantIncome == 0)
        #expect(city.rating.lowestThisYear == city.rating.value)
        #expect(try #require(Self.runToNewYear(city)).grantIncome > 0)
    }

    @Test func theYearSoFarIsKeptWithTheCity() throws {
        let city = Self.likedTown(grant: RatingGrant(rating: 1, money: 1000))
        city.rating.lowestThisYear = -7
        city.run(steps: 100)
        let opened = try CitySnapshot(of: city).city(definitions: city.definitions).city
        #expect(opened.rating.lowestThisYear == -7 && opened.checksum() == city.checksum())
        // One from before there was a grant has the year from here on.
        var parts = CitySnapshot(of: city).parts
        parts["rating"] = parts["rating"]?.without("lowest")
        let older = try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: city.definitions).city
        #expect(older.rating.lowestThisYear == city.rating.value)
    }

    @Test func aRegionsChecksumCoversTheRatingOnlyWithAGrantForIt() {
        for (grant, counts) in [(RatingGrant(rating: 35, money: 10), true), (nil, false)] {
            let city = Self.likedTown(grant: grant)
            let before = city.checksum()
            city.rating.value += 1
            #expect((city.checksum() != before) == counts)
        }
    }

    @Test func aModChangesTheGrantAndARegionFromBeforeHasNone() throws {
        func reading(_ grant: String, over definitions: CityDefinitions = .base) throws -> RatingGrant? {
            try definitions.applying([SpecFile("test.xml", "<definitions version=\"1\"><economy>\(grant)</economy></definitions>")]).economy.grant
        }
        #expect(CityDefinitions.base.economy.grant != nil)
        #expect(try reading("<grant rating=\"50\" money=\"20\"/>") == RatingGrant(rating: 50, money: 20))
        #expect(try reading("<grant money=\"20\"/>")?.rating == CityDefinitions.base.economy.grant?.rating)
        #expect(try reading("<grant money=\"0\"/>") == nil)
        var none = CityDefinitions.base
        none.economy.grant = nil
        for mistake in ["money=\"5\"", "rating=\"5\"", "rating=\"101\" money=\"5\"", "rating=\"5\" money=\"-1\"", "rating=\"5\" money=\"1001\""] {
            #expect(throws: FormatError.self, "\(mistake)") { try reading("<grant \(mistake)/>", over: none) }
        }
        let folder = URL(fileURLWithPath: "/tmp")
        #expect(try CityDefinitions(rules: CityDefinitions.base.rules { _ in nil }, art: folder).economy.grant == CityDefinitions.base.economy.grant)
        #expect(try CityDefinitions(rules: none.rules { _ in nil }, art: folder).economy.grant == nil)
    }
}
