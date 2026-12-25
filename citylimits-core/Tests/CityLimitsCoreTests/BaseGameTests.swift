import Foundation
import Testing

@testable import CityLimitsCore

/// The base game's folders, which are read as mods are, and copies of them.
struct BaseGameTests {
    private static let bundled = BaseGame.bundled

    // A copy of one of the game's folders in a folder of mods, with some of its text changed.
    private static func copy(_ name: String, to mods: URL, _ changes: [(file: String, from: String, to: String)] = []) throws {
        let copy = mods.appendingPathComponent(name)
        try FileManager.default.copyItem(at: bundled.folder.appendingPathComponent(name), to: copy)
        for change in changes { try Self.change(copy.appendingPathComponent(change.file), change.from, change.to) }
    }

    private static func change(_ file: URL, _ from: String, _ to: String) throws {
        let text = try String(contentsOf: file, encoding: .utf8)
        try #require(text.contains(from), "\(file.lastPathComponent) has no '\(from)'")
        try text.replacingOccurrences(of: from, with: to).write(to: file, atomically: true, encoding: .utf8)
    }

    @Test func everyFolderIsReadAndHasNoMistake() throws {
        #expect(Self.bundled.problem == nil)
        let found = try FileManager.default.contentsOfDirectory(atPath: Self.bundled.folder.path).filter { !$0.hasPrefix(".") }
        #expect(Set(found) == Set(BaseGame.folderNames + [BaseGame.readme]) && Set(BaseGame.folderNames).count == BaseGame.folderNames.count)
    }

    // What the engine starts from is only there for the files to go over.
    @Test func theFilesSayEverythingTheEngineLeavesOpen() {
        let (game, engine) = (Self.bundled.definitions, CityDefinitions.engine)
        for (use, zone) in game.zones { #expect(zone.name != engine.zone(use).name && zone.price > 0 && !zone.populations.contains(0)) }
        for (use, plant) in game.plants { #expect(plant.name != engine.plants[use]?.name && plant.price > 0 && plant.capacity > 1) }
        for (use, service) in game.services { #expect(service.name != engine.services[use]?.name && service.price > 0 && service.upkeep > 0) }
        for (use, facility) in game.facilities { #expect(facility.name != engine.facilities[use]?.name && facility.price > 0) }
        #expect(zip(game.economy.lenders, engine.economy.lenders).allSatisfy { $0.name != $1.name && $0.amount > 1 && $0.interest > 0 })
        #expect(game.economy.startingFunds > 0 && game.economy.taxRate > 0 && game.infrastructure.road > 0 && game.infrastructure.clearing > 0)
    }

    // A city goes by neither, so a mod's words and art are told from the game's.
    @Test func whatACityRunsOnHasNoWordsOrArt() {
        #expect(Self.bundled.definitions.advisors.allSatisfy { $0.role == nil && $0.portrait == nil && $0.opinions.isEmpty })
        #expect(Self.bundled.definitions.buildings.allSatisfy { $0.drawing == nil } && Self.bundled.definitions.advisorTopics.allSatisfy { $0.words == nil })
        #expect(Self.bundled.portraits.count == 3 && Self.bundled.drawings.map(\.id) == ["tpaw-warehouse", "solar-panel"])
        #expect((Self.bundled.portraits + Self.bundled.drawings).allSatisfy { FileManager.default.fileExists(atPath: $0.file.path) })
    }

    @Test(arguments: BaseGame.folderNames) func anUnchangedCopyChangesNothing(name: String) throws {
        try Fixtures.withTemporaryFolder { folder in
            try Self.copy(name, to: folder)
            let loaded = SpecFolders.installedMods(folder, onto: .base)
            #expect(loaded.mods.map(\.state) == [.on] && loaded.ticker == ModTicker())
            var definitions = loaded.definitions
            definitions.mods = []
            #expect(definitions == .base)
        }
    }

    @Test func aChangedCopyGoesOverTheGame() throws {
        try Fixtures.withTemporaryFolder { folder in
            try Self.copy("zones", to: folder, [("zones.xml", #"name="Residential zone" price="100""#, #"name="Homes" price="70""#)])
            try Self.copy("solar-panels", to: folder)
            try Data([1, 2, 3]).write(to: folder.appendingPathComponent("solar-panels/art/solar-panel.png"))
            let loaded = SpecFolders.installedMods(folder, onto: .base)
            #expect(loaded.mods.map(\.state) == [.on, .on])
            #expect(loaded.definitions.zone(.residential).name == "Homes" && loaded.definitions.zone(.residential).price == 70)
            #expect(loaded.definitions.zone(.commercial) == CityDefinitions.base.zone(.commercial))
            #expect(loaded.definitions.building("solar-panel")?.drawing?.hasSuffix("solar-panels/art/solar-panel.png") == true)
            #expect(loaded.definitions.building("tpaw-warehouse")?.drawing == nil)
        }
    }

    // Only the sets it changed are its own, and they take the place of the game's rather than joining them.
    @Test func aChangedCopyOfTheNewsReplacesWhatItChanged() throws {
        let game = Self.bundled.toldTicker
        try Fixtures.withTemporaryFolder { folder in
            try Self.copy("news", to: folder, [("english.dir/_21_headlines.cst", "Moving Left Since It Was Switched On", "Moving Right")])
            let ticker = SpecFolders.installedMods(folder, onto: .base).ticker
            #expect(Set(ticker.headlines.keys) == ["flavour"] && ticker.headlines["flavour"]?.count == game.headlines["flavour"]?.count)
            #expect(ticker.headlines["flavour"]?.first == "Pawprint Press: Moving Right" && ticker.silentHeadlines.names == ["flavour"])
            #expect(ticker.stories.isEmpty && ticker.fnn.isEmpty && ticker.messages.isEmpty)
        }
    }

    @Test func aChangeInCommonCountsUntilTheNextVersion() throws {
        try Fixtures.withTemporaryFolder { folder in
            try SpecFolders.refreshBase(folder, build: "1")
            #expect(SpecFolders.loadBase(folder).definitions == .base && SpecFolders.loadBase(folder).problems.isEmpty)
            try Self.change(folder.appendingPathComponent("zones/zones.xml"), #"price="100""#, #"price="70""#)
            let changed = SpecFolders.loadBase(folder)
            #expect(changed.definitions.zone(.residential).price == 70 && changed.definitions.mods.isEmpty && changed.problems.isEmpty)
            try SpecFolders.refreshBase(folder, build: "2")
            #expect(SpecFolders.loadBase(folder).definitions == .base)
        }
    }

    // Before 1.0.600 they were read, so whoever put one there hears of it.
    @Test func whatIsntTheGamesInCommonIsLeftOutAndNamed() throws {
        try Fixtures.withTemporaryFolder { folder in
            try "<definitions version=\"1\"/>".write(to: folder.appendingPathComponent("zones.xml"), atomically: true, encoding: .utf8)
            try "<definitions version=\"1\"/>".write(to: folder.appendingPathComponent("mine.xml"), atomically: true, encoding: .utf8)
            try SpecFolders.refreshBase(folder, build: "1")
            let loaded = SpecFolders.loadBase(folder)
            #expect(loaded.definitions == .base && loaded.problems.count == 1 && loaded.problems.first?.hasPrefix("'mine.xml' in") == true)
        }
    }

    @Test func aDamagedGameSaysWhichFileAndHasNoCities() throws {
        try Fixtures.withTemporaryFolder { folder in
            #expect(BaseGame(folder: folder.appendingPathComponent("nowhere")).problem?.contains("zones: it has no mod.xml") == true)
            let copy = folder.appendingPathComponent("Common")
            try FileManager.default.copyItem(at: Self.bundled.folder, to: copy)
            #expect(BaseGame(folder: copy).problem == nil && BaseGame(folder: copy).definitions == .base)

            try FileManager.default.removeItem(at: copy.appendingPathComponent("power/plants.xml"))
            #expect(BaseGame(folder: copy).problem?.hasSuffix("power: it has no spec files.") == true)
            try "<definitions".write(to: copy.appendingPathComponent("power/plants.xml"), atomically: true, encoding: .utf8)
            let damaged = BaseGame(folder: copy)
            #expect(damaged.problem?.contains("power: plants.xml: ") == true && damaged.definitions == .engine)

            // It can still be asked for a city, which stands empty rather than stopping the game.
            let city = CitySimulation(map: TerrainGenerator.generate(seed: 1), seed: 1, definitions: damaged.definitions)
            for _ in 0..<200 { city.tick() }
        }
    }
}
