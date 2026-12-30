import CityLimitsFiles
import CityLimitsText
import Foundation
import Testing

@testable import CityLimitsCore

/// The buildings the definitions add, which stand on a hospital's plot.
struct BuildingKindTests {
    private static let warehouse = "tpaw-warehouse"

    private static func applying(_ xml: String, to definitions: CityDefinitions = .base) throws -> CityDefinitions {
        try definitions.applying([SpecFile("buildings.xml", #"<definitions version="1">\#(xml)</definitions>"#)])
    }

    // The warehouse for sale, and one of a mod's that costs money and lifts the land.
    private static func sold() throws -> CityDefinitions {
        try applying(#"""
            <building id="tpaw-warehouse" on="hospital" price="500"/>
            <building id="seed-vault" on="hospital" name="Seed vault" price="100" money="-60">
              <influences><influence effect="landValue" strength="15" reach="2"/></influences>
              <description>One of every seed</description>
              <readings><reading label="Seeds" value="Plenty"/></readings>
            </building>
            """#)
    }

    private static func city(_ definitions: CityDefinitions) -> CitySimulation {
        CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 100_000, definitions: definitions)
    }

    private static func place(_ id: String, _ x: Int, _ y: Int, in city: CitySimulation) -> BuildResult {
        guard case .built(let result) = city.perform(.build(BuildStroke(.building, x, y, type: id))) else { return BuildResult(status: .refused, reason: .none) }
        return result
    }

    // A plant beside where a building goes, joined to it, so it has power.
    private static func plant(in city: CitySimulation, besides x: Int, _ y: Int) {
        #expect(city.builder.apply(BuildStroke(.coalPowerPlant, x + 3, y)).changed)
    }

    @Test func aBuildingIsPlacedAtItsPriceAndBulldozedWhole() throws {
        let city = Self.city(try Self.sold())
        let plan = BuildPlan()
        city.builder.plan(BuildStroke(.building, 10, 10, type: Self.warehouse), into: plan)
        #expect(plan.willChange && plan.type == Self.warehouse && plan.cost == 500 && city.map.typeIDs.isEmpty)

        #expect(Self.place(Self.warehouse, 10, 10, in: city) == BuildResult(status: .built, reason: .none, cost: 500, tilesChanged: 9))
        #expect(city.treasury.funds == 99_500)
        #expect(city.map[10, 10].use == .hospital && city.map[10, 10].type == 1 && city.map[9, 9].type == 0)
        #expect(city.definitions.building(of: city.map.centerState(9, 9), on: city.map)?.id == Self.warehouse)
        #expect(Self.place(Self.warehouse, 10, 10, in: city).reason == .alreadyDone)
        #expect(Self.place("seed-vault", 10, 10, in: city).reason == .cannotBuildHere)

        city.builder.apply(BuildStroke(.bulldoze, 10, 10))
        #expect((9...11).allSatisfy { y in (9...11).allSatisfy { city.map[$0, y] == TileState(.rubble) } })
    }

    @Test func whatCantBeBoughtIsRefused() {
        let city = Self.city(.base)
        #expect(Self.place("castle", 10, 10, in: city).reason == .unknownBuilding)
        #expect(Self.place(Self.warehouse, 10, 10, in: city).reason == .notForSale)
        #expect(city.builder.apply(BuildStroke(.building, 10, 10)).reason == .unknownBuilding)
        #expect(city.treasury.funds == 100_000 && city.map.typeIDs.isEmpty)
        // The editor builds for free, so it needs no price.
        city.builder.buildsForFree = true
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed && city.treasury.funds == 100_000)
    }

    @Test func itEarnsOnlyWithPowerAndCostsEitherWay() throws {
        let city = Self.city(try Self.sold())
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed && Self.place("seed-vault", 30, 30, in: city).changed)
        city.run(steps: CityCalendar.stepsPerCount * 2)
        #expect(city.estimateBudget().dealIncome == 0 && city.estimateBudget().dealCost == 60)

        Self.plant(in: city, besides: 10, 10)
        city.run(steps: CityCalendar.stepsPerCount * 2)
        #expect(city.map[10, 10].powered)
        #expect(city.estimateBudget().dealIncome == 250 && city.estimateBudget().dealCost == 60)
        city.run(steps: CityCalendar.stepsPerYear * 2)
        #expect(city.budget.lastYear?.dealIncome == 250 && city.budget.lastYear?.dealCost == 60)

        city.builder.apply(BuildStroke(.bulldoze, 10, 10))
        #expect(city.estimateBudget().dealIncome == 0)
    }

    @Test func itChangesTheLandAroundItWhileItHasPower() throws {
        let city = Self.city(try Self.sold())
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        city.run(steps: CityCalendar.stepsPerCount * 2)
        #expect(city.influences.at(.crime, 10, 10) == 0 && city.influences.at(.pollution, 10, 10) == 0)
        Self.plant(in: city, besides: 10, 10)
        #expect(Self.place("seed-vault", 60, 60, in: city).changed)
        #expect(city.builder.apply(BuildStroke(.coalPowerPlant, 63, 60)).changed)
        city.run(steps: CityCalendar.stepsPerCount * 3)
        #expect(city.influences.at(.crime, 10, 10) > 0 && city.influences.at(.pollution, 10, 10) > 0)
        #expect(city.influences.at(.crime, 60, 60) == 0 && city.influences.at(.landValue, 60, 60) > 0)
    }

    @Test func theCityDoesntCountItAsAHospitalNorTakeItDown() throws {
        let city = Self.city(try Self.sold())
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        // With nobody in it, a city turns a hospital of its own back into a zone.
        for part in 0..<ZoneLayout.parts {
            let offset = Footprint.offsetFromCenter(part: part, size: ZoneLayout.size)
            city.map.setState(40 + offset.dx, 40 + offset.dy, TileState(.grass, .hospital, zonePart: part))
        }
        city.run(steps: CityCalendar.stepsPerYear * 5)
        #expect(city.map[40, 40].use == .residential && city.map[10, 10].type == 1 && city.community.hospitals == 0)
    }

    @Test func theQueryWindowTellsOfIt() throws {
        let city = Self.city(try Self.sold())
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed && Self.place("seed-vault", 30, 30, in: city).changed)
        func words(_ x: Int, _ y: Int) throws -> GameText.QueryWords { GameText.english.words(for: try #require(CityQuery(city, x, y)), in: city) }
        func row(_ label: String, _ words: GameText.QueryWords) -> String? { words.rows.first { $0.label == label }?.value }
        #expect(try words(9, 9).name == "TPaw warehouse" && row("Earns", words(9, 9)) == "$0 a year")
        #expect(try words(30, 30).name == "Seed vault" && row("Upkeep", words(30, 30)) == "$60 a year" && row("Seeds", words(30, 30)) == "Plenty")
        #expect(try words(30, 30).description == "One of every seed" && words(30, 30).isInBudget)
        Self.plant(in: city, besides: 10, 10)
        city.run(steps: CityCalendar.stepsPerCount * 2)
        #expect(try row("Earns", words(10, 10)) == "$250 a year")
        city.map.setState(11, 11, TileState(.rubble))
        #expect(GameText.english.readout(11, 11, on: city.map, definitions: city.definitions, hazards: city.hazards) == "Damaged - TPaw warehouse")
    }

    // MARK: Deals

    private static let deal = "deal-tpaw-warehouse"

    // A city of 4,000 that lost money last year.
    private static func short(_ definitions: CityDefinitions = .base) -> CitySimulation {
        let city = Self.city(definitions)
        city.census.cityPopulation = 4000
        city.budget.lastYear = BudgetYear(
            taxRate: 7, taxIncome: 0, roadRequest: 10, roadFunded: 10, fireRequest: 0, fireFunded: 0, policeRequest: 0, policeFunded: 0,
            cut: false, ordinanceIncome: 0, ordinanceCost: 0, dealIncome: 0, dealCost: 0)
        return city
    }

    @Test func aDealIsTakenByPlacingItsBuildingForFree() {
        let city = Self.short()
        var news: [DealNews.Kind] = []
        city.onEvent = { if case .deal(let item) = $0 { news.append(item.kind) } }
        // It comes beside what residents ask for, and keeps none of it waiting.
        #expect(city.mostWantedDeal?.id == Self.deal && city.mostWanted?.id == "salesTax")
        // On trees, by a city in debt: TPaw clears the ground.
        city.map.setState(10, 10, TileState(.trees))
        city.treasury.restore(-300)
        #expect(Self.place(Self.warehouse, 10, 10, in: city) == BuildResult(status: .built, reason: .none, cost: 0, tilesChanged: 9))
        #expect(city.treasury.funds == -300 && news == [.agreed])
        // One at a time.
        #expect(city.mostWantedDeal == nil && Self.place(Self.warehouse, 20, 20, in: city).reason == .notForSale)
        #expect(city.perform(.declinePetition(Self.deal)) == .refused(.noPetition))
    }

    /// Residents have had their say about it, so neither taking a deal nor ending one is undone, nor
    /// what came before.
    @Test func aDealEndsWhatCanBeUndone() {
        let city = Self.short()
        #expect(city.perform(.build(BuildStroke(.park, 20, 20))).wasTaken)
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        #expect(city.perform(.undo) == .refused(.nothingToUndo))
        #expect(city.perform(.build(BuildStroke(.park, 22, 20))).wasTaken)
        #expect(city.perform(.build(BuildStroke(.bulldoze, 10, 10))).wasTaken)
        #expect(city.perform(.undo) == .refused(.nothingToUndo))
        #expect(city.perform(.build(BuildStroke(.park, 24, 20))).wasTaken && city.perform(.undo).wasTaken)
    }

    @Test func aDealWaitsForAPlaceButNotForAVillageOrARefusal() {
        let city = Self.short()
        // The trouble is over, and the mayor is still looking for a place.
        city.budget.lastYear = nil
        #expect(city.mostWanted == nil && city.mostWantedDeal == nil && !city.openDeals.isEmpty)
        #expect(city.perform(.declinePetition(Self.deal)) == .done && city.perform(.declinePetition(Self.deal)) == .refused(.noPetition))
        #expect(Self.place(Self.warehouse, 10, 10, in: city).reason == .notForSale)
        #expect(city.perform(.allowPetition(Self.deal)) == .done)
        city.census.cityPopulation = 1999
        #expect(Self.place(Self.warehouse, 10, 10, in: city).reason == .notForSale)
        city.census.cityPopulation = 2000
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
    }

    @Test func backingOutCostsTheFeeAndRestsAsARefusalDoes() {
        let city = Self.short()
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        var news: [DealNews.Kind] = []
        city.onEvent = { if case .deal(let item) = $0 { news.append(item.kind) } }
        let bulldoze = BuildStroke(.bulldoze, 10, 10)
        let plan = BuildPlan()
        city.builder.plan(bulldoze, into: plan)
        #expect(plan.cost == 501 && plan.fees == 500)
        city.treasury.restore(500)
        #expect(city.perform(.build(bulldoze)) == .built(BuildResult(status: .refused, reason: .notEnoughFunds, cost: 501)) && news.isEmpty)
        city.treasury.restore(501)
        #expect(city.perform(.build(bulldoze)).wasTaken && city.treasury.funds == 0 && news == [.backedOut])
        #expect(city.ordinances.turnedDown == [Self.deal] && city.mostWantedDeal == nil)
        #expect(city.perform(.allowPetition(Self.deal)) == .done && city.mostWantedDeal?.id == Self.deal)
    }

    @Test func residentsMindTheDealBeingTakenAndNothingElse() throws {
        let city = Self.short()
        let deal = try #require(city.mostWantedDeal)
        #expect(city.ratingCost(of: deal) == RatingCost(points: 10, isForAccepting: true))
        #expect(city.perform(.declinePetition(Self.deal)) == .done && city.rating == MayorRating())
        #expect(city.perform(.allowPetition(Self.deal)) == .done && Self.place(Self.warehouse, 10, 10, in: city).changed)
        #expect(city.rating.points(on: .deals) == -10 && city.rating.points(on: .petitions) == 0)
        #expect(city.perform(.build(BuildStroke(.bulldoze, 10, 10))).wasTaken && city.rating.points(on: .deals) == -10)

        // One a mod says nothing of, nobody minds.
        let vault = DealSpec(petitioner: nil, fee: 300, petition: PetitionSpec(condition: .population, priority: 60))
        #expect(city.ratingCost(of: .deal(try #require(city.definitions.building(Self.warehouse)), vault)) == nil)
    }

    @Test func residentsMindForAsLongAsTheBuildingStands() {
        let city = Self.short()
        func pass(months: Int) { for _ in 0..<months { city.rateMayor() } }
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        pass(months: 120)
        #expect(city.rating.points(on: .deals) == -10)
        // Something else held against the mayor fades down to it.
        city.rating.hold(MayorRating.dealPoints, on: .deals)
        #expect(city.rating.points(on: .deals) == -20)
        pass(months: 120)
        #expect(city.rating.points(on: .deals) == -10)
        // Once it's gone they forgive it, in time.
        #expect(city.perform(.build(BuildStroke(.bulldoze, 10, 10))).wasTaken)
        pass(months: 1)
        #expect(city.rating.points(on: .deals) < 0)
        pass(months: 60)
        #expect(city.rating.points(on: .deals) == 0)
    }

    @Test func anOfferNobodyAnswersKeepsNoPetitionWaiting() {
        let city = Self.short()
        var asked: [String] = []
        city.onEvent = { if case .petition(let petition) = $0 { asked.append(petition.id) } }
        // As each quarter begins, with neither answered.
        for _ in 0..<2 { city.petitionMayor() }
        #expect(asked == ["salesTax", Self.deal, "salesTax", Self.deal])
    }

    @Test(arguments: [true, false])
    func aDisasterEndsADealAtNoCost(isFire: Bool) {
        let city = Self.short()
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        var news: [DealNews.Kind] = []
        city.onEvent = { if case .deal(let item) = $0 { news.append(item.kind) } }
        let funds = city.treasury.funds
        if isFire { city.ignite(10, 10) } else { city.flood(10, 10) }
        #expect(news == [.lost] && city.treasury.funds == funds && city.ordinances.turnedDown.isEmpty && !city.openDeals.isEmpty)
    }

    @Test func theEditorMakesNoDeals() {
        let city = Self.short()
        city.builder.buildsForFree = true
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed && Self.place(Self.warehouse, 20, 20, in: city).changed)
        #expect(city.perform(.build(BuildStroke(.bulldoze, 10, 10))).wasTaken && city.perform(.build(BuildStroke(.bulldoze, 20, 20))).wasTaken)
        #expect(city.treasury.funds == 100_000 && city.ordinances.turnedDown.isEmpty)
    }

    @Test func aRefusedDealIsSavedApartFromTheOrdinances() throws {
        let city = Self.short()
        city.budget.lastYear = nil
        #expect(city.perform(.declinePetition("salesTax")) == .done && city.perform(.declinePetition(Self.deal)) == .done)
        let parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        // A version that only takes ordinances' ids there still opens it.
        #expect(parts["budget"]?.field("turnedDown") == .array([.string("salesTax")]))
        #expect(parts["buildings"]?.field("turnedDown") == .array([.string(Self.warehouse)]))
        let again = try Self.reopened(city, .base)
        #expect(again.city.ordinances.turnedDown == ["salesTax", Self.deal] && CitySnapshot(of: again.city) == CitySnapshot(of: city))
        var broken = parts
        broken["buildings"] = .object([("kinds", .array([])), ("turnedDown", .array([.string("No Such")]))])
        #expect(throws: FormatError("buildings.turnedDown: 'No Such' can't name a building.")) {
            try CitySimulation.open(CityBody(of: city), broken, fileName: "Box", definitions: .base)
        }
    }

    @Test func aModAddsADealAndTakesOneAway() throws {
        let definitions = try Self.applying(#"""
            <building id="tpaw-warehouse" on="hospital"><deal fee="0"><petition when="never"/></deal></building>
            <building id="seed-vault" on="hospital" name="Seed vault" money="120">
              <deal petitioner="moss" fee="300" rating="-3"><petition when="population" above="1" priority="60">Vault For {city}</petition></deal>
            </building>
            <petitioner id="moss" name="Moss"/>
            <advisor id="finance"><opinions><opinion on="deal-seed-vault">Seeds.</opinion></opinions></advisor>
            """#)
        #expect(definitions.building(Self.warehouse)?.deal == nil)
        let vault = try #require(definitions.building("seed-vault"))
        let deal = DealSpec(petitioner: "moss", fee: 300, rating: -3, petition: PetitionSpec(condition: .population, limit: .above(1), priority: 60, headline: "Vault For {city}"))
        #expect(vault.deal == deal && definitions.petitioner(for: .deal(vault, deal))?.name == "Moss")
        #expect(try CityDefinitions.base.applying(definitions.specFiles()) == definitions)
        #expect(Self.short(definitions).mostWantedDeal?.id == "deal-seed-vault")
        // Named after someone who isn't there, it's brought by whoever has the issue.
        var orphan = deal
        (orphan.petitioner, orphan.petition.condition) = ("nobody", .crime)
        #expect(definitions.petitioner(for: .deal(vault, orphan))?.id == "margo")
    }

    // MARK: Saving

    private static func reopened(_ city: CitySimulation, _ definitions: CityDefinitions) throws -> LoadedCity {
        try CitySnapshot(of: city).city(definitions: definitions)
    }

    @Test func aSavedCityKeepsItWithAndWithoutItsMod() throws {
        let definitions = try Self.sold()
        let city = Self.city(definitions)
        #expect(Self.place("seed-vault", 30, 30, in: city).changed && Self.place(Self.warehouse, 10, 10, in: city).changed)
        Self.plant(in: city, besides: 10, 10)
        city.run(steps: 500)
        let again = try Self.reopened(city, definitions)
        #expect(again.notes.isEmpty && CitySnapshot(of: again.city) == CitySnapshot(of: city))
        for each in [city, again.city] { each.run(steps: 2000) }
        #expect(CitySnapshot(of: again.city) == CitySnapshot(of: city))

        let without = try Self.reopened(city, .base)
        #expect(without.notes == ["A mod isn't installed"])
        #expect(without.city.definitions.building(of: without.city.map[30, 30], on: without.city.map) == nil)
        #expect(without.city.estimateBudget().dealCost == 0)
        #expect(GameText.english.readout(30, 30, on: without.city.map, definitions: .base) == "Hospital")
        #expect(CitySnapshot(of: try Self.reopened(without.city, definitions).city) == CitySnapshot(of: city))
    }

    @Test func aVersionWithoutTheBoxSeesAHospital() throws {
        let city = Self.city(try Self.sold())
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        #expect(city.parts().contains { $0.box.type == "BLDG" } && !city.parts().contains { $0.box.type == "ZTYP" })
        #expect(!CityBoxes.buildings.isCritical)
        let parts = Dictionary(uniqueKeysWithValues: city.parts().filter { $0.box.type != "BLDG" }.map { ($0.box.name, $0.value) })
        let old = try CitySimulation.open(CityBody(of: city), parts, fileName: "Old", definitions: .base).city
        #expect(old.map[10, 10].use == .hospital && old.map[10, 10].type == 0)
    }

    @Test(arguments: [
        ("[10]", "buildings.kinds[0].centres: needs the x and y of each centre in turn."),
        ("[10,10,10,10]", "buildings.kinds[0].centres: the one at 10, 10 is listed twice."),
        // Gone since, off the map, or not a centre.
        ("[50,50,-1,900,9,9]", nil),
    ])
    func aBoxIsCheckedAgainstTheMap(centres: String, message: String?) throws {
        let city = Self.city(try Self.sold())
        #expect(Self.place(Self.warehouse, 10, 10, in: city).changed)
        var parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        let numbers = centres.dropFirst().dropLast().split(separator: ",").map { JSON.int(Int($0)!) }
        parts["buildings"] = .object([("kinds", .array([.object([("id", .string(Self.warehouse)), ("core", .string("hospital")), ("centres", .array(numbers))])]))])
        do {
            let loaded = try CitySimulation.open(CityBody(of: city), parts, fileName: "Box", definitions: .base)
            #expect(message == nil && loaded.city.map[10, 10].type == 0)
        } catch {
            #expect(error.message == message)
        }
    }

    // MARK: Definitions

    @Test func aModChangesOneAndAddsAnotherAndARegionKeepsBoth() throws {
        let definitions = try Self.sold()
        #expect(CityDefinitions.base.building(Self.warehouse)?.price == nil)
        let changed = try #require(definitions.building(Self.warehouse))
        #expect(changed.price == 500 && changed.money == 250 && changed.influences.count == 2)
        #expect(definitions.buildings.map(\.id) == [Self.warehouse, CityDefinitions.solarPanel, "seed-vault"])
        let kept = try CityDefinitions(rules: definitions.rules { _ in nil }, art: FileManager.default.temporaryDirectory)
        #expect(kept.buildings == definitions.buildings && kept.checksum() == definitions.checksum())
        #expect(definitions.checksum() != CityDefinitions.base.checksum())
    }

    @Test(arguments: [
        (#"<building id="castle" on="hospital"/>"#, "a new one needs a name"),
        (#"<building id="castle" name="Castle"/>"#, "on: is required"),
        (#"<building id="castle" on="seaport" name="Castle"/>"#, "'seaport' is not hospital"),
        (#"<building id="Castle" on="hospital" name="Castle"/>"#, "lowercase letters"),
        (#"<building id="castle" on="hospital" name="Castle" price="-1"/>"#, "price"),
        (#"<building id="castle" on="hospital" name="Castle" money="100001"/>"#, "money"),
        (#"<building id="castle" on="hospital" name="Castle"><deal fee="1"/></building>"#, "needs a petition"),
        (#"<building id="castle" on="hospital" name="Castle"><deal fee="1" rating="6"><petition when="crime"/></deal></building>"#, "rating"),
        (#"<building id="castle" on="hospital" name="Castle"><deal><petition when="crime" above="1"/></deal></building>"#, "fee: is required"),
        (#"<building id="castle" on="hospital" name="Castle"/><building id="castle" on="hospital"/>"#, "defined twice"),
        (#"<building id="castle" on="hospital" name="Castle"><influences><influence effect="joy" strength="1" reach="1"/></influences></building>"#, "'joy' is not one of"),
        (#"<building id="castle" on="hospital" name="Castle"><readings><reading label="A" levels="1 2 3 4"/></readings></building>"#, "only a zone has levels"),
    ])
    func aMistakeIsRefusedWithWhereItIs(xml: String, message: String) {
        do {
            _ = try Self.applying(xml)
            Issue.record("\(xml) was taken")
        } catch {
            #expect("\(error)".localizedCaseInsensitiveContains(message), "\(error)")
        }
    }

    @Test func definitionsHoldOnlySoMany() throws {
        let many = (1...SpecFormat.maxBuildings).map { #"<building id="b\#($0)" on="hospital" name="B"/>"# }
        #expect(try Self.applying(many.dropLast(CityDefinitions.base.buildings.count).joined()).buildings.count == SpecFormat.maxBuildings)
        #expect(throws: FormatError.self) { try Self.applying(many.joined()) }
    }

    // MARK: Commands and scenarios

    @Test func aCommandNamesTheBuilding() throws {
        let command = CityCommand.build(BuildStroke(.building, 10, 12, type: Self.warehouse))
        #expect(command.line == "build Building 10 12 10 12 tpaw-warehouse")
        #expect(try CityCommand(line: command.line) == command)
        #expect(throws: FormatError.self) { try CityCommand(line: "build Building 10 12 10 12") }
        #expect(throws: FormatError.self) { try CityCommand(line: "build Road 10 12 10 12 tpaw-warehouse") }
    }

    private static func scenario(_ stroke: String) -> String {
        #"""
        <scenario version="1" name="Warehouse" seed="2000" ends="1900-02">
          <definitions><building id="tpaw-warehouse" on="hospital" price="0"/></definitions>
          <actions>\#(stroke)</actions>
          <checks>
            <tile at="1900-01" building="tpaw-warehouse"><where x="43" y="47"/></tile>
            <tile at="1900-01" building="tpaw-warehouse"><where x="60" y="48"/></tile>
          </checks>
        </scenario>
        """#
    }

    @Test func aScenarioPlacesOneAndChecksForIt() throws {
        let scenario = try ScenarioLoader.parse(Self.scenario(#"<stroke at="1900-01" tool="Building" building="tpaw-warehouse" expect="Built"><from x="44" y="48"/></stroke>"#))
        let report = try ScenarioRunner().run(scenario, source: "warehouse")
        #expect(report.actions.allSatisfy { $0.met == true })
        #expect(report.checks[0].passed && !report.checks[1].passed && report.checks[1].actual == "none")
        #expect(try ScenarioLoader.parse(ScenarioWriter.text(scenario)) == scenario)
    }

    @Test(arguments: [
        #"<stroke at="1900-01" tool="Building"><from x="44" y="48"/></stroke>"#,
        #"<stroke at="1900-01" tool="Road" building="tpaw-warehouse"><from x="44" y="48"/></stroke>"#,
    ])
    func aStrokeNamesOneOnlyForItsTool(stroke: String) {
        #expect(throws: FormatError.self) { try ScenarioLoader.parse(Self.scenario(stroke)) }
    }
}
