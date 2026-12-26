import CityLimitsFiles
import CityLimitsText
import Foundation
import Testing

@testable import CityLimitsCore

/// Solar panels, and what mods can make of the same: buildings 2 by 2, placed by dragging, and
/// buildings that make power.
struct SmallBuildingTests {
    private static let solar = CityDefinitions.solarPanel

    private static func applying(_ xml: String) throws -> CityDefinitions {
        try CityDefinitions.base.applying([SpecFile("buildings.xml", #"<definitions version="1">\#(xml)</definitions>"#)])
    }

    private static func city(_ definitions: CityDefinitions = .base) -> CitySimulation {
        CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 100_000, definitions: definitions)
    }

    @discardableResult
    private static func place(_ x: Int, _ y: Int, to endX: Int? = nil, _ endY: Int? = nil, type id: String = solar, in city: CitySimulation) -> BuildResult {
        var stroke = BuildStroke(.smallBuilding, x, y, type: id)
        stroke.drag(to: endX ?? x, endY ?? y)
        guard case .built(let result) = city.perform(.build(stroke)) else { return BuildResult(status: .refused, reason: .none) }
        return result
    }

    private static func panels(_ city: CitySimulation) -> Int { city.countBuildings([.smallBuilding]) }

    private static func reopened(_ city: CitySimulation, _ definitions: CityDefinitions = .base) throws -> CitySimulation {
        try CitySnapshot(of: city).city(definitions: definitions).city
    }

    // MARK: Placing them

    @Test func aDragFillsItsAreaWithThem() {
        let city = Self.city()
        // Six tiles by four, from the first panel's bottom-right tile.
        let result = Self.place(10, 10, to: 14, 12, in: city)
        #expect(result == BuildResult(status: .built, reason: .none, cost: 6 * 200, tilesChanged: 6 * 4))
        #expect(Self.panels(city) == 6 && city.map[9, 9].use == .smallBuilding && city.map[14, 12].use == .smallBuilding)
        #expect(city.map[15, 12].use == .none && city.map[8, 9].use == .none && city.map[14, 13].use == .none)
        // Up and to the left fills the other way, from the same first panel.
        Self.place(30, 30, to: 26, 28, in: city)
        #expect(city.map[25, 27].use == .smallBuilding && city.map[30, 30].use == .smallBuilding && city.map[31, 30].use == .none && Self.panels(city) == 12)
    }

    @Test func aFarmGoesAroundWhatsInTheWay() {
        let city = Self.city()
        city.builder.apply(.road, 11, 10)
        #expect(Self.place(10, 10, to: 14, 10, in: city).cost == 2 * 200)
        // Dragging over them again adds only what's missing.
        #expect(Self.place(10, 10, to: 16, 10, in: city).cost == 200)
        #expect(Self.place(10, 10, in: city).reason == .alreadyDone && Self.place(0, 5, in: city).reason == .offTheMap)
        #expect(Self.place(40, 40, type: "castle", in: city).reason == .unknownBuilding)
        // Each kind of building has its own way of being placed.
        #expect(Self.place(40, 40, type: "tpaw-warehouse", in: city).reason == .unknownBuilding)
        #expect(city.builder.apply(BuildStroke(.building, 40, 40, type: Self.solar)).reason == .unknownBuilding)
    }

    @Test func aFarmTheCityCantPayForIsRefusedWhole() {
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 500)
        #expect(Self.place(10, 10, to: 14, 10, in: city).reason == .notEnoughFunds && city.treasury.funds == 500 && Self.panels(city) == 0)
    }

    // None of its tiles looks like its middle, so whichever is bulldozed takes all of it, and nothing beside it.
    @Test(arguments: [(9, 9), (10, 9), (9, 10), (10, 10)])
    func anyOfItsTilesBulldozesIt(x: Int, y: Int) {
        let city = Self.city()
        Self.place(10, 10, to: 12, 12, in: city)
        let result = city.builder.apply(BuildStroke(.bulldoze, x, y))
        #expect(result.changed && result.cost == 1 && result.tilesChanged == 4 && Self.panels(city) == 3)
        #expect(city.map[11, 9].use == .smallBuilding && city.map[9, 9].kind == .rubble)
    }

    @Test func oneInTheMapsCornerCanBeBulldozed() {
        let city = Self.city()
        #expect(Self.place(119, 99, in: city).changed && Self.place(1, 1, in: city).changed)
        #expect(city.builder.apply(BuildStroke(.bulldoze, 118, 98)).changed && city.builder.apply(BuildStroke(.bulldoze, 0, 0)).changed)
        #expect(Self.panels(city) == 0)
    }

    @Test func undoTakesAFarmBack() {
        let city = Self.city()
        Self.place(10, 10, to: 16, 16, in: city)
        #expect(Self.panels(city) == 16 && city.perform(.undo) != .refused(.nothingToUndo))
        #expect(Self.panels(city) == 0 && city.treasury.funds == 100_000 && city.map[10, 10] == .grass)
    }

    // MARK: Power

    @Test func panelsPowerWhatTouchesThem() {
        let city = Self.city()
        Self.place(10, 10, to: 16, 10, in: city)
        city.builder.apply(.fireStation, 18, 10)
        city.builder.apply(.fireStation, 40, 40)
        #expect(city.map[10, 10].powered)
        city.run(steps: CityCalendar.stepsPerCount * 3)
        // Four of them, and what the panels themselves use comes out of it.
        #expect(city.power.capacity == 200 && city.power.poweredTileCount == 4 * 4 + 9 && city.plantCapacity == 200)
        #expect(city.map[18, 10].powered && !city.map[40, 40].powered && city.map[10, 10].powered)
        #expect(city.standing(on: .powerPlants) == 4 && city.standing(on: .nuclearPlants) == 0 && city.countUnpowered() == 1)
    }

    @Test func aRoadAndALineCarryTheirPower() {
        let city = Self.city()
        Self.place(10, 10, in: city)
        var road = BuildStroke(.road, 11, 10)
        road.drag(to: 20, 10)
        city.builder.apply(road)
        city.builder.apply(.policeStation, 20, 12)
        city.tracePowerNow()
        #expect(city.map[20, 12].powered && city.power.capacity == 50)
    }

    @Test func theyRunShortAsAnyPlantDoes() {
        let city = Self.city()
        Self.place(10, 10, in: city)
        for index in 0..<8 { city.builder.apply(.fireStation, 12 + index * 3, 10) }
        city.tracePowerNow()
        // The panel and eight stations are 76 tiles.
        #expect(city.power.isBrownedOut && city.power.poweredTileCount == 50 && city.countUnpowered() > 0)
    }

    @Test func aCityOnPanelsAloneDoesntAskForAPowerPlant() {
        for isSolar in [false, true] {
            let city = Self.city()
            if isSolar { Self.place(60, 60, in: city) }
            for index in 0..<12 { city.builder.apply(.zoneResidential, 10 + index * 3, 10) }
            var asked = false
            city.onEvent = { if case .message(.needPower) = $0 { asked = true } }
            city.run(steps: CityCalendar.stepsPerYear * 2)
            #expect(asked != isSolar)
        }
    }

    // MARK: Money

    @Test func theirUpkeepIsWithThePowerPlants() {
        let city = Self.city()
        Self.place(10, 10, to: 28, 10, in: city)
        let budget = city.estimateBudget()
        #expect(budget.powerCost == 40 && budget.dealCost == 0 && budget.dealIncome == 0)
        city.builder.apply(.coalPowerPlant, 40, 40)
        #expect(city.estimateBudget().powerCost == 100)
    }

    // A coal plant's worth of power costs a little less this way, to build and to keep.
    @Test func aFarmOfACoalPlantsPowerIsCheaper() throws {
        let coal = CityDefinitions.base.plant(.coalPowerPlant), panel = try #require(CityDefinitions.base.building(Self.solar))
        let needed = coal.capacity / panel.power
        #expect(needed * panel.power == coal.capacity && needed * panel.price! < coal.price && needed * -panel.money < coal.upkeep)
    }

    @Test func queryTellsOfItsPower() throws {
        let city = Self.city()
        Self.place(10, 10, to: 12, 10, in: city)
        city.tracePowerNow()
        let query = try #require(CityQuery(city, 9, 9)), words = GameText.english.words(for: query, in: city)
        #expect(query.x == 10 && query.y == 10 && query.isPowered == nil && query.isReached == nil)
        #expect(words.name == "Solar panel" && words.isInBudget)
        #expect(words.rows.contains { $0.value == "50 tiles" } && words.rows.contains { $0.value.contains("$4") } && words.rows.contains { $0.value.contains("100") })
        #expect(GameText.english.readout(9, 9, on: city.map, definitions: city.definitions) == "Solar panel")
    }

    // MARK: Disasters

    @Test func aFireTakesItWholeFromItsCentreAndAHoleIsMended() {
        let city = Self.city()
        Self.place(10, 10, to: 12, 10, in: city)
        city.hazards.ignite(10, 10)
        #expect(Self.panels(city) == 1 && city.hazards.isBurning(9, 9) && !city.hazards.isBurning(11, 10))
        city.map.setState(11, 9, .grass)
        #expect(city.hazards.holeOwner(11, 9).map { [$0.x, $0.y] } == [12, 10])
        #expect(GameText.english.readout(11, 9, on: city.map, definitions: city.definitions, hazards: city.hazards) == "Damaged - Solar panel")
        city.hazards.repairBareHoles(centerX: 12, centerY: 10)
        #expect(city.map[11, 9] == TileState(.grass, .smallBuilding, zonePart: 0))
    }

    // MARK: Saves

    @Test func aSavedCityKeepsThemAndPlaysOnTheSame() throws {
        let city = Self.city()
        Self.place(10, 10, to: 16, 12, in: city)
        for x in [18, 21, 24] { city.builder.apply(.zoneResidential, x, 10) }
        // Power lines of the city's own, right beside them.
        var line = BuildStroke(.powerLine, 9, 13)
        line.drag(to: 16, 13)
        city.builder.apply(line)
        city.map.setState(11, 9, TileState(.rubble))
        city.run(steps: 500)
        let again = try Self.reopened(city)
        #expect(CitySnapshot(of: again) == CitySnapshot(of: city) && again.power.buildingCapacity == city.power.buildingCapacity)
        #expect((0..<12_000).allSatisfy { again.map[$0 % 120, $0 / 120] == city.map[$0 % 120, $0 / 120] })
        for each in [city, again] { each.run(steps: 2000) }
        #expect(CitySnapshot(of: again) == CitySnapshot(of: city))
    }

    // Before 1.0.506 there's nothing 2 by 2, and power lines are what's shown in their place.
    @Test func anEarlierVersionSeesPowerLinesThatMakeNoPower() throws {
        let city = Self.city()
        Self.place(10, 10, to: 12, 10, in: city)
        city.builder.apply(.fireStation, 14, 10)
        let parts = Dictionary(uniqueKeysWithValues: city.parts().filter { $0.box.type != "BLDG" }.map { ($0.box.name, $0.value) })
        let old = try CitySimulation.open(CityBody(of: city), parts, fileName: "Old", definitions: .base).city
        for (x, y) in [(9, 9), (10, 10), (11, 9), (12, 10)] { #expect(old.map[x, y] == TileState(.grass, .powerLine)) }
        old.tracePowerNow()
        #expect(old.power.capacity == 0 && old.standing(on: .powerPlants) == 0 && !old.map[14, 10].powered)
    }

    // What an earlier version, or another program, did to the map since comes first.
    @Test func onlyWhatStillStandsIsMadeOneAgain() throws {
        let city = Self.city()
        for x in [10, 20, 30, 40] { Self.place(x, 10, in: city) }
        let body = try CityBody.micropolis(city)
        let parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        // A road over one's corner, another's corner cleared, and a third's centre cleared.
        var words = body.map
        words[9 * 120 + 9] = 66
        words[9 * 120 + 19] = 0
        words[10 * 120 + 30] = 0
        let changed = try CityBody(MicropolisBody(histories: body.histories, settings: body.settings, map: words))
        let opened = try CitySimulation.open(changed, parts, fileName: "Changed", definitions: .base).city
        #expect(opened.map[9, 9].use == .road && opened.map[10, 10].use == .powerLine)
        #expect(opened.map[20, 10].type > 0 && opened.hazards.isHole(19, 9))
        #expect(opened.map[29, 9].use == .powerLine && opened.map[30, 10].use == .none)
        #expect(opened.map[40, 10].type > 0 && Self.panels(opened) == 2)
    }

    @Test(arguments: ["[10]", "[-5,900]", "[0,0]", "[9223372036854775807,1]", "[10,10,11,11]", "[]"])
    func centresThatCantBeRightDoNoHarm(centres: String) throws {
        let city = Self.city()
        Self.place(10, 10, in: city)
        var parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        let numbers = centres.dropFirst().dropLast().split(separator: ",").map { JSON.int(Int($0)!) }
        parts["buildings"] = .object([("kinds", .array([.object([("id", .string(Self.solar)), ("core", .string("smallBuilding")), ("centres", .array(numbers))])]))])
        do {
            let opened = try CitySimulation.open(CityBody(of: city), parts, fileName: "Box", definitions: .base).city
            #expect(Self.panels(opened) == (centres == "[10,10,11,11]" ? 1 : 0))
        } catch {
            #expect(centres == "[10]" && error.message.contains("needs the x and y"))
        }
    }

    // MARK: Mods

    private static let windmill = #"<building id="windmill" on="smallBuilding" name="Windmill" price="90" money="-2" power="30"/>"#
    private static let clinic = """
        <publicService id="health" name="Health"/>
        <building id="clinic" on="smallBuilding" name="Clinic" price="100" money="-10"><provides service="health"/></building>
        <building id="reactor" on="hospital" name="Reactor" price="900" money="50" power="300"/>
        """

    @Test func aModCanAddItsOwnAndChangeTheGames() throws {
        let definitions = try Self.applying(Self.windmill + #"<building id="solar-panel" on="smallBuilding" power="80"/>"#)
        #expect(definitions.building(Self.solar)?.power == 80 && definitions.building(Self.solar)?.price == 200)
        let city = Self.city(definitions)
        #expect(Self.place(10, 10, to: 14, 10, type: "windmill", in: city).cost == 270 && Self.place(12, 12, in: city).changed)
        city.tracePowerNow()
        #expect(city.power.capacity == 3 * 30 + 80)

        // Without the mod they stand idle, and it takes them away for good only when it's told to.
        let without = try Self.reopened(city)
        without.tracePowerNow()
        #expect(Self.panels(without) == 4 && without.power.capacity == 50 && without.map[14, 10].powered)
        #expect(GameText.english.readout(10, 10, on: without.map, definitions: .base) == "Building")
        #expect(CitySnapshot(of: try Self.reopened(without, definitions)).checksum == CitySnapshot(of: without).checksum)
    }

    @Test func aBigOneCanMakePowerAndASmallOneServe() throws {
        let definitions = try Self.applying(Self.clinic)
        let city = Self.city(definitions)
        #expect(city.builder.apply(BuildStroke(.building, 10, 10, type: "reactor")).changed && Self.place(13, 10, type: "clinic", in: city).changed)
        city.tracePowerNow()
        #expect(city.power.capacity == 300 && city.map[13, 10].powered)
        // It earns, so it isn't among the plants' costs.
        #expect(city.estimateBudget().dealIncome == 50 && city.estimateBudget().powerCost == 0)
        #expect(!city.map.isReached(13, 10))
        // The road is beside its last column, one tile from its centre.
        city.builder.apply(.road, 14, 9)
        #expect(city.map.isReached(13, 10))
        let service = try #require(city.definitions.buildings.first { $0.id == "clinic" })
        #expect(!service.isPowerSource && BuildAction(placing: service) == .smallBuilding)
    }

    @Test(arguments: [
        (#"<building id="castle" on="tent" name="Castle"/>"#, "'tent' is not hospital or smallBuilding"),
        (#"<building id="castle" on="airport" name="Castle"/>"#, "'airport' is not hospital or smallBuilding"),
        (#"<building id="solar-panel" on="hospital"/>"#, "'solar-panel' stands on smallBuilding, and can't change"),
        (#"<building id="castle" on="hospital" name="Castle" power="-1"/>"#, "power"),
        (#"<building id="castle" on="hospital" name="Castle" power="100001"/>"#, "power"),
    ])
    func whatAModGetsWrongIsSaid(xml: String, message: String) {
        do {
            _ = try Self.applying(xml)
            Issue.record("it was taken")
        } catch {
            #expect("\(error)".contains(message), "\(error)")
        }
    }

    @Test func aDealsSmallBuildingIsFreeOnce() throws {
        let city = Self.city(try Self.applying(#"""
            <building id="kiosk" on="smallBuilding" name="Kiosk"><deal fee="5"><petition when="funds" above="1"/></deal></building>
            """#))
        city.builder.isOffered = { $0 == "kiosk" }
        let plan = BuildPlan()
        var stroke = BuildStroke(.smallBuilding, 10, 10, type: "kiosk")
        stroke.drag(to: 30, 30)
        city.builder.plan(stroke, into: plan)
        #expect(plan.isFree && plan.tiles.count == 4 && plan.bounds == TileRect(x: 29, y: 29, width: 2, height: 2))
    }

    // A region goes on by the rules it began with, so one from before has no panels, whoever reads them.
    @Test func aRegionsRulesHaveThemOnlyIfTheySaySo() throws {
        let folder = FileManager.default.temporaryDirectory
        let rules = try Self.applying(Self.windmill).rules(art: { _ in nil })
        let read = try CityDefinitions(rules: rules, art: folder)
        #expect(read.building(Self.solar) == CityDefinitions.base.building(Self.solar) && read.building("windmill")?.power == 30)
        let lines = rules.split(separator: "\n", omittingEmptySubsequences: false)
        let first = try #require(lines.firstIndex { $0.contains(#"id="solar-panel""#) })
        let length = lines[first].hasSuffix("/>") ? 1 : try #require(lines[first...].firstIndex { $0.contains("</building>") }) - first + 1
        let older = lines.enumerated().filter { !(first..<(first + length)).contains($0.offset) }.map(\.element).joined(separator: "\n")
        let without = try CityDefinitions(rules: older, art: folder)
        #expect(without.building(Self.solar) == nil && without.building("tpaw-warehouse") != nil)
        let city = Self.city(without)
        #expect(Self.place(10, 10, in: city).reason == .unknownBuilding)
    }

    // MARK: Commands and scenarios

    @Test func aCommandAndAScenarioPlaceThem() throws {
        var stroke = BuildStroke(.smallBuilding, 10, 12, type: Self.solar)
        stroke.drag(to: 20, 12)
        let command = CityCommand.build(stroke)
        #expect(command.line == "build SmallBuilding 10 12 20 12 solar-panel")
        #expect(try CityCommand(line: command.line) == command)
        #expect(throws: FormatError.self) { try CityCommand(line: "build SmallBuilding 10 12 10 12") }
    }

    @Test func theReachOfOneIsTheLastOnes() throws {
        let city = Self.city(try Self.applying(Self.clinic))
        var stroke = BuildStroke(.smallBuilding, 10, 10, type: "clinic")
        stroke.drag(to: 40, 10)
        #expect(city.reachIfBuilt(stroke) == city.reachIfBuilt(BuildStroke(.smallBuilding, 40, 10, type: "clinic")))
        #expect(city.reachIfBuilt(BuildStroke(.smallBuilding, 10, 10, type: Self.solar)) == nil)
        for far in [Int.min, Int.max] {
            var away = BuildStroke(.smallBuilding, far, 10, type: "clinic")
            #expect(city.reachIfBuilt(away) == nil && city.perform(.build(away)) != .done)
            away.drag(to: 10, 10)
            #expect(city.reachIfBuilt(away) == nil && city.perform(.build(away)) != .done)
        }
        #expect(Self.panels(city) == 0)
    }
}
