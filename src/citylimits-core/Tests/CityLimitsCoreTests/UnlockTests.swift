import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

/// What a city has to earn before it can build it.
struct UnlockTests {
    private static func city(_ unlocks: [String: UnlockSpec]) -> CitySimulation {
        var definitions = CityDefinitions.base
        definitions.unlocks = unlocks
        return CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 90_000, definitions: definitions)
    }

    private static let rich = UnlockSpec(needs: [.init(.funds, .above(50_000)), .init(.population, .below(1))], months: 3)

    /// A new town can build all it needs, and each of what's locked comes with people before growth waits on it.
    @Test func theGameLocksOnlyWhatABigCityWants() throws {
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3)
        city.run(steps: 3 * CityCalendar.stepsPerMonth)
        #expect(city.unlocks == CityUnlocks() && city.isUnlocked(CityDefinitions.solarPanel) && CitySnapshot(of: city).parts["unlocks"] == nil)
        let growth: [String: (TileUse, TileUse)] = ["Stadium": (.stadium, .residential), "Seaport": (.seaport, .industrial), "Airport": (.airport, .commercial)]
        #expect(Set(city.definitions.unlocks.keys) == Set(growth.keys))
        for (name, (use, zone)) in growth {
            let people = try #require(city.definitions.unlocks[name]?.milestone)
            #expect(!city.isUnlocked(name) && people <= CityCensus.people(city.definitions.facility(use).demandCap, in: zone))
        }
    }

    @Test func aChallengeHasNoneOfTheGamesLocks() throws {
        func challenge(_ own: String) throws -> CitySimulation {
            let scenario = try ScenarioLoader.parse("<scenario version=\"1\" name=\"Port\" seed=\"3\" ends=\"1901-01\">\(own)<goals><goal measure=\"Population\" atLeast=\"10\"/></goals></scenario>")
            return try ScenarioRunner.open(scenario).city
        }
        let open = try challenge("")
        #expect(open.isUnlocked("Stadium") && open.isUnlocked("Airport"))
        let own = try challenge("<definitions><facility id=\"airport\"><unlock when=\"population\" above=\"99\"/></facility></definitions>")
        #expect(own.isUnlocked("Stadium") && !own.isUnlocked("Airport"))
        // One saved partway through is opened with the game's definitions, and an ordinary city has their locks.
        func reopened(_ city: CitySimulation) throws -> CitySimulation { try CityFiles.read(bytes: CityFiles.bytes(city), definitions: .base).city }
        #expect(try !reopened(open).isUnlocked("Stadium"))
        open.challenge = Challenge.begin(try ScenarioLoader.parse("<scenario version=\"1\" name=\"Port\" seed=\"3\" ends=\"1901-01\"><goals><goal measure=\"Population\" atLeast=\"10\"/></goals></scenario>"), on: open)
        #expect(try reopened(open).isUnlocked("Stadium"))
    }

    /// A region goes by its own rules, so one from before the game locked anything goes on without, and so does one
    /// whose host has a mod that takes a lock away.
    @Test func aRegionLocksOnlyWhatItsRulesDo() throws {
        let without = try Self.reading("<facility id=\"stadium\"><unlock when=\"always\"/></facility>")
        #expect(without.unlocks["Stadium"] == nil && without.unlocks["Airport"] != nil)
        let back = try CityDefinitions(rules: without.rules { _ in nil }, art: URL(fileURLWithPath: "/tmp"))
        #expect(back.unlocks == without.unlocks && back.checksum() == without.checksum())
    }

    @Test func itsEarnedOnceItsNeedsAreMetForLongEnoughAndKept() throws {
        let city = Self.city(["Stadium": Self.rich])
        func pass(_ months: Int) { city.run(steps: months * CityCalendar.stepsPerMonth) }
        pass(2)
        let before = city.unlocks.months["Stadium"]
        #expect(before != nil && !city.isUnlocked("Stadium"))
        // A month without starts it over.
        #expect(city.perform(.setFunds(10)) == .done)
        pass(1)
        #expect(city.unlocks.months.isEmpty && city.perform(.setFunds(90_000)) == .done)
        pass(2)
        #expect(!city.isUnlocked("Stadium"))
        let back = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: city.definitions).city
        #expect(back.unlocks == city.unlocks && back.unlocks.months == ["Stadium": 2])
        back.run(steps: CityCalendar.stepsPerMonth)
        #expect(back.isUnlocked("Stadium") && back.unlocks.months.isEmpty && back.perform(.setFunds(10)) == .done)
        back.run(steps: 4 * CityCalendar.stepsPerMonth)
        #expect(try back.isUnlocked("Stadium") && CityFiles.read(bytes: CityFiles.bytes(back), definitions: city.definitions).city.isUnlocked("Stadium"))
    }

    private static let never = UnlockSpec(needs: [.init(.funds, .below(-1_000_000))])
    private static let stadium = BuildStroke(.stadium, 50, 50)
    private static let panel = BuildStroke(.smallBuilding, 10, 10, type: CityDefinitions.solarPanel)

    @Test func whatStandsIsEarnedAsACityIsOpened() throws {
        let before = Self.city([:])
        #expect(before.perform(.build(Self.stadium)).wasTaken && before.perform(.build(Self.panel)).wasTaken)
        let locked = Self.city(["Stadium": Self.never, "Airport": Self.never, CityDefinitions.solarPanel: Self.never]).definitions
        let city = try CityFiles.read(bytes: CityFiles.bytes(before), definitions: locked).city
        #expect(city.unlocks.earned == ["Stadium", CityDefinitions.solarPanel] && !city.isUnlocked("Airport"))
        // So one that's knocked down at once can be built again.
        #expect(city.perform(.build(BuildStroke(.bulldoze, 50, 50))).wasTaken)
        let again = city.perform(.build(Self.stadium))
        #expect(again.wasTaken, "\(again)")
    }

    @Test func whatsLockedIsRefusedAndCostsNothing() throws {
        let city = Self.city(["Stadium": Self.rich, CityDefinitions.solarPanel: Self.never])
        let refused = CommandResult.built(BuildResult(status: .refused, reason: .locked))
        #expect(city.perform(.build(Self.stadium)) == refused && city.perform(.build(Self.panel)) == refused)
        #expect(city.treasury.funds == 90_000 && city.countBuildings([.stadium]) == 0)
        #expect(city.perform(.build(BuildStroke(.airport, 70, 70))).wasTaken && city.perform(.build(BuildStroke(.zoneResidential, 20, 20))).wasTaken)
        // Enough for the needs again, after the airport's price.
        #expect(city.perform(.setFunds(90_000)) == .done)
        city.run(steps: 3 * CityCalendar.stepsPerMonth)
        #expect(city.perform(.build(Self.stadium)).wasTaken && city.perform(.build(Self.panel)) == refused)
    }

    @Test func buildingForFreeIsntHeldToIt() {
        let city = Self.city(["Stadium": Self.never, CityDefinitions.solarPanel: Self.never])
        city.builder.buildsForFree = true
        #expect(city.perform(.build(Self.stadium)).wasTaken && city.perform(.build(Self.panel)).wasTaken)
    }

    // MARK: In files

    private static func reading(_ entries: String) throws -> CityDefinitions {
        try CityDefinitions.base.applying([SpecFile("unlocks.xml", "<definitions version=\"1\">\(entries)</definitions>")])
    }

    private static let hall = """
        <building id="hall" on="hospital" name="Hall" price="100">
          <unlock when="population" above="4999" months="12"><and when="crime" below="40"/><and when="month" is="12 1 2"/></unlock>
        </building>
        """

    @Test func aFileSaysWhatItTakes() throws {
        let definitions = try Self.reading(Self.hall + """
            <plant id="nuclear"><unlock when="powerPlants" above="0"/></plant><service id="police"><unlock when="crime" above="60"/></service>
            <facility id="seaport"><unlock when="population" above="89"/></facility>
            """)
        #expect(definitions.withoutGameLocks.unlocks == [
            "hall": UnlockSpec(needs: [.init(.population, .above(4999)), .init(.crime, .below(40)), .init(.month, .among([12, 1, 2]))], months: 12),
            "NuclearPowerPlant": UnlockSpec(needs: [.init(.powerPlants, .above(0))]), "PoliceStation": UnlockSpec(needs: [.init(.crime, .above(60))]),
            "Seaport": UnlockSpec(needs: [.init(.population, .above(89))]),
        ])
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3, definitions: definitions)
        #expect(!city.isUnlocked("hall") && !city.isUnlocked("NuclearPowerPlant") && city.isUnlocked("CoalPowerPlant"))
    }

    @Test func aLaterModChangesItOrTakesItAway() throws {
        let first = try Self.reading(Self.hall)
        func then(_ entry: String) throws -> UnlockSpec? {
            try first.applying([SpecFile("later.xml", "<definitions version=\"1\"><building id=\"hall\" on=\"hospital\">\(entry)</building></definitions>")]).unlocks["hall"]
        }
        #expect(try then("") == first.unlocks["hall"] && then("<unlock when=\"always\"/>") == nil)
        #expect(try then("<unlock when=\"brownout\"/>") == UnlockSpec(needs: [.init(.brownout, .isSo)]))
    }

    @Test(arguments: [
        ("<unlock/>", "when"), ("<unlock when=\"luck\"/>", "always"), ("<unlock when=\"population\"/>", "above"),
        ("<unlock when=\"population\" above=\"1\" months=\"0\"/>", "months"), ("<unlock when=\"population\" above=\"1\" months=\"121\"/>", "months"),
        ("<unlock when=\"brownout\"><and when=\"always\"/></unlock>", "always"), ("<unlock when=\"cover:magic\" above=\"1\"/>", "cover:magic"),
        ("<unlock when=\"brownout\">" + String(repeating: "<and when=\"brownout\"/>", count: 8) + "</unlock>", "9 conditions"),
    ])
    func aMistakeIsRefused(_ unlock: String, _ says: String) {
        #expect {
            try Self.reading("<building id=\"hall\" on=\"hospital\" name=\"Hall\">\(unlock)</building>")
        } throws: { ($0 as? FormatError)?.message.contains(says) == true }
    }

    @Test func aRegionsRulesKeepThem() throws {
        let definitions = try Self.reading(Self.hall + "<facility id=\"airport\"><unlock when=\"population\" above=\"11999\"/></facility>")
        let back = try CityDefinitions(rules: definitions.rules { _ in nil }, art: URL(fileURLWithPath: "/tmp"))
        #expect(back.unlocks == definitions.unlocks && back.checksum() == definitions.checksum())
        // Two computers that lock different things don't run the same cities.
        var open = definitions
        open.unlocks = [:]
        #expect(open.checksum() != definitions.checksum())
        let rules = open.rules { _ in nil }
        #expect(try !rules.contains("<unlock") && CityDefinitions(rules: rules, art: URL(fileURLWithPath: "/tmp")).unlocks.isEmpty)
    }

    @Test func aDealWaitsForItsBuildingToUnlock() throws {
        let locked = try Self.reading("<building id=\"tpaw-warehouse\" on=\"hospital\"><unlock when=\"funds\" above=\"500000\"/></building>")
        for (definitions, isOffered) in [(CityDefinitions.base, true), (locked, false)] {
            let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3, definitions: definitions)
            city.census.cityPopulation = 4000
            #expect(city.openDeals.contains { $0.id == Petition.dealID(of: "tpaw-warehouse") } == isOffered)
        }
    }

    @Test func whatsEarnedIsToldOfOnceAndTogether() {
        let city = Self.city(["Stadium": Self.rich, "Airport": Self.rich, "Seaport": UnlockSpec(needs: [.init(.funds, .above(-1))])])
        var told: [[String]] = []
        city.onEvent = { if case .unlocked(let names) = $0 { told.append(names) } }
        city.run(steps: 5 * CityCalendar.stepsPerMonth)
        #expect(told == [["Seaport"], ["Airport", "Stadium"]])
    }

    @Test func whatOnlyStandsAlreadyIsntToldOf() {
        let city = Self.city(["Stadium": Self.never])
        city.builder.buildsForFree = true
        #expect(city.perform(.build(Self.stadium)).wasTaken)
        city.builder.buildsForFree = false
        city.onEvent = { if case .unlocked = $0 { Issue.record("told of it") } }
        city.run(steps: CityCalendar.stepsPerMonth)
        #expect(city.isUnlocked("Stadium"))
    }

    @Test func aCheatUnlocksWhatsLockedOnce() {
        let city = Self.city(["Stadium": Self.never])
        var told: [[String]] = []
        city.onEvent = { if case .unlocked(let names) = $0 { told.append(names) } }
        #expect(city.perform(.unlock("Stadium")) == .done && city.isUnlocked("Stadium") && told == [["Stadium"]])
        #expect(city.perform(.unlock("Stadium")) == .refused(.notLocked) && city.perform(.unlock("Airport")) == .refused(.notLocked) && told.count == 1)
    }

    @Test func progressSaysHowNearEachNeedIs() throws {
        let city = Self.city([
            "Stadium": UnlockSpec(needs: [.init(.funds, .above(180_000)), .init(.taxRate, .below(8))]), "Airport": Self.rich, "Seaport": Self.never,
        ])
        #expect(city.perform(.setTaxRate(7)) == .done && city.unlockProgress(of: "CoalPowerPlant") == nil)
        let stadium = try #require(city.unlockProgress(of: "Stadium"))
        #expect(stadium.needs.map(\.isMet) == [false, true] && stadium.needs.map(\.standing) == [90_000, 7] && stadium.share == 0.5 && !stadium.isEarned)
        #expect(city.unlockProgress(of: "Seaport")?.share == 0)
        city.run(steps: 2 * CityCalendar.stepsPerMonth)
        let airport = try #require(city.unlockProgress(of: "Airport"))
        #expect(airport.months == 2 && abs(airport.share - 2.0 / 3) < 0.001)
        city.run(steps: CityCalendar.stepsPerMonth)
        #expect(city.unlockProgress(of: "Airport")?.share == 1)
    }

    @Test func growthsMilestonesComeFirstInOrder() {
        let people = { (count: Int) in UnlockSpec(needs: [.init(.population, .above(count))]) }
        let city = Self.city(["a": Self.never, "Stadium": people(7_999), "Airport": people(12_000), "Seaport": people(8_999)])
        #expect(city.definitions.unlockNames == ["Stadium", "Seaport", "Airport", "a"])
        #expect(city.definitions.unlocks["Stadium"]?.milestone == 8_000 && city.definitions.unlocks["Airport"]?.milestone == 12_000 && Self.rich.milestone == nil)
    }

    @Test func aPlateIsReadAndKept() throws {
        func read(_ plate: String) throws -> CityDefinitions {
            try Self.reading("<facility id=\"airport\"><unlock when=\"population\" above=\"9\" plate=\"\(plate)\"/></facility>")
        }
        let definitions = try read("A Quiet Year")
        #expect(definitions.unlocks["Airport"]?.plate == "A Quiet Year")
        #expect(try CityDefinitions(rules: definitions.rules { _ in nil }, art: URL(fileURLWithPath: "/tmp")).unlocks == definitions.unlocks)
        #expect(throws: FormatError.self) { try read(String(repeating: "a", count: SpecFormat.maxPlateLength + 1)) }
        #expect(throws: FormatError.self) { try read("") }
    }

    // MARK: Rewards

    private static let given = UnlockSpec(needs: [.init(.funds, .above(-1))], isReward: true)

    @Test func aRewardIsFreeAndOneToACity() throws {
        let city = Self.city(["Stadium": Self.given])
        #expect(city.perform(.build(Self.stadium)) == .built(BuildResult(status: .refused, reason: .locked)))
        city.run(steps: CityCalendar.stepsPerMonth)
        let funds = city.treasury.funds
        #expect(city.perform(.build(Self.stadium)).wasTaken && city.treasury.funds == funds && city.stands("Stadium"))
        let second = BuildStroke(.stadium, 60, 60)
        #expect(city.perform(.build(second)) == .built(BuildResult(status: .refused, reason: .oneToACity)))
        // One that's gone, undone or bulldozed, can be placed again.
        #expect(city.perform(.undo).wasTaken && !city.stands("Stadium") && city.perform(.build(second)).wasTaken)
        #expect(city.perform(.build(BuildStroke(.bulldoze, 60, 60))).wasTaken && city.perform(.build(Self.stadium)).wasTaken)
        // The scenario editor isn't held to it.
        city.builder.buildsForFree = true
        #expect(city.perform(.build(second)).wasTaken)
    }

    @Test func aModsRewardNeedsNoPriceAndADragPlacesOne() throws {
        let definitions = try Self.reading("""
            <building id="gazebo" on="smallBuilding" name="Gazebo"><unlock when="funds" above="0" reward="true"/></building>
            <building id="kiosk" on="smallBuilding" name="Kiosk"><unlock when="funds" above="0"/></building>
            """)
        #expect(definitions.isReward("gazebo") && definitions.building("gazebo").map(definitions.isForSale) == true && definitions.building("kiosk").map(definitions.isForSale) == false)
        #expect(try CityDefinitions(rules: definitions.rules { _ in nil }, art: URL(fileURLWithPath: "/tmp")).unlocks == definitions.unlocks)
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .trees, count: 12000)), seed: 7, funds: 500, definitions: definitions)
        city.run(steps: CityCalendar.stepsPerMonth)
        let funds = city.treasury.funds
        var drag = BuildStroke(.smallBuilding, 20, 20, type: "gazebo")
        drag.drag(to: 30, 30)
        // Clearing the trees is free too.
        #expect(city.perform(.build(drag)) == .built(BuildResult(status: .built, reason: .none, cost: 0, tilesChanged: 4)) && city.treasury.funds == funds)
        #expect(city.perform(.build(BuildStroke(.smallBuilding, 40, 40, type: "kiosk"))) == .built(BuildResult(status: .refused, reason: .notForSale)))
    }

    // MARK: Growth

    private static func grow(_ city: CitySimulation, to people: Int) {
        city.census.cityPopulation = people
        city.payForGrowth()
    }

    @Test func aCityIsPaidForGrowingOnce() {
        var definitions = CityDefinitions.engine
        definitions.economy.growthCash = [GrowthCash(people: 100, money: 5), GrowthCash(people: 200, money: 7), GrowthCash(people: 900, money: 11)]
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3, funds: 1000, definitions: definitions)
        var told: [[Int]] = []
        city.onEvent = { if case .grew(let people, let money) = $0 { told.append([people, money]) } }
        for people in [99, 100, 40, 150, 100, 950, 20, 5000] { Self.grow(city, to: people) }
        // The last two at once are told of as one.
        #expect(told == [[100, 5], [900, 18]] && city.treasury.funds == 1023)
    }

    @Test func aCityFromBeforeIsPaidOnlyForWhatItGrowsToNext() throws {
        var definitions = CityDefinitions.engine
        definitions.economy.growthCash = [GrowthCash(people: 100, money: 5), GrowthCash(people: 900, money: 11)]
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3, funds: 1000, definitions: definitions)
        let new = city.checksum()
        city.mostPeople = nil
        #expect(city.checksum() == new)
        var opened = try CitySnapshot(of: city).city(definitions: definitions).city
        #expect(opened.mostPeople == nil)
        Self.grow(opened, to: 500)
        #expect(opened.treasury.funds == 1000 && opened.mostPeople == 500)
        // It's kept, so a city that's saved isn't paid twice.
        opened = try CitySnapshot(of: opened).city(definitions: definitions).city
        Self.grow(opened, to: 500)
        #expect(opened.mostPeople == 500 && opened.treasury.funds == 1000)
        Self.grow(opened, to: 900)
        #expect(opened.treasury.funds == 1011)
    }

    @Test func aModChangesWhatGrowthPays() throws {
        let first = try Self.reading("<economy><growthCash people=\"300\" money=\"9\"/><growthCash people=\"70\" money=\"4\"/></economy>")
        let own = first.economy.growthCash.filter { [70, 300].contains($0.people) }
        #expect(own == [GrowthCash(people: 70, money: 4), GrowthCash(people: 300, money: 9)])
        let then = try first.applying([SpecFile("later.xml", "<definitions version=\"1\"><economy><growthCash people=\"70\" money=\"0\"/></economy></definitions>")])
        #expect(!then.economy.growthCash.contains { $0.people == 70 } && then.economy.growthCash.contains { $0.people == 300 })
        #expect(try CityDefinitions(rules: then.rules { _ in nil }, art: URL(fileURLWithPath: "/tmp")).economy == then.economy)
        for mistake in ["people=\"0\" money=\"1\"", "people=\"5\"", "money=\"5\"", "people=\"5\" money=\"-1\""] {
            #expect(throws: FormatError.self, "\(mistake)") { try Self.reading("<economy><growthCash \(mistake)/></economy>") }
        }
    }

    @Test(arguments: [(DemandCaps.residential, CityCondition.needsStadium), (.commercial, .needsAirport), (.industrial, .needsSeaport)])
    func anAdvisorExplainsGrowthThatsHeldBack(_ cap: DemandCaps, _ condition: CityCondition) throws {
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3)
        city.census.cityPopulation = 9000
        let topic = try #require(city.definitions.advisorTopics.first { $0.condition == condition })
        #expect(!topic.holds(in: city) && city.definitions.advisors.contains { $0.id == topic.advisor })
        city.facilities.caps = cap
        #expect(topic.holds(in: city) && city.definitions.advisorTopics.filter { [.needsStadium, .needsAirport, .needsSeaport].contains($0.condition) && $0.holds(in: city) } == [topic])
    }
}
