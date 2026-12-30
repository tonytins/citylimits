import CityLimitsText
import Foundation
import Testing

@testable import CityLimitsCore

/// Zone types: data over the three core zones, recorded on each zone's centre, saved, and played
/// as the core zone when the definitions don't have them.
struct ZoneTypeTests {
    // A hotel: a commercial zone that holds ten times the people at each level.
    static let hotel = ZoneSpec(
        id: "hotel", use: .commercial, name: "Hotel zone", price: 250, populations: [10, 20, 30, 40, 50], valueClasses: 4,
        houses: 0, tripsTo: [.residential, .commercial])

    static var withHotels: CityDefinitions {
        var definitions = CityDefinitions.base
        try! definitions.addZoneType(hotel)
        return definitions
    }

    // The scripted town with its commercial zones along row 12 made hotels.
    static func hotelTown(definitions: CityDefinitions = withHotels) -> (city: CitySimulation, hotels: [(x: Int, y: Int)]) {
        let city = SimulationParityTests.scriptedTown(definitions: definitions)
        let number = city.map.typeNumber(for: "hotel")!
        var hotels: [(x: Int, y: Int)] = []
        for x in 0..<city.map.width where city.map[x, 12].isZoneCenter && city.map[x, 12].use == .commercial {
            city.map.setState(x, 12, city.map[x, 12].typed(number))
            hotels.append((x, 12))
        }
        return (city, hotels)
    }

    @Test func aZoneTypeIsItsCoreZoneWithItsOwnNumbers() {
        let (city, hotels) = Self.hotelTown()
        #expect(hotels.count == 8)
        let centre = city.map[hotels[0].x, hotels[0].y]
        #expect(centre.type == 1)
        #expect(city.definitions.zone(of: centre, on: city.map) == Self.hotel)

        // The outer tiles stay the core zone's; only the centre names the type.
        #expect(city.map[hotels[0].x - 1, 12].type == 0)
        let core = city.map[hotels[0].x - 1, 12]
        #expect(TileState(core.kind, core.use, zonePart: core.zonePart, type: 1).type == 0)
    }

    @Test func aTypedZoneGrowsByItsTypesNumbersAndKeepsItsType() {
        let (city, hotels) = Self.hotelTown()
        city.run(steps: 3 * CityCalendar.stepsPerYear)
        var grown = 0
        for hotel in hotels {
            let centre = city.map[hotel.x, hotel.y]
            #expect(centre.use == .commercial && centre.type == 1, "the hotel at \(hotel.x), \(hotel.y) lost its type: \(centre)")
            guard centre.development > 0 else { continue }
            grown += 1
            let population = city.definitions.zone(of: centre, on: city.map).population(on: city.map, centerX: hotel.x, centerY: hotel.y)
            #expect(population == centre.development * 10)
            #expect(GameText.english.readout(hotel.x, hotel.y, on: city.map, definitions: city.definitions).hasPrefix("Hotel zone - level \(centre.development) of 5"))
        }
        #expect(grown > 0, "no hotel grew in three years")
    }

    @Test func zoneTypesAreRefusedWhenTheyDontFitTheirCoreZone() {
        func refusal(_ change: (inout ZoneSpec) -> Void) -> String? {
            var type = Self.hotel
            change(&type)
            var definitions = CityDefinitions.base
            do {
                try definitions.addZoneType(type)
                return nil
            } catch {
                return error.message
            }
        }
        #expect(refusal { _ in } == nil)
        #expect(refusal { $0.id = "commercial" } == "zone type 'commercial': the id is already taken.")
        #expect(refusal { $0.id = " hotel" } == "zone type ' hotel': its id needs 1 to 80 characters, with no space at either end.")
        #expect(refusal { $0.use = .park } == "zone type 'hotel': park isn't a core zone to build on.")
        #expect(refusal { $0.populations = [10, 20] } == "zone type 'hotel': needs 5 populations, as Commercial zone has, each 0 to 100000.")
        #expect(refusal { $0.valueClasses = 2 } == "zone type 'hotel': needs 4 land-value classes, as Commercial zone has.")
        #expect(refusal { $0.houses = 4 } == "zone type 'hotel': only a residential zone grows single houses, 0 to 8 of them.")
        #expect(refusal { $0.tripsTo = [] } == "zone type 'hotel': its trips need one to three different core zones to go to.")

        var definitions = Self.withHotels
        #expect(throws: FormatError("zone type 'hotel': the id is already taken.")) { try definitions.addZoneType(Self.hotel) }
    }

    @Test func aMapNamesAtMost255ZoneTypes() {
        let map = TileMap(width: 4, height: 4, terrain: Array(repeating: .grass, count: 16))
        #expect(map.typeNumber(for: "") == nil)
        #expect(map.typeNumber(for: "hotel") == 1)
        #expect(map.typeNumber(for: "hotel") == 1)
        for index in 2...TileState.maxType { #expect(map.typeNumber(for: "type\(index)") == index) }
        #expect(map.typeNumber(for: "one too many") == nil)
        #expect(map.typeID(0) == nil && map.typeID(1) == "hotel" && map.typeID(256) == nil)
    }

    // MARK: Laying them

    static func emptyCity(definitions: CityDefinitions = withHotels) -> CitySimulation {
        CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1, funds: 10_000, definitions: definitions)
    }

    @Test func aZoneToolLaysAZoneTypeAtItsPrice() {
        let city = Self.emptyCity()
        var stroke = BuildStroke(.zoneCommercial, 2, 2, type: "hotel")
        stroke.drag(to: 5, 2)
        let plan = BuildPlan()
        city.builder.plan(stroke, into: plan)
        #expect(plan.cost == 2 * Self.hotel.price)
        // Planning, as the preview does every frame, doesn't name the type on the map.
        #expect(city.map.typeIDs.isEmpty)

        let result = city.builder.apply(stroke)
        #expect(result.changed && result.cost == 2 * Self.hotel.price)
        #expect(city.treasury.funds == 10_000 - 2 * Self.hotel.price)
        #expect(city.map.typeIDs == ["hotel"])
        for x in [2, 5] {
            #expect(city.map[x, 2].isZoneCenter && city.map[x, 2].use == .commercial && city.map[x, 2].type == 1)
            #expect(city.definitions.zone(of: city.map[x, 2], on: city.map) == Self.hotel)
        }
        #expect(city.map[1, 1].type == 0)
    }

    @Test func aZoneTypeGoesOnlyOnGroundAndOnlyOnce() {
        let city = Self.emptyCity()
        city.builder.apply(BuildStroke(.zoneCommercial, 2, 2, type: "hotel"))
        #expect(city.builder.apply(BuildStroke(.zoneCommercial, 2, 2, type: "hotel")).reason == .alreadyDone)
        // A commercial zone isn't a hotel, nor a hotel a commercial zone, without the bulldozer.
        #expect(city.builder.apply(.zoneCommercial, 2, 2).reason == .cannotBuildHere)
        city.builder.apply(.zoneCommercial, 8, 2)
        #expect(city.builder.apply(BuildStroke(.zoneCommercial, 8, 2, type: "hotel")).reason == .cannotBuildHere)
    }

    @Test func aZoneTypeTheDefinitionsDontHaveOnThatZoneIsRefused() {
        let city = Self.emptyCity()
        for stroke in [BuildStroke(.zoneCommercial, 2, 2, type: "inn"), BuildStroke(.zoneResidential, 2, 2, type: "hotel")] {
            let result = city.builder.apply(stroke)
            #expect(result.status == .refused && result.reason == .unknownZoneType)
        }
        #expect(city.map.typeIDs.isEmpty && city.treasury.funds == 10_000)
        // A tool that doesn't lay zones has no zone type.
        #expect(BuildStroke(.road, 2, 2, type: "hotel").type == nil)
    }

    @Test func aMapWithEveryZoneTypeItCanHoldRefusesAnother() {
        let city = Self.emptyCity()
        for index in 1...TileState.maxType { _ = city.map.typeNumber(for: "type\(index)") }
        let result = city.builder.apply(BuildStroke(.zoneCommercial, 2, 2, type: "hotel"))
        #expect(result.status == .refused && result.reason == .tooManyZoneTypes)
    }

    @Test func aZoneTypesPlanSaysWhichTypeItLays() {
        let city = Self.emptyCity()
        let plan = BuildPlan()
        city.builder.plan(BuildStroke(.zoneCommercial, 2, 2, type: "hotel"), into: plan)
        #expect(plan.type == "hotel")
        city.builder.plan(BuildStroke(.zoneCommercial, 2, 2), into: plan)
        #expect(plan.type == nil)
    }

    // MARK: Drawings

    @Test func aZoneTypesArtIsLaidOutAsItsCoreZonesGrid() {
        let commercial = ZoneArtLayout(CityDefinitions.base.zone(.commercial))
        #expect((commercial.width, commercial.height, commercial.cells) == (240, 240, 21))
        #expect(commercial.origin(ofCell: 0) == (0, 0))
        // The first building is level 1 of the lowest class; the sixth, level 1 of the next.
        #expect(commercial.origin(ofCell: 1) == (0, 48))
        #expect(commercial.origin(ofCell: 5) == (192, 48))
        #expect(commercial.origin(ofCell: 6) == (0, 96))
        #expect(commercial.origin(ofCell: 20) == (192, 192))
        #expect(commercial.check(width: 240, height: 240) == nil)
        #expect(commercial.check(width: 192, height: 240) == "is 192 by 240 pixels, and needs to be 240 by 240")
    }

    static let modding = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding").standardized

    // A PNG's width and height are big-endian numbers in its header, from byte 16.
    static func pngSize(_ file: URL) throws -> (width: Int, height: Int) {
        let bytes = [UInt8](try Data(contentsOf: file))
        try #require(bytes.count > 24 && Array(bytes[1...3]) == Array("PNG".utf8), "\(file.lastPathComponent) isn't a PNG")
        let number = { (at: Int) in bytes[at..<(at + 4)].reduce(0) { $0 << 8 | Int($1) } }
        return (number(16), number(20))
    }

    // The templates in the modding docs are the size the game checks a zone type's image against.
    @Test(arguments: [TileUse.residential, .commercial, .industrial])
    func theTemplatesAreTheSizeTheGameExpects(use: TileUse) throws {
        let spec = CityDefinitions.base.zone(use)
        let layout = ZoneArtLayout(spec)
        for kind in ["guide", "base"] {
            let size = try Self.pngSize(Self.modding.appendingPathComponent("templates/zone-types/\(spec.id)-\(kind).png"))
            #expect(layout.check(width: size.width, height: size.height) == nil, "\(spec.id)-\(kind).png")
        }
    }

    @Test func aZoneTypesArtFilesAreChecked() {
        func refusal(_ change: (inout ZoneSpec) -> Void) -> String? {
            var type = Self.hotel
            change(&type)
            var definitions = CityDefinitions.base
            do {
                try definitions.addZoneType(type)
                return nil
            } catch {
                return error.message
            }
        }
        #expect(refusal { $0.drawings = "hotel.png"; $0.icon = "hotel-icon.png"; $0.selectedIcon = "hotel-icon-hi.png" } == nil)
        #expect(refusal { $0.drawings = " " } == "zone type 'hotel': its drawings can't be empty.")
        #expect(refusal { $0.selectedIcon = "hotel-icon-hi.png" } == "zone type 'hotel': a selectedIcon needs an icon to go with it.")
    }

    // MARK: The example mods

    // The mods in the modding docs, loaded as the game loads a player's mods.
    static func examples() throws -> CityDefinitions {
        let (definitions, problems) = SpecFolders.loadMods(modding.appendingPathComponent("examples"), onto: .base)
        #expect(problems == [])
        func script(of mod: String) throws -> String { try String(contentsOf: modding.appendingPathComponent("examples/\(mod)/script.lua"), encoding: .utf8) }
        #expect(definitions.mods == [
            AppliedMod(id: "bylaws", name: "Bylaws", version: nil, author: "Tony Bark", added: ModAdditions(ordinances: ["bikeLanes", "nightMarket"])),
            AppliedMod(
                id: "education", name: "Education", version: nil, author: "Tony Bark",
                added: ModAdditions(buildings: ["school", "library", "college"], publicServices: ["education"]), script: try script(of: "education")),
            AppliedMod(id: "parks-advisor", name: "Parks Advisor", version: nil, author: "Tony Bark"),
            AppliedMod(id: "relief-fund", name: "Relief Fund", version: nil, author: "Tony Bark", script: try script(of: "relief-fund")),
            AppliedMod(id: "tourism", name: "Tourism", version: nil, author: "Tony Bark", added: ModAdditions(zoneTypes: ["hotel"])),
        ])
        return definitions
    }

    @Test func theExampleModAddsHotelsWithArtTheGameTakes() throws {
        let definitions = try Self.examples()
        #expect(definitions.zoneTypes.count == 1)
        let hotel = try #require(definitions.zoneTypes["hotel"])
        #expect(hotel.use == .commercial && hotel.name == "Hotel zone")
        // It changes nothing the base game has.
        #expect(definitions.zone(.commercial) == CityDefinitions.base.zone(.commercial))

        let drawings = try Self.pngSize(URL(fileURLWithPath: try #require(hotel.drawings)))
        #expect(ZoneArtLayout(hotel).check(width: drawings.width, height: drawings.height) == nil)
        for icon in [hotel.icon, hotel.selectedIcon] {
            let size = try Self.pngSize(URL(fileURLWithPath: try #require(icon)))
            #expect(size == (34, 50))
        }
    }

    @Test func theExampleModAddsAnAdvisorWithAPortraitTheGameTakes() throws {
        let definitions = try Self.examples()
        let moss = try #require(definitions.advisors.last)
        #expect(moss.id == "moss" && moss.role == "Parks Advisor" && moss.introduction != nil)
        #expect(try Self.pngSize(URL(fileURLWithPath: try #require(moss.portrait))) == (100, 100))
        let topics = definitions.advisorTopics.filter { $0.advisor == "moss" }
        #expect(topics.map(\.id) == ["cleanAir", "greenery"] && topics.allSatisfy { $0.words != nil })
        // The game's topic keeps when it's raised.
        let game = try #require(CityDefinitions.base.advisorTopics.first { $0.id == "cleanAir" })
        #expect(topics[0].condition == game.condition && topics[0].limit == game.limit && topics[0].people == game.people)
    }

    @Test func theExampleModAddsAServiceWithBuildingsTheGameDraws() throws {
        let definitions = try Self.examples()
        #expect(definitions.publicServices == [PublicServiceSpec(id: "education", name: "Education", expectedFrom: 5000)])
        let buildings = definitions.buildings.filter { $0.provides?.service == "education" }
        #expect(buildings.map(\.id) == ["school", "library", "college"])
        for building in buildings {
            let size = try Self.pngSize(URL(fileURLWithPath: try #require(building.drawing)))
            #expect(ZoneArtLayout.building(on: .hospital).check(width: size.width, height: size.height) == nil)
            #expect(building.price != nil && building.money < 0 && building.notes.description != nil)
        }
        // The college is earned.
        #expect(definitions.withoutGameLocks.unlockNames == ["college"] && definitions.isReward("college"))
        // It changes nothing the base game has.
        #expect(definitions.buildings.filter { $0.provides == nil } == CityDefinitions.base.buildings)
    }

    // Its lines are the ticker's, so no city is marked as having it.
    @Test func theExampleModWritesTheNews() throws {
        let (definitions, ticker, mods, problems) = SpecFolders.installedMods(Self.modding.appendingPathComponent("examples"), onto: .base)
        #expect(problems == [] && mods.contains { $0.folder == "night-edition" && $0.state == .on } && !definitions.mods.contains { $0.id == "night-edition" })
        #expect(ticker.triggers.suffix(2).map(\.id) == ["longNights", "quietStreets"])
        #expect(ticker.triggers.allSatisfy { NewsTrigger.games.contains($0) == !["heavyTraffic", "longNights", "quietStreets"].contains($0.id) })
        #expect(ticker.headlines["longNights"]?.count == 2 && ticker.headlines["quietStreets"]?.count == 1)
        #expect(ticker.storyNames == ["nightWatchman"] && ticker.silentStories.names == ["toiletPaper"])
        #expect(ticker.pace.stories == 5 && ticker.pace.tips == TickerPace().tips)
    }

    // Each ordinance is asked for when the mod's page says, in its own words.
    @Test func theExampleModsOrdinancesAreAskedForInTheirOwnWords() throws {
        let definitions = try Self.examples()
        let added = definitions.ordinances.filter { CityDefinitions.base.ordinance($0.id) == nil }
        #expect(added.map(\.id) == ["bikeLanes", "nightMarket"] && added.allSatisfy { $0.description != nil })
        var watch = try #require(definitions.ordinance("neighbourhoodWatch"))
        watch.petition = CityDefinitions.base.ordinance("neighbourhoodWatch")?.petition
        #expect(watch == CityDefinitions.base.ordinance("neighbourhoodWatch"))
        #expect(CityOrdinances(definitions: definitions).choices(for: "bikeLanes").map(\.name) == ["Painted", "Behind a kerb", "Whole streets"])

        let ordinances = CityOrdinances(definitions: definitions)
        for (condition, standing, id, headline) in [
            (CityCondition.pollution, 41, "bikeLanes", "Cyclists Ask Mayor Ann For A New Bike Lane"),
            (.commercialDemand, -201, "nightMarket", "Bats Of Joffburg Want Somewhere Open"),
            (.crime, 71, "neighbourhoodWatch", "Raccoons Of Joffburg Volunteer To Watch Houses At Night"),
        ] {
            let wanted = ordinances.mostWanted(population: 2000) { $0 == condition ? standing : 0 }
            #expect(wanted?.id == id && wanted?.petition?.headline(in: "Joffburg", mayor: "Mayor Ann") == headline)
        }
    }

    @Test func theExampleModsHotelsGrowAndOutliveTheMod() throws {
        let definitions = try Self.examples()
        let hotel = try #require(definitions.zoneTypes["hotel"])
        let city = SimulationParityTests.scriptedTown(definitions: definitions)
        var hotels: [Int] = []
        for x in 0..<city.map.width where city.map[x, 12].isZoneCenter && city.map[x, 12].use == .commercial {
            city.builder.apply(.bulldoze, x, 12)
            #expect(city.builder.apply(BuildStroke(.zoneCommercial, x, 12, type: "hotel")).status == .built)
            hotels.append(x)
        }
        city.run(steps: 3 * CityCalendar.stepsPerYear)
        let grown = hotels.filter { city.map[$0, 12].development > 0 }
        #expect(!grown.isEmpty, "no hotel grew in three years")
        for x in grown {
            let spec = city.definitions.zone(of: city.map[x, 12], on: city.map)
            #expect(spec == hotel)
            #expect(spec.population(on: city.map, centerX: x, centerY: 12) == hotel.populations[city.map[x, 12].development - 1])
        }

        // Without the mod they are commercial zones; saved there and opened with it, hotels again.
        let without = try CitySnapshot(of: city).city(definitions: .base)
        #expect(without.notes.count == 2 && without.notes[0].hasPrefix("It was played with "))
        #expect(without.notes.last == "Tourism isn't installed")
        without.city.run(steps: CityCalendar.stepsPerYear)
        let again = try CitySnapshot(of: without.city).city(definitions: definitions)
        // It names the mod again, and says nothing of the hotels.
        #expect(again.notes.count == 1 && !again.notes[0].contains("hotel"))
        for x in hotels { #expect(again.city.definitions.zone(of: again.city.map[x, 12], on: again.city.map) == hotel) }
    }

    // MARK: Saving

    @Test func zoneTypesSurviveASnapshot() throws {
        let (city, hotels) = Self.hotelTown()
        city.run(steps: CityCalendar.stepsPerYear)
        let snapshot = CitySnapshot(of: city)
        #expect(snapshot.parts["zoneTypes"] != nil)
        let loaded = try snapshot.city(definitions: Self.withHotels)
        #expect(loaded.notes.isEmpty)
        #expect(loaded.city.map.typeIDs == ["hotel"])
        for hotel in hotels { #expect(loaded.city.map[hotel.x, hotel.y].type == 1) }
        #expect(CitySnapshot(of: loaded.city) == snapshot)
    }

    @Test func aCityWithoutZoneTypesSavesNone() throws {
        let city = SimulationParityTests.scriptedTown()
        // A type the map names but no zone is doesn't make it into the save.
        _ = city.map.typeNumber(for: "hotel")
        #expect(CitySnapshot(of: city).parts["zoneTypes"] == nil)
    }

    @Test func aMissingZoneTypePlaysAsItsCoreZoneAndComesBack() throws {
        let (city, hotels) = Self.hotelTown()
        city.run(steps: CityCalendar.stepsPerYear)
        let snapshot = CitySnapshot(of: city)

        // Opened without the type, the hotels are commercial zones that still name it.
        let without = try snapshot.city(definitions: .base)
        #expect(without.notes == [
            "A mod isn't installed",
        ])
        let centre = without.city.map[hotels[0].x, hotels[0].y]
        #expect(centre.type == 1)
        #expect(without.city.definitions.zone(of: centre, on: without.city.map) == CityDefinitions.base.zone(.commercial))
        without.city.run(steps: 100)

        // Saved and opened again with the type, they are hotels once more.
        let again = try CitySnapshot(of: without.city).city(definitions: Self.withHotels)
        #expect(again.notes.isEmpty)
        let back = again.city.map[hotels[0].x, hotels[0].y]
        #expect(again.city.definitions.zone(of: back, on: again.city.map) == Self.hotel)
    }

    @Test func aTypeOnAnotherCoreZonePlaysAsTheZoneItIsOn() throws {
        var industrialHotel = Self.hotel
        industrialHotel.use = .industrial
        industrialHotel.populations = [10, 20, 30, 40]
        industrialHotel.valueClasses = 2
        var definitions = CityDefinitions.base
        try definitions.addZoneType(industrialHotel)
        let (city, hotels) = Self.hotelTown()
        let loaded = try CitySnapshot(of: city).city(definitions: definitions)
        #expect(loaded.notes.count == 1)
        let centre = loaded.city.map[hotels[0].x, hotels[0].y]
        #expect(loaded.city.definitions.zone(of: centre, on: loaded.city.map) == CityDefinitions.base.zone(.commercial))
    }

    @Test(arguments: [
        (#"[{"id": "hotel", "core": "commercial", "zones": [8, 12, 8, 12]}]"#, "zoneTypes.types[0].zones: the one at 8, 12 is listed twice."),
        (
            #"[{"id": "hotel", "core": "commercial", "zones": [8, 12]}, {"id": "inn", "core": "commercial", "zones": [8, 12]}]"#,
            "zoneTypes.types[1].zones: the one at 8, 12 is listed twice."
        ),
        (#"[{"id": "hotel", "core": "commercial", "zones": [8]}]"#, "zoneTypes.types[0].zones: needs the x and y of each centre in turn."),
        (#"[{"id": "", "core": "commercial", "zones": [8, 12]}]"#, "zoneTypes.types[0].id: needs 1 to 80 characters, with no space at either end."),
    ])
    func aBadZoneTypesPartIsRefusedSayingWhere(types: String, message: String) throws {
        let part = JSON.object([("types", try JSON.parse(types))])
        #expect(throws: FormatError(message)) {
            try Fixtures.open(SimulationParityTests.scriptedTown(), with: "zoneTypes", as: part, definitions: Self.withHotels)
        }
    }
}
