import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

/// Cities in their own file, `.ctyx` version 1: what a save keeps, what one without a part opens
/// as, and what is done with the parts of a newer version and with a save too old to open.
struct CityFileTests {
    private static func reopened(_ city: CitySimulation, definitions: CityDefinitions = .base) throws -> LoadedCity {
        try CityFiles.read(bytes: CityFiles.bytes(city), definitions: definitions)
    }

    // The same city with some of its file's boxes left out, changed, or added.
    private static func file(_ city: CitySimulation, without types: Set<String> = [], adding boxes: [CityContainer.Box] = []) throws -> CityContainer {
        let file = try city.file()
        return try CityContainer(.city, body: file.body, boxes: file.boxes.filter { !types.contains($0.type) } + boxes)
    }

    private static func open(_ file: CityContainer, fileName: String = "Nowhere", definitions: CityDefinitions = .base) throws -> LoadedCity {
        try CityFiles.read(bytes: file.encoded(), fileName: fileName, definitions: definitions)
    }

    // MARK: Saving and opening

    // Saved at any step, it opens and runs on step for step as if it had never stopped.
    @Test(arguments: [0, 7, CityCalendar.stepsPerYear + 3, 3 * CityCalendar.stepsPerYear + 5])
    func aSavedCityRunsOnInStepWithTheOriginal(steps: Int) throws {
        let original = SimulationParityTests.scriptedPort(fullSize: true)
        original.run(steps: steps)
        let loaded = try Self.reopened(original)
        #expect(loaded.notes.isEmpty)
        for _ in 0..<8 {
            #expect(CityFiles.snapshot(loaded.city) == CityFiles.snapshot(original))
            #expect(try CityFiles.bytes(loaded.city) == CityFiles.bytes(original))
            for city in [original, loaded.city] { city.run(steps: CityCalendar.stepsPerYear / 8) }
        }
        #expect(SimulationParityTests.hash(loaded.city.map) == SimulationParityTests.hash(original.map))
    }

    // Every disaster strikes, and the city is refused until they're over. What they leave, rubble,
    // holes in buildings, and radiation, then comes back tile for tile.
    @Test func aCityInRuinsComesBackTileForTile() throws {
        let city = SimulationParityTests.scriptedTown(nuclear: true, fullSize: true)
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        // A hole that has gone back to bare ground, which a snapshot turns to rubble.
        city.hazards.contaminate(7, 7)
        city.hazards.decay(7, 7)
        #expect(city.hazards.isHole(7, 7) && city.map[7, 7] == .grass)
        func expectItComesBack() throws {
            let loaded = try Self.reopened(city).city
            #expect(SimulationParityTests.hash(loaded.map) == SimulationParityTests.hash(city.map), "step \(city.tickCount)")
            #expect(try CityFiles.bytes(loaded) == CityFiles.bytes(city))
        }
        try expectItComesBack()

        for disaster in Disaster.allCases { city.strike(disaster) }
        var refused = 0
        while city.holdsSaving, refused < 500 {
            #expect(throws: Self.midDisaster) { try CityFiles.bytes(city) }
            refused += 1
            city.run(steps: 97)
        }
        #expect(refused > 0 && !city.holdsSaving && city.hazards.radiation.count > 0)
        try expectItComesBack()
    }

    private static let midDisaster = FormatError("The city can't be saved during a disaster.")

    // A refused save leaves the file there as it was, makes no copy of it, and exports nothing.
    @Test(arguments: [Disaster.fire, .flood, .tornado, .monster])
    func nothingIsWrittenDuringADisaster(disaster: Disaster) throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("Port.ctyx"), export = folder.appendingPathComponent("Port.cty")
            let old = try Data(contentsOf: Fixtures.url("port-town-0.5.cl"))
            try old.write(to: file)
            let city = SimulationParityTests.scriptedPort(fullSize: true)
            city.run(steps: CityCalendar.stepsPerYear)
            #expect(city.strike(disaster))
            for each in [file, export] { #expect(throws: Self.midDisaster) { try CityFiles.write(city, to: each) } }
            #expect(try Data(contentsOf: file) == old)
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["Port.ctyx"])
        }
    }

    @Test func aChallengeAndItsStrokesSurviveASave() throws {
        let scenario = try ScenarioLoader.parse(ScenarioTests.hotels)
        let city = try CitySimulation.begin(scenario)
        city.run(steps: 1)
        let saved = try Self.reopened(city, definitions: scenario.definitions).city
        #expect(saved.challenge?.actions.map(\.action.zoneType) == ["hotel", nil])
        #expect(CityFiles.snapshot(saved) == CityFiles.snapshot(city))
        for each in [city, saved] { each.run(steps: 2 * CityCalendar.stepsPerYear) }
        #expect(CityFiles.snapshot(saved) == CityFiles.snapshot(city))
    }

    @Test func aCityOfAnotherSizeIsntSaved() {
        #expect(throws: FormatError("A saved city is 120 by 100 tiles, and this one is 64 by 64.")) {
            try CityFiles.bytes(SimulationParityTests.scriptedTown())
        }
    }

    @Test func fundingOfEveryLevelAndAnyMoneyComeBack() throws {
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 3), seed: 3)
        for percent in 0...CityBudget.fullFunding {
            city.budget.roadFunding = percent
            city.treasury.restore((percent - 50) * 1_400_000)
            let laid = CityBody.lay(try CityBody.body(of: city), over: .object([]))
            #expect(laid.field("budget").field("roadFunding") == .int(percent))
            #expect(laid.field("funds") == .int((percent - 50) * 1_400_000))
        }
    }

    // MARK: Parts that aren't there

    @Test func aCityWithOnlyItsMicropolisPartStillOpensAndRuns() throws {
        let city = SimulationParityTests.scriptedTown(fullSize: true)
        city.run(steps: 3 * CityCalendar.stepsPerYear + 5)
        let loaded = try Self.open(CityContainer(.city, body: city.file().body, boxes: []), fileName: "Plain")
        #expect(loaded.notes.isEmpty)
        #expect(loaded.city.name == "Plain")
        #expect(loaded.city.date == city.date)
        #expect(loaded.city.treasury.funds == city.treasury.funds)
        #expect(loaded.city.budget.taxRate == city.budget.taxRate)
        #expect(loaded.city.census.cityPopulation == city.census.cityPopulation)
        #expect(loaded.city.census.residentialHistory == city.census.residentialHistory)
        #expect(loaded.city.demand.residential == city.demand.residential)
        #expect(loaded.city.power.poweredTileCount > 0)
        loaded.city.run(steps: CityCalendar.stepsPerYear)
        #expect(loaded.city.census.cityPopulation > 0)
    }

    @Test(arguments: CityBoxes.all.map(\.type))
    func aCityOpensWithoutAnyOneOfItsParts(type: String) throws {
        let city = SimulationParityTests.scriptedPort(fullSize: true)
        city.run(steps: CityCalendar.stepsPerYear + 5)
        let loaded = try Self.open(Self.file(city, without: [type])).city
        #expect(loaded.treasury.funds == city.treasury.funds)
        #expect(SimulationParityTests.hash(loaded.map) == SimulationParityTests.hash(city.map) || type == "RSME")
        loaded.run(steps: CityCalendar.stepsPerYear)
    }

    // MARK: A newer version's parts

    @Test func aPartThisVersionDoesntKnowIsKeptThroughPlay() throws {
        let city = SimulationParityTests.scriptedTown(fullSize: true)
        let newer = try CityContainer.Box(type: "WTHR", flags: 0, contents: [1, 2, 3])
        let loaded = try Self.open(Self.file(city, adding: [newer]))
        #expect(loaded.notes == ["A newer CityLimits saved this city with parts this version doesn't use (WTHR). They're kept when you save it."])
        loaded.city.run(steps: 100)
        #expect(try CityContainer.read(CityFiles.bytes(loaded.city), as: .city)["WTHR"] == newer)
    }

    @Test func aPartItCantDoWithoutIsRefused() throws {
        let needed = try CityContainer.Box(type: "WTHR", flags: CityContainer.Box.criticalFlag, contents: [])
        #expect(throws: FormatError("WTHR: a newer CityLimits saved this city with a part it can't be opened without. Open it in that version.")) {
            try Self.open(Self.file(SimulationParityTests.scriptedTown(fullSize: true), adding: [needed]))
        }
    }

    @Test func whatANewerVersionAddedToAPartIsSaidToBeLost() throws {
        let city = SimulationParityTests.scriptedTown(fullSize: true)
        let box = try #require(try city.file()["CITY"])
        let longer = try CityContainer.Box(type: "CITY", flags: 0, contents: box.contents + [9])
        let loaded = try Self.open(Self.file(city, without: ["CITY"], adding: [longer]))
        #expect(loaded.city.name == city.name)
        #expect(loaded.notes == ["A newer CityLimits added to its city part, and what it added is lost when you save it here."])
    }

    // MARK: Zone types

    private static func hotels() -> CitySimulation {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, definitions: ZoneTypeTests.withHotels)
        for x in [10, 14] {
            city.builder.apply(BuildStroke(.zoneCommercial, x, 10, zoneType: "hotel"))
        }
        return city
    }

    @Test func zoneTypesAreKeptWithAndWithoutTheirMod() throws {
        let city = Self.hotels()
        #expect(city.map[10, 10].zoneType == 1)
        let with = try Self.reopened(city, definitions: ZoneTypeTests.withHotels)
        #expect(with.notes.isEmpty)
        #expect(CityFiles.snapshot(with.city) == CityFiles.snapshot(city))
        let without = try Self.reopened(city)
        #expect(without.notes.count == 1 && without.notes[0].hasPrefix("Its 'hotel' zones play as commercial zones"))
        #expect(CityFiles.snapshot(try Self.reopened(without.city, definitions: ZoneTypeTests.withHotels).city) == CityFiles.snapshot(city))
    }

    // As when a version that doesn't know zone types bulldozes one hotel and builds an industrial
    // zone where the other was, keeping the box.
    @Test func aZoneTypeWhoseZoneHasGoneIsLeftOut() throws {
        let city = Self.hotels()
        let box = try #require(try city.file()["ZTYP"])
        let changed = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5)
        changed.builder.apply(.zoneIndustrial, 14, 10)
        let loaded = try Self.open(Self.file(changed, adding: [box]), definitions: ZoneTypeTests.withHotels)
        #expect(loaded.notes.isEmpty)
        #expect(loaded.city.map[10, 10].zoneType == 0 && loaded.city.map[14, 10].zoneType == 0)
        changed.builder.apply(.zoneCommercial, 10, 10)
        #expect(try Self.open(Self.file(changed, adding: [box]), definitions: ZoneTypeTests.withHotels).city.map[10, 10].zoneType == 1)
    }

    // MARK: Damage

    @Test func everyDamagedByteIsFound() throws {
        let bytes = try CityFiles.bytes(SimulationParityTests.scriptedTown(fullSize: true))
        for at in stride(from: 0, to: bytes.count, by: 997) {
            var damaged = bytes
            damaged[at] ^= 0x55
            #expect(throws: FormatError.self) { try CityFiles.read(bytes: damaged) }
        }
        for count in [0, 5, 6, 7, MicropolisBody.bytes, MicropolisBody.bytes + 9, bytes.count - 1] {
            #expect(throws: FormatError.self) { try CityFiles.read(bytes: Array(bytes.prefix(count))) }
        }
    }

    // A file whose checksum is right but whose numbers aren't, as one changed by hand may be.
    @Test func aPartWithAWrongNumberIsRefused() throws {
        let city = SimulationParityTests.scriptedTown(fullSize: true)
        let resume = try CityBoxes.resume.read(#require(try city.file()["RSME"])).value
        for (path, value) in [("phase", JSON.int(16)), ("census.residential", .int(-1)), ("cityMaps.landValue", .array([])), ("random", .string("zz"))] {
            let box = try CityBoxes.resume.box(resume.setting(path, to: value))
            #expect(throws: FormatError.self, "\(path)") { try Self.open(Self.file(city, without: ["RSME"], adding: [box])) }
        }
        let box = try CityBoxes.city.box(.object([("name", .string("")), ("seed", .int(1)), ("founded", .int(1900))]))
        #expect(throws: FormatError.self) { try Self.open(Self.file(city, without: ["CITY"], adding: [box])) }
    }

    // MARK: Which city it is

    @Test func aCityKeepsItsIDAndACopyGetsItsOwn() throws {
        let city = SimulationParityTests.scriptedPort(fullSize: true)
        let (id, checksum, snapshot) = (city.id, city.checksum(), CityFiles.snapshot(city))
        city.perform(.rename("Porto"))
        #expect(try Self.reopened(city).city.id == id)
        city.perform(.rename(CitySimulation.defaultName))

        // An id is no part of the city itself.
        city.renewID()
        #expect(city.id != id && city.checksum() == checksum && CityFiles.snapshot(city) == snapshot)

        // One from before ids gets one, and keeps it from then on.
        let older = try Self.open(Self.file(city, without: ["IDNT"])).city
        #expect(older.id != city.id)
        #expect(try Self.reopened(older).city.id == older.id)
        let box = try CityBoxes.identity.box(.object([("id", .string("mine"))]))
        #expect(throws: FormatError.self) { try Self.open(Self.file(city, without: ["IDNT"], adding: [box])) }
    }

    // MARK: Old saves

    @Test func savingOverAnOldSaveKeepsACopyOfIt() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("Port.ctyx"), autosave = folder.appendingPathComponent("Port (autosave).ctyx")
            let old = try Data(contentsOf: Fixtures.url("port-town-0.5.cl"))
            for each in [file, autosave] { try old.write(to: each) }
            let city = SimulationParityTests.scriptedPort(fullSize: true)

            let copy = try #require(try CityFiles.write(city, to: file))
            #expect(copy.path.hasSuffix("/Old saves/Port.ctyx"))
            #expect(try Data(contentsOf: copy) == old)
            #expect(try Data(contentsOf: file).prefix(6) != old.prefix(6))
            // Only the first save over it, and not for an autosave.
            #expect(try CityFiles.write(city, to: file) == nil)
            #expect(try CityFiles.write(city, to: autosave) == nil)
            // Another old save of the name doesn't take the first one's place.
            try old.write(to: file)
            #expect(try CityFiles.write(city, to: file)?.lastPathComponent == "Port 2.ctyx")
            #expect(try Data(contentsOf: copy) == old)
            #expect(Set(CityFiles.list(folder).map(\.file.lastPathComponent)) == ["Port.ctyx", "Port (autosave).ctyx"])
        }
    }

    @Test func anOldSaveThatCantBeCopiedIsLeftAlone() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("Port.ctyx")
            let old = try Data(contentsOf: Fixtures.url("port-town-0.5.cl"))
            try old.write(to: file)
            // A file where the folder should be.
            try Data().write(to: folder.appendingPathComponent(CityFiles.oldSavesFolder))
            #expect(throws: FormatError.self) { try CityFiles.write(SimulationParityTests.scriptedPort(fullSize: true), to: file) }
            #expect(try Data(contentsOf: file) == old)
        }
    }

    // MARK: Converting

    // To JSON and back, byte for byte, with a part this version doesn't know; and out as a
    // Micropolis city.
    @Test func aCityConvertsToJSONAndBackWithNothingLost() throws {
        try Fixtures.withTemporaryFolder { folder in
            func at(_ name: String) -> URL { folder.appendingPathComponent(name) }
            let city = SimulationParityTests.scriptedPort(fullSize: true)
            city.run(steps: 777)
            let bytes = try Self.file(city, adding: [CityContainer.Box(type: "WTHR", flags: 0, contents: [1, 2, 3])]).encoded()
            try Data(bytes).write(to: at("a.ctyx"))
            #expect(try CityFiles.convert(at("a.ctyx"), to: at("a.ctyf")).isEmpty)
            let notes = try CityFiles.convert(at("a.ctyf"), to: at("b.ctyx"))
            #expect(notes.count == 1 && notes[0].contains("WTHR"))
            #expect(try Data(contentsOf: at("b.ctyx")) == Data(bytes))
            _ = try CityFiles.convert(at("a.ctyf"), to: at("a.cty"))
            #expect(try Data(contentsOf: at("a.cty")) == Data(bytes.prefix(MicropolisBody.bytes)))

            // The game doesn't open the JSON, and says what it is.
            #expect(throws: FormatError("The file is a city file as JSON, for looking into. 'citylimits convert' makes it a city again.")) {
                try CityFiles.read(at("a.ctyf"))
            }
            #expect(Set(CityFiles.list(folder).map(\.file.lastPathComponent)) == ["a.ctyx", "b.ctyx", "a.cty"])
            // One changed so it couldn't open isn't made a city.
            let text = try String(contentsOf: at("a.ctyf"), encoding: .utf8)
            #expect(text.contains(#""founded": 1900"#))
            try text.replacingOccurrences(of: #""founded": 1900"#, with: #""founded": 1850"#).write(to: at("c.ctyf"), atomically: true, encoding: .utf8)
            #expect(throws: FormatError.self) { try CityFiles.convert(at("c.ctyf"), to: at("c.ctyx")) }
            #expect(!FileManager.default.fileExists(atPath: at("c.ctyx").path))
        }
    }

    // MARK: Export for Micropolis

    @Test func anExportedCityOpensAgainAsAMicropolisCity() throws {
        let city = SimulationParityTests.scriptedPort(fullSize: true)
        city.run(steps: 3 * CityCalendar.stepsPerYear)
        let bytes = try CityFiles.micropolisBytes(city)
        #expect(bytes.count == 27120)
        let back = try MicropolisImport.read(bytes, name: "Port")
        #expect(back.notes.isEmpty)
        #expect(back.city.treasury.funds == city.treasury.funds && back.city.date == city.date)
        for y in 0..<100 { for x in 0..<120 where back.city.map[x, y].use != city.map[x, y].use { Issue.record("\(x), \(y) changed") } }
    }

    // The flags as Micropolis' own source sets them, without power: 0x4000 conducts, 0x2000 burns,
    // 0x1000 clears, 0x800 is animated, and 0x400 is the centre.
    @Test(arguments: [
        (0, 0), (2, 0), (5, 0x1000), (37, 0x3000), (44, 0x1000), (52, 0), (56, 0x0800), (64, 0x1000), (66, 0x3000), (77, 0x7000),
        (82, 0x3800), (80, 0x1800), (208, 0x5000), (210, 0x7000), (221, 0x7000), (224, 0x1000), (226, 0x3000), (238, 0x3000), (240, 0x6000),
        (244, 0x7400), (249, 0x7000), (265, 0x7400), (409, 0x7400), (418, 0x7400), (750, 0x6400), (774, 0x6400), (784, 0x6400),
        (816, 0x6400), (820, 0x6800), (840, 0x3800),
    ])
    func eachTileHasMicropolisFlags(number: Int, flags: Int) {
        #expect(String(MicropolisTiles.flags(of: number), radix: 16) == String(flags, radix: 16))
    }
}
