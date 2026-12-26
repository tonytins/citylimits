import CityLimitsFiles
import Testing

@testable import CityLimitsCore

/// What mods' scripts have going in a city: what it changes, what it earns and costs, how long it lasts, and where it's kept.
struct ModEffectTests {
    private static func definitions(_ mods: [String]) -> CityDefinitions {
        var definitions = CityDefinitions.base
        definitions.mods = mods.map { AppliedMod(id: $0, name: $0.capitalized) }
        return definitions
    }

    // Past its first year, which is one count long and settled at once.
    private static func city(_ mods: [String] = ["fair"]) -> CitySimulation {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 9000, definitions: definitions(mods))
        city.run(steps: CityCalendar.stepsPerMonth)
        return city
    }

    private static func effect(_ id: String = "rides", of mod: String = "fair", money: Int = 0, changes: [OrdinanceEffect: Int] = [:], months: Int? = nil) -> ModEffect {
        ModEffect(mod: mod, id: id, name: "Big Rides", money: money, changes: changes, months: months)
    }

    private static func reopened(_ city: CitySimulation, _ mods: [String] = ["fair"]) throws -> CitySimulation {
        try CityFiles.read(bytes: CityFiles.bytes(city), definitions: definitions(mods)).city
    }

    @Test func itChangesTheCityUntilItsLifted() {
        let city = Self.city()
        #expect(city.perform(.setEffect(Self.effect(changes: [.traffic: 50, .industrialPollution: -20, .crime: 12, .powerCapacity: 10]))) == .done)
        #expect(city.traffic.tripPercent == 150 && city.maps.industryPollutionPercent == 80 && city.effect(.crime) == 12 && city.scaled(.powerCapacity, 700) == 770)
        // Set again, it takes the place of what it was.
        #expect(city.perform(.setEffect(Self.effect(changes: [.traffic: -10]))) == .done)
        #expect(city.traffic.tripPercent == 90 && city.maps.industryPollutionPercent == 100 && city.effect(.crime) == 0 && city.modEffects.count == 1)
        city.run(steps: 24 * CityCalendar.stepsPerMonth)
        #expect(city.traffic.tripPercent == 90)
        #expect(city.perform(.liftEffect("rides", of: "fair")) == .done)
        #expect(city.traffic.tripPercent == 100 && city.modEffects.isEmpty)
        #expect(city.perform(.liftEffect("rides", of: "fair")) == .refused(.noEffect))
    }

    @Test func itAddsToTheOrdinancesButModsTogetherGoNoFurtherThanOne() {
        let city = Self.city(["fair", "feud"])
        #expect(city.perform(.setOrdinance("neighbourhoodWatch", enacted: true)) == .done)
        let watch = city.ordinances.effect(.crime)
        #expect(watch < 0 && city.perform(.setEffect(Self.effect(changes: [.crime: 5, .fires: -80]))) == .done)
        #expect(city.effect(.crime) == watch + 5)
        #expect(city.perform(.setEffect(Self.effect(of: "feud", changes: [.fires: -80]))) == .done)
        #expect(city.effect(.fires) == -100)
    }

    /// A year of one pays a year's money, wherever in the year it starts, and it's told of once it's over.
    @Test(arguments: [1, 6]) func itPaysByTheMonthAndEndsByItself(late: Int) {
        let city = Self.city(["fair"]), without = Self.city(["fair"])
        for one in [city, without] { one.run(steps: late * CityCalendar.stepsPerMonth) }
        var over: [ModEffect] = []
        city.onEvent = { if case .effectOver(let effect) = $0 { over.append(effect) } }
        #expect(city.perform(.setEffect(Self.effect("grant", money: 1200, months: 12))) == .done)
        #expect(city.perform(.setEffect(Self.effect("rent", money: -480, months: 3))) == .done)
        #expect(city.modEffects.map(\.monthsLeft) == [12, 3])
        // What the budget says the year comes to is what it comes to.
        let expected = city.budgetOutlook().yearEnd
        for one in [city, without] { one.run(steps: 3 * CityCalendar.stepsPerMonth) }
        #expect(over.map(\.id) == ["rent"] && city.modEffects.map(\.monthsLeft) == [9])
        for one in [city, without] { one.run(steps: 9 * CityCalendar.stepsPerMonth) }
        #expect(over.map(\.id) == ["rent", "grant"] && city.modEffects.isEmpty)
        #expect(city.budget.lastYear?.mods.map(\.cost) == expected.mods.map(\.cost) && city.budget.lastYear?.modIncome == expected.modIncome)
        for one in [city, without] { one.run(steps: 12 * CityCalendar.stepsPerMonth) }
        #expect(city.treasury.funds - without.treasury.funds == 1200 - 480 / 4, "\(city.treasury.funds) \(without.treasury.funds)")
    }

    @Test func aLineLastsTheYearInTheBudget() throws {
        let city = Self.city()
        #expect(city.perform(.setEffect(Self.effect("grant", money: 4800))) == .done)
        #expect(city.estimateBudget().modIncome == 4800 && city.estimateBudget().income >= 4800)
        city.run(steps: CityCalendar.stepsPerMonth)
        #expect(city.perform(.liftEffect("grant", of: "fair")) == .done)
        let outlook = city.budgetOutlook()
        #expect(outlook.soFar.mods == [.init(mod: "fair", id: "grant", name: "Big Rides", income: 400, cost: 0)] && outlook.yearEnd.mods == outlook.soFar.mods)
        city.run(steps: 12 * CityCalendar.stepsPerMonth)
        #expect(city.budget.lastYear?.modIncome == 400 && city.budgetOutlook().soFar.mods.isEmpty)
    }

    @Test func whatACityCantPayIsCut() {
        let budget = CityBudget()
        let year = budget.estimate(
            population: 0, landValueAverage: 0, roadTiles: 0, fireStations: 0, policeStations: 0, funds: 100, dealCost: 70,
            mods: [.init(mod: "fair", id: "rides", name: "Rides", income: 0, cost: 50), .init(mod: "fair", id: "grant", name: "Grant", income: 10, cost: 0)])
        #expect(year.cut && year.dealCost == 70 && year.modCost == 40 && year.income == 10 && year.expenses == 110)
    }

    /// One running, one that lasts, and one that's over but has been paid this year.
    private static func busy() throws -> CitySimulation {
        let city = city(["fair", "feud"])
        for effect in [
            effect("rides", money: -300, changes: [.traffic: 20, .residentialDemand: -40], months: 30), effect("grant", of: "feud", money: 700), effect("brief", money: 90, months: 1),
        ] { try #require(city.perform(.setEffect(effect)) == .done) }
        city.run(steps: 2 * CityCalendar.stepsPerMonth + 5)
        return city
    }

    @Test func aSavedCityGoesOnWithThem() throws {
        let city = try Self.busy(), back = try Self.reopened(city, ["fair", "feud"])
        #expect(back.modEffects == city.modEffects && back.modEffects.count == 2 && back.budget.modFunds == city.budget.modFunds && back.budget.modFunds.count == 3)
        #expect(back.checksum() == city.checksum() && back.traffic.tripPercent == 120)
        for one in [city, back] { one.run(steps: 30 * CityCalendar.stepsPerMonth) }
        #expect(back.checksum() == city.checksum() && back.modEffects.map(\.id) == ["grant"] && back.budget.lastYear == city.budget.lastYear)
    }

    /// Everything steering a city is in its checksum, which regions go by, and one with nothing going has the checksum older versions give it.
    @Test func theChecksumCoversThem() throws {
        let city = Self.city(), before = city.checksum()
        #expect(city.perform(.setEffect(Self.effect(changes: [.crime: 1]))) == .done)
        #expect(city.checksum() != before && city.perform(.liftEffect("rides", of: "fair")) == .done && city.checksum() == before)
    }

    @Test func aMissingModsWaitForIt() throws {
        let city = try Self.reopened(Self.busy(), ["feud"])
        #expect(city.traffic.tripPercent == 100 && city.effectsAtWork.map(\.id) == ["grant"] && city.modEffects.map(\.monthsLeft) == [28, nil])
        #expect(city.missingMods.map(\.id) == ["fair"] && city.missingMods.first?.name == "Fair" && city.missingMods.first?.effects == 1)
        city.run(steps: 40 * CityCalendar.stepsPerMonth)
        let back = try Self.reopened(city, ["fair", "feud"])
        #expect(back.traffic.tripPercent == 120 && back.modEffects.first?.monthsLeft == 28 && back.missingMods.isEmpty)
        // Taking the mod out of the city takes them too.
        #expect(city.perform(.removeMod("fair")) == .done)
        #expect(city.modEffects.map(\.id) == ["grant"] && city.missingMods.isEmpty)
        #expect(try Self.reopened(city, ["fair", "feud"]).traffic.tripPercent == 100)
    }

    @Test func aModMayHaveSoMany() {
        let city = Self.city(["fair", "feud"])
        for number in 1...ModEffect.mostPerMod { #expect(city.perform(.setEffect(Self.effect("e\(number)"))) == .done) }
        let before = city.checksum()
        #expect(city.perform(.setEffect(Self.effect("more"))) == .refused(.tooManyEffects) && city.checksum() == before)
        #expect(city.perform(.setEffect(Self.effect("e1", money: 5))) == .done && city.perform(.setEffect(Self.effect("e1", of: "feud"))) == .done)
    }

    @Test(arguments: [
        effect(of: "gone"), effect("two words"), effect(money: ModEffect.mostMoney + 1), effect(money: .min), effect(changes: [.traffic: 901]), effect(changes: [.fires: 1]),
        effect(months: 0), effect(months: .max), effect(months: 1201), ModEffect(mod: "fair", id: "rides", name: " "), ModEffect(mod: "fair", id: "rides", name: "a\nb"),
        ModEffect(mod: "fair", id: "rides", name: String(repeating: "a", count: 33)),
    ])
    func oneThatCantBeIsRefused(effect: ModEffect) {
        let city = Self.city(), before = city.checksum()
        #expect(city.perform(.setEffect(effect)) == .refused(.badEffect) && city.checksum() == before)
    }

    @Test func itsALine() throws {
        for (command, line) in [
            (CityCommand.setEffect(Self.effect(money: -300, changes: [.traffic: 20, .crime: -3], months: 6)), "effect fair rides 6 -300 crime=-3,traffic=20 Big Rides"),
            (.setEffect(Self.effect()), "effect fair rides none 0 none Big Rides"), (.liftEffect("rides", of: "fair"), "lift fair rides"),
        ] {
            #expect(command.line == line && command.isScriptOnly && command.isHostOnly && !command.isCheat && !command.isRegionOnly)
            #expect(try CityCommand(line: line) == command)
        }
        for line in [
            "effect", "effect fair rides none 0 none", "effect fair rides 0 0 none A", "effect fair rides none 0 luck=5 A", "effect fair rides none 0 crime=1,crime=2 A",
            "effect fair rides none 0 crime A", "effect fair rides none 0 , A", "effect fair rides none x none A", "effect Fair rides none 0 none A", "lift fair", "lift fair rides now",
        ] { #expect(throws: FormatError.self, "\(line)") { try CityCommand(line: line) } }
    }

    @Test func aDamagedSaveIsRefused() throws {
        let parts = CitySnapshot(of: try Self.busy()).parts
        let budget = try #require(parts["budget"])
        func opens(_ change: (JSON) -> JSON) throws -> Bool {
            guard case .object(let fields) = budget else { return false }
            var changed = parts
            changed["budget"] = .object(fields.map { ($0.key, $0.key == "modEffects" ? change($0.value) : $0.value) })
            return (try? CitySimulation.open(CityBody(of: Self.busy()), changed, fileName: "", definitions: Self.definitions(["fair", "feud"]))) != nil
        }
        #expect(try opens { $0 })
        #expect(try !opens { list in if case .array(let items) = list { .array(items + items) } else { list } })
        for (from, to) in [("rides", "two words"), ("traffic", "luck"), ("Big Rides", "")] {
            #expect(try !opens { try! JSON.parse($0.line().replacing(from, with: to)) }, "\(to)")
        }
    }
}

/// The groundwork for unlocks. Nothing a player has uses it yet.
struct CityUnlockTests {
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

    @Test func whatStandsIsEarned() {
        let never = UnlockSpec(needs: [.init(.funds, .below(-1_000_000))])
        let city = Self.city(["Stadium": never, "Airport": never, CityDefinitions.solarPanel: never])
        #expect(city.perform(.build(BuildStroke(.stadium, 50, 50))).wasTaken && city.perform(.build(BuildStroke(.smallBuilding, 10, 10, type: CityDefinitions.solarPanel))).wasTaken)
        city.run(steps: CityCalendar.stepsPerMonth)
        #expect(city.unlocks.earned == ["Stadium", CityDefinitions.solarPanel] && !city.isUnlocked("Airport"))
    }
}
