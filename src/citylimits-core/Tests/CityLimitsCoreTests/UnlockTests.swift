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

    @Test func nothingInTheGameIsLocked() {
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3)
        city.run(steps: 3 * CityCalendar.stepsPerMonth)
        #expect(city.unlocks == CityUnlocks() && city.isUnlocked("Stadium") && city.isUnlocked(CityDefinitions.solarPanel) && CitySnapshot(of: city).parts["unlocks"] == nil)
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
            <facility id="seaport"><unlock when="population" above="8999"/></facility>
            """)
        #expect(definitions.unlocks == [
            "hall": UnlockSpec(needs: [.init(.population, .above(4999)), .init(.crime, .below(40)), .init(.month, .among([12, 1, 2]))], months: 12),
            "NuclearPowerPlant": UnlockSpec(needs: [.init(.powerPlants, .above(0))]), "PoliceStation": UnlockSpec(needs: [.init(.crime, .above(60))]),
            "Seaport": UnlockSpec(needs: [.init(.population, .above(8999))]),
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
        #expect(!CityDefinitions.base.rules { _ in nil }.contains("<unlock"))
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
}
