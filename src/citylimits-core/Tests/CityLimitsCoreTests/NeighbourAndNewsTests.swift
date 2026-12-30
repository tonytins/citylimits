import CityLimitsText
import CityLimitsFiles
import Testing

@testable import CityLimitsCore

struct NeighbourTests {
    private static func grass(_ size: Int = 16) -> TileMap {
        TileMap(width: size, height: size, terrain: Array(repeating: .grass, count: size * size))
    }

    /// A coal plant, and a line from it off the east of the map.
    static func joinedEast() -> TestCity {
        let city = TestCity(funds: 10_000, size: 16)
        city.builder.apply(BuildStroke(.coalPowerPlant, 8, 5))
        city.drag(.powerLine, from: (11, 5), to: (15, 5))
        return city
    }

    // From the C# build's CityNeighbours for the same seeds.
    @Test(arguments: [
        (Int32(2000), ["Redfield 9364 74", "Westbrook 7800 127", "Clearwater 4661 93", "Harborview 2642 135"]),
        (Int32(-7), ["Lakemont 9428 127", "Hillcrest 3326 97", "Southvale 6862 56", "Clearwater 7329 139"]),
    ])
    func theSeedNamesTheNeighboursAsTheCSharpBuildDid(seed: Int32, expected: [String]) {
        let neighbours = CityNeighbours(map: Self.grass(), seed: seed)
        #expect(neighbours.all.map { "\($0.name) \($0.start) \($0.share)" } == expected)
    }

    @Test func roadsAndRailOffTheMapLiftDemand() {
        let city = TestCity(size: 16)
        var road = BuildStroke(.road, 10, 5)
        road.drag(to: 15, 5)
        city.builder.apply(road)
        let neighbours = CityNeighbours(map: city.map, seed: 1)
        #expect(neighbours.connections(to: .east) == [.road])
        #expect(neighbours.connections(to: .west) == [])
        #expect(neighbours.demandNudge() == (0, CityNeighbours.roadDemand, CityNeighbours.roadDemand))
    }

    @Test func aDealIsOfferedOverAPowerLineTakenAndBroken() {
        let city = Self.joinedEast()
        let neighbours = CityNeighbours(map: city.map, seed: 1)

        #expect(neighbours.propose(population: 100, brownedOut: true, capacity: 0, used: 0, at: 0) == nil)
        let offer = neighbours.propose(population: 5000, brownedOut: true, capacity: 700, used: 700, at: 0)
        #expect(offer?.side == .east && offer?.kind == .cityBuys && offer?.power == CityNeighbours.powerSold)
        #expect(neighbours.propose(population: 5000, brownedOut: true, capacity: 700, used: 700, at: 0) == nil)

        let deal = offer.map { neighbours.sign($0.side, $0.kind, power: $0.power, money: $0.money, years: $0.years, at: 10) }
        #expect(neighbours.offer == nil && deal?.money == 3 * neighbours.neighbour(.east).charges)
        #expect(neighbours.powerTraded() == CityNeighbours.powerSold)
        #expect(neighbours.yearlyMoney() == (0, deal?.money ?? 0))

        #expect(neighbours.breakDeal(with: .east, at: 20) != nil)
        #expect(neighbours.holdsGrudge(.east, at: 21))
        #expect(neighbours.propose(population: 5000, brownedOut: true, capacity: 700, used: 700, at: 21) == nil)
    }

    /// A line that leads nowhere sells nothing, however much power the city has, until it's joined to a plant again.
    @Test func aLooseLineCarriesNoPower() {
        let city = Self.joinedEast()
        city.drag(.powerLine, from: (0, 12), to: (0, 12))
        let neighbours = CityNeighbours(map: city.map, seed: 1)
        #expect(neighbours.connections(to: .west) == [.power] && !neighbours.hasLiveLine(to: .west) && neighbours.hasLiveLine(to: .east))
        #expect(neighbours.propose(population: 5000, brownedOut: false, capacity: 2000, used: 100, at: 0)?.side == .east)
        _ = neighbours.sign(.east, .citySells, power: 500, money: 200, years: 10, at: 0)
        #expect(neighbours.powerTraded() == -500 && neighbours.yearlyMoney() == (200, 0))
        // Cut in the middle, the end at the border is still there.
        city.drag(.bulldoze, from: (13, 5), to: (13, 5))
        #expect(neighbours.connections(to: .east) == [.power] && neighbours.powerTraded() == 0 && neighbours.yearlyMoney() == (0, 0))
        city.drag(.powerLine, from: (13, 5), to: (13, 5))
        #expect(neighbours.powerTraded() == -500 && neighbours.yearlyMoney() == (200, 0))
    }

    @Test func anOfferIsTakenAndItsDealEnds() {
        let city = TestCity(funds: 10_000, size: 16)
        city.builder.apply(BuildStroke(.coalPowerPlant, 6, 5))
        city.drag(.powerLine, from: (0, 5), to: (4, 5))
        let neighbours = CityNeighbours(map: city.map, seed: 1)
        let offer = neighbours.propose(population: 5000, brownedOut: false, capacity: 2000, used: 100, at: 0)
        #expect(offer?.kind == .citySells && offer?.power == 500)
        let deal = neighbours.sign(.west, .citySells, power: 500, money: offer!.money, years: offer!.years, at: 0)
        #expect(neighbours.expire(at: deal.endStep - 1).isEmpty)
        #expect(neighbours.expire(at: deal.endStep) == [deal])
        #expect(neighbours.deals.isEmpty)
    }

    /// The `autorenew` cheat, which a save keeps, and which a region's older versions don't notice while it's off.
    @Test func aDealRenewsItselfWithTheCheat() throws {
        let city = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7)
        let (plain, end) = (city.checksum(), city.tickCount + 5)
        #expect(city.perform(.setAutoRenew(true)) == .done && city.checksum() != plain)
        let deal = Deal(side: .east, kind: .citySells, power: 400, money: 160, endStep: end)
        city.neighbours.deals = [deal]
        let opened = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: .base).city
        for neighbours in [city.neighbours, opened.neighbours] {
            #expect(neighbours.expire(at: end - 1).isEmpty && neighbours.deals == [deal])
            #expect(neighbours.expire(at: end + 3).isEmpty)
            let renewed = try #require(neighbours.deals.first)
            #expect(renewed.endStep == end + CityNeighbours.termYears * CityCalendar.stepsPerYear && renewed.money == 160 && renewed.power == 400)
            // A real city there has made no such deal, so it ends.
            neighbours.nextDoor[.east] = CityNextDoor(name: "Hill Town", people: 5, joined: [])
            #expect(neighbours.expire(at: renewed.endStep) == [renewed] && neighbours.deals.isEmpty)
            neighbours.nextDoor = [:]
        }
        #expect(city.perform(.setAutoRenew(false)) == .done && city.checksum() == plain)
    }
}

struct CityNextDoorTests {
    private static let hill = CityNextDoor(name: "Hill Town", people: 1200, joined: [.road, .power])

    private static func line(_ action: BuildAction, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) -> BuildStroke {
        var stroke = BuildStroke(action, x1, y1)
        stroke.drag(to: x2, y2)
        return stroke
    }

    @Test func onlyWhatMeetsAtTheBorderIsJoined() {
        let (here, there) = (TestCity(size: 16), TestCity(size: 16))
        here.builder.apply(Self.line(.road, 10, 5, 15, 5))
        here.builder.apply(Self.line(.rail, 10, 8, 15, 8))
        there.builder.apply(Self.line(.road, 0, 5, 4, 5))
        there.builder.apply(Self.line(.rail, 0, 9, 4, 9))
        there.builder.apply(Self.line(.powerLine, 0, 2, 4, 2))
        #expect(CityNeighbours.joined(here.map, .east, there.map) == [.road])
        #expect(CityNeighbours.joined(there.map, .west, here.map) == [.road])
        #expect(CityNeighbours.joined(here.map, .west, there.map) == [])
    }

    @Test func aRealCityOffersNoMadeUpDealsAndAnOldOneRunsOn() {
        let city = NeighbourTests.joinedEast()
        let neighbours = CityNeighbours(map: city.map, seed: 1)
        _ = neighbours.propose(population: 5000, brownedOut: true, capacity: 700, used: 700, at: 0)
        _ = neighbours.sign(.east, .cityBuys, power: 300, money: 180, years: 10, at: 0)
        neighbours.nextDoor[.east] = Self.hill
        #expect(neighbours.powerTraded() == CityNeighbours.powerSold)

        neighbours.deals = []
        #expect(neighbours.propose(population: 5000, brownedOut: true, capacity: 700, used: 700, at: 0) == nil)
        neighbours.nextDoor[.east] = nil
        #expect(neighbours.propose(population: 5000, brownedOut: true, capacity: 700, used: 700, at: 0) != nil)
    }

    @Test func aSaveKeepsWhoIsNextDoorAndACityWithNobodySaysSo() throws {
        let city = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7)
        let alone = city.checksum()
        #expect(CitySnapshot(of: city).parts["neighbours"]?.field("nextDoor") == .array([]))
        #expect(city.perform(.setNextDoor(.east, Self.hill)).wasTaken && city.perform(.setNextDoor(.south, CityNextDoor(name: "Port", people: 0, joined: []))).wasTaken)
        let opened = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: .base).city
        #expect(opened.neighbours.nextDoor == city.neighbours.nextDoor && opened.checksum() == city.checksum())
        #expect(city.checksum() != alone)
        for side in [Side.east, .south] { city.perform(.setNextDoor(side, nil)) }
        #expect(city.checksum() == alone)
    }

    @Test(arguments: [
        #"[{"side":"up","name":"Hill","people":1,"joined":[]}]"#, #"[{"side":"east","name":"","people":1,"joined":[]}]"#,
        #"[{"side":"east","name":"Hill","people":-1,"joined":[]}]"#, #"[{"side":"east","name":"Hill","people":1,"joined":["path"]}]"#,
        #"[{"side":"east","name":"Hill","people":1,"joined":[]},{"side":"east","name":"Port","people":1,"joined":[]}]"#,
    ])
    func aBadCityNextDoorIsRefused(cities: String) throws {
        let wrong = #expect(throws: FormatError.self) {
            try Fixtures.open(SimulationParityTests.scriptedTown(), withNeighbours: "nextDoor", as: JSON.parse(cities))
        }
        #expect(wrong?.message.hasPrefix("neighbours.nextDoor[") == true)
    }
}

struct MoneyCrossedTests {
    private static func city(funds: Int = 20_000) -> CitySimulation {
        let city = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7)
        city.treasury.restore(funds)
        city.perform(.setNextDoor(.east, CityNextDoor(name: "Hill Town", people: 5, joined: [])))
        return city
    }

    @Test func aCitySendsUpToWhatItHasAndATotalOnlyOnce() {
        let city = Self.city()
        var news: [MoneyNews] = []
        city.onEvent = { if case .money(let item) = $0 { news.append(item) } }
        #expect(city.perform(.sendMoney(.east, total: 5000)).wasTaken)
        #expect(city.perform(.sendMoney(.east, total: 5000)) == .refused(.badAmount))
        #expect(city.perform(.sendMoney(.east, total: -1)) == .refused(.badAmount))
        #expect(city.perform(.sendMoney(.east, total: .max)) == .refused(.badAmount))
        #expect(city.perform(.sendMoney(.east, total: 20_001)) == .refused(.notEnoughMoney))
        #expect(city.perform(.sendMoney(.west, total: 5)) == .refused(.noCityThere))
        #expect(city.treasury.funds == 15_000)
        #expect(city.perform(.sendMoney(.east, total: 20_000)).wasTaken && city.treasury.funds == 0)
        #expect(news.map(\.amount) == [5000, 15_000] && news.allSatisfy { !$0.isReceived && $0.name == "Hill Town" })
    }

    @Test func whatArrivesIsTheRestOfTheTotal() {
        let city = Self.city()
        for total in [300, 300, 1000] { city.perform(.receiveMoney(.east, total: total)) }
        #expect(city.treasury.funds == 21_000 && city.neighbours.money[.east] == MoneyCrossed(received: 1000))
        // One that began again takes nothing back.
        city.perform(.receiveMoney(.east, total: 0))
        city.perform(.receiveMoney(.east, total: 50))
        #expect(city.treasury.funds == 21_050)
    }

    @Test func aFullTreasuryLeavesTheRestForLater() {
        let city = Self.city(funds: MoneyCrossed.mostFunds - 100)
        #expect(city.perform(.receiveMoney(.east, total: 250)).wasTaken)
        #expect(city.perform(.receiveMoney(.east, total: 250)) == .refused(.treasuryFull))
        #expect(city.treasury.funds == MoneyCrossed.mostFunds)
        city.treasury.restore(0)
        #expect(city.perform(.receiveMoney(.east, total: 250)).wasTaken && city.treasury.funds == 150)
    }

    @Test func aSaveKeepsItUntilTheCityLeavesItsRegion() throws {
        let city = Self.city()
        city.perform(.sendMoney(.east, total: 5000))
        city.perform(.receiveMoney(.south, total: 70))
        let opened = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: .base).city
        #expect(opened.neighbours.money == [.east: MoneyCrossed(sent: 5000), .south: MoneyCrossed(received: 70)])
        #expect(opened.checksum() == city.checksum())
        opened.neighbours.leaveRegion()
        let left = try CityFiles.read(bytes: CityFiles.bytes(opened), definitions: .base).city
        #expect(left.neighbours.money.isEmpty && left.neighbours.nextDoor.isEmpty)
    }

    @Test(arguments: [
        #"[{"side":"up","sent":1,"received":1}]"#, #"[{"side":"east","sent":-1,"received":1}]"#, #"[{"side":"east","sent":1}]"#,
        #"[{"side":"east","sent":1,"received":1000000000000001}]"#, #"[{"side":"east","sent":1,"received":1},{"side":"east","sent":1,"received":1}]"#,
    ])
    func badTotalsAreRefused(sides: String) throws {
        let wrong = #expect(throws: FormatError.self) {
            try Fixtures.open(SimulationParityTests.scriptedTown(), withNeighbours: "money", as: JSON.parse(sides))
        }
        #expect(wrong?.message.hasPrefix("neighbours.money[") == true)
    }
}

struct NewsTests {
    @Test func urgentNewsGoesFirstAndHeadlinesMakeWay() {
        var queue = NewsQueue()
        queue.post(NewsItem("Flavour", kind: .headline))
        queue.post(NewsItem("Advice", kind: .advisory))
        queue.post(NewsItem("Fire!", kind: .disaster))
        queue.post(NewsItem("Fire!", kind: .disaster))
        queue.post(NewsItem("   ", kind: .disaster))
        #expect(queue.count == 3)
        #expect(queue.next()?.text == "Fire!")
        #expect(queue.next()?.text == "Advice")
        #expect(queue.next()?.text == "Flavour")
        #expect(queue.next() == nil)

        for index in 0..<NewsQueue.capacity { queue.post(NewsItem("Line \(index)", kind: index == 3 ? .headline : .advisory)) }
        queue.post(NewsItem("One more", kind: .advisory))
        #expect(queue.count == NewsQueue.capacity)
        var texts: [String] = []
        while let item = queue.next() { texts.append(item.text) }
        #expect(!texts.contains("Line 3"))
        #expect(texts.last == "One more")
    }

    @Test func aDisasterHoldsBackAllButItsLinesAndTheGamesNotices() {
        var queue = NewsQueue()
        queue.post(NewsItem("Flavour", kind: .headline))
        queue.post(NewsItem("Crime is up", kind: .advisory))
        queue.post(NewsItem("Saved", kind: .notice))
        queue.post(NewsItem("Fire!", kind: .disaster))
        #expect(queue.nextDuringDisaster()?.text == "Fire!")
        #expect(queue.nextDuringDisaster()?.text == "Saved")
        #expect(queue.nextDuringDisaster() == nil && queue.nextNotice() == nil)
        queue.post(NewsItem("Saved Again", kind: .notice))
        #expect(queue.nextNotice()?.text == "Saved Again")
        #expect(queue.next()?.text == "Crime is up")
        #expect(queue.next()?.text == "Flavour")
    }

    @Test func aFullQueueKeepsItsDisaster() {
        var queue = NewsQueue()
        queue.post(NewsItem("Fire!", kind: .disaster))
        for index in 0..<NewsQueue.capacity { queue.post(NewsItem("Line \(index)", kind: .advisory)) }
        #expect(queue.count == NewsQueue.capacity)
        #expect(queue.next()?.text == "Fire!")
        #expect(queue.next()?.text == "Line 1")
    }

    @Test func theDeskMarksMilestonesAndTheNewYear() throws {
        let city = SimulationParityTests.scriptedTown()
        city.rename("Riverton")
        var desk = NewsDesk(city: city, headlines: GameText.english.ticker().headlines)
        var random = SeededGenerator(seed: 5)
        city.census.cityPopulation = 1200
        #expect(desk.next(for: city, mayor: "Mayor", random: &random)?.text == "Riverton Tops 1,000 People")
        city.run(steps: CityCalendar.stepsPerYear)
        #expect(desk.next(for: city, mayor: "Mayor", random: &random)?.text == "Happy New Year From Riverton: Welcome To 1901")
        for _ in 0..<200 {
            let text = try #require(desk.next(for: city, mayor: "Mayor", random: &random)?.text)
            #expect(!text.contains("{city}") && !text.contains("{year}"))
        }
    }

    @Test func aHeadlineNamesTheMayor() {
        let city = SimulationParityTests.scriptedTown()
        city.rename("Riverton")
        var desk = NewsDesk(city: city, headlines: Headlines(flavour: ["Cyclists Ask {mayor} Of {city} For A Lane"], populationMilestone: [], newYear: [], reactive: [:]))
        var random = SeededGenerator(seed: 5)
        #expect(desk.next(for: city, mayor: "Mayor Ann", random: &random)?.text == "Cyclists Ask Mayor Ann Of Riverton For A Lane")
    }

    @Test func storiesAreToldInOrderAndNeverTwiceRunning() {
        let city = SimulationParityTests.scriptedTown()
        city.census.cityPopulation = 100
        let stories = [["a1", "a2", "a3"], ["b1", "b2"], []]
        let headlines = Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: [:], stories: stories)
        var desk = NewsDesk(city: city, headlines: headlines)
        var random = SeededGenerator(seed: 5)
        let told = (0..<headlines.pace.stories * 10).map { _ in desk.next(for: city, mayor: "Mayor", random: &random)?.text }
        let lines = told.compactMap { $0 == "flavour" ? nil : $0 }
        #expect(told[headlines.pace.stories - 1] != "flavour")
        #expect(lines == ["a1", "a2", "a3", "b1", "b2", "a1", "a2", "a3", "b1", "b2"] || lines == ["b1", "b2", "a1", "a2", "a3", "b1", "b2", "a1", "a2", "a3"])
    }

    @Test func tipsComeRoundOftenerBeforeAnyoneLivesHere() {
        let city = SimulationParityTests.scriptedTown()
        let headlines = Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: [:], tips: ["a", "b"])
        for (people, every) in [(0, headlines.pace.tipsInEmptyCity), (100, headlines.pace.tips)] {
            city.census.cityPopulation = people
            var desk = NewsDesk(city: city, headlines: headlines)
            var random = SeededGenerator(seed: 5)
            let items = (0..<every * 4).compactMap { _ in desk.next(for: city, mayor: "Mayor", random: &random) }
            #expect(items.allSatisfy { ($0.kind == .tip) == ($0.text != "flavour") })
            let told = items.map(\.text)
            #expect(told.enumerated().allSatisfy { ($0.offset % every == every - 1) == ($0.element != "flavour") })
            // Each once before either comes round again.
            let tips = told.filter { $0 != "flavour" }
            #expect(Set(tips.prefix(2)) == ["a", "b"] && Set(tips.suffix(2)) == ["a", "b"])
            // Turned off, they leave no gap.
            #expect((0..<every * 4).allSatisfy { _ in desk.next(for: city, mayor: "Mayor", givesTips: false, random: &random)?.text == "flavour" })
        }
    }

    @Test func aCityWithNobodyInItHasNoStoriesOrShortages() {
        let city = SimulationParityTests.scriptedTown()
        city.census.cityPopulation = 0
        (city.demand.residential, city.demand.commercial, city.demand.industrial) = (CityDemand.residentialLimit, CityDemand.businessLimit, CityDemand.businessLimit)
        let words = ["housingShortage": "homes", "shopsWanted": "shops", "jobsWanted": "jobs"]
        let shortages = NewsTrigger.games.compactMap { trigger in words[trigger.id].map { CityNewsLines(trigger: trigger, lines: [$0]) } }
        let headlines = Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: [:], news: shortages, stories: [["story"]])
        var desk = NewsDesk(city: city, headlines: headlines)
        var random = SeededGenerator(seed: 5)
        for _ in 0..<50 { #expect(desk.next(for: city, mayor: "Mayor", random: &random)?.text == "flavour") }
        city.census.cityPopulation = 100
        let told = Set((0..<50).map { _ in desk.next(for: city, mayor: "Mayor", random: &random)?.text })
        #expect(told == ["flavour", "story", "homes", "shops", "jobs"])
    }

    // A desk with the occasion's name for each of its lines, and what it tells in so many headlines.
    private static func told(_ city: CitySimulation, headlines count: Int) -> [String] {
        let reactive = Dictionary(uniqueKeysWithValues: Disaster.allCases.map { (HeadlineOccasion.signs(of: $0), ["\($0)"]) })
        var desk = NewsDesk(city: city, headlines: Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: reactive))
        var random = SeededGenerator(seed: 5)
        return (0..<count).compactMap { _ in desk.next(for: city, mayor: "Mayor", random: &random)?.text }.filter { $0 != "flavour" }
    }

    @Test func onlyDisastersThatCouldStrikeAreHintedAt() {
        let city = SimulationParityTests.scriptedTown()
        city.census.cityPopulation = 100
        #expect(Set(Self.told(city, headlines: 300)) == ["fire", "flood", "earthquake", "tornado"])

        city.maps.pollutionAverage = CitySimulation.monsterPollution + 1
        city.power.nuclearPlants = 1
        city.vehicles.plane = Plane(x: 0, y: 0, frame: 1, destinationX: 0, destinationY: 0)
        city.vehicles.ship = Ship(x: 0, y: 0, frame: 1, newDirection: 1, count: 1)
        #expect(Set(Self.told(city, headlines: 300)) == Set(Disaster.allCases.map { "\($0)" }))

        city.perform(.setDisasters([.tornado]))
        #expect(Set(Self.told(city, headlines: 300)) == ["tornado"])
        city.census.cityPopulation = 0
        #expect(Self.told(city, headlines: 300).isEmpty)
    }

    @Test func aChallengesDisasterIsHintedAtBeforeItsDate() {
        let city = SimulationParityTests.scriptedTown()
        city.perform(.setDisasters([]))
        let strike = city.tickCount + DisasterRisk.stepsAhead + 1
        city.challenge = Challenge(name: "", description: nil, goals: [], endStep: strike * 2, actions: [], events: [(strike, .earthquake)], won: nil)
        #expect(Self.told(city, headlines: 50).isEmpty)

        city.run(steps: 1)
        let before = city.checksum()
        #expect(Self.told(city, headlines: 1) == ["earthquake"])
        #expect(Self.told(city, headlines: 13) == ["earthquake", "earthquake"])
        #expect(city.checksum() == before)

        city.run(steps: DisasterRisk.stepsAhead + 1)
        #expect(city.challenge?.upcomingEvents.isEmpty == true)
        #expect(Self.told(city, headlines: 50).isEmpty)
    }

    @Test func aDeskWithNoLinesHasNoNews() {
        let city = SimulationParityTests.scriptedTown()
        var desk = NewsDesk(city: city, headlines: Headlines(flavour: [], populationMilestone: [], newYear: [], reactive: [.fireSigns: []]))
        var random = SeededGenerator(seed: 5)
        for _ in 0..<50 { #expect(desk.next(for: city, mayor: "Mayor", random: &random) == nil) }
    }

    @Test func numbersAreGroupedByThousands() {
        #expect(NewsDesk.grouped(500) == "500")
        #expect(NewsDesk.grouped(250_000) == "250,000")
        #expect(NewsDesk.grouped(1_000_000) == "1,000,000")
    }
}

struct TrainTests {
    @Test func aTrainRunsAlongTheRailAndNeverLeavesIt() {
        let city = TestCity(size: 16)
        var rail = BuildStroke(.rail, 1, 5)
        rail.drag(to: 14, 5)
        city.builder.apply(rail)
        var train = Train()
        var random = SeededGenerator(seed: 3)
        for _ in 0..<2000 {
            train.step(map: city.map, population: 1000, random: &random)
            if train.isRunning {
                #expect(city.map[train.x / 16, train.y / 16].isRail)
            }
        }
    }
}
