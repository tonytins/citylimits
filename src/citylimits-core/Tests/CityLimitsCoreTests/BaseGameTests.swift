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

    // With no files to read, a city is run on what's in the code. It may differ from the files, but has to work.
    @Test func aCityCanBeBuiltAndGrowsOnTheEnginesNumbers() {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 1, funds: 200_000, definitions: .engine)
        let tools = BuildAction.allCases.filter { $0 != .bulldoze && !$0.namesBuilding }
        for (index, action) in tools.enumerated() {
            let (x, y) = (5 + index % 5 * 10, 60 + index / 5 * 10), before = city.treasury.funds
            #expect(city.perform(.build(BuildStroke(action, x, y))).wasTaken && city.treasury.funds < before, "\(action)")
        }
        // A street with homes, shops, and industry along it, and a plant at its end.
        var road = BuildStroke(.road, 5, 20), homes = BuildStroke(.zoneResidential, 6, 18), shops = BuildStroke(.zoneCommercial, 6, 22)
        road.drag(to: 40, 20)
        homes.drag(to: 38, 18)
        shops.drag(to: 20, 22)
        var works = BuildStroke(.zoneIndustrial, 24, 22)
        works.drag(to: 38, 22)
        for stroke in [road, homes, shops, works, BuildStroke(.coalPowerPlant, 42, 19)] { #expect(city.perform(.build(stroke)).wasTaken, "\(stroke)") }
        city.run(steps: 3 * CityCalendar.stepsPerYear)
        #expect(city.census.cityPopulation > 0 && !city.isBlackedOut && city.budget.lastYear.map { $0.taxIncome > 0 } == true)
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

    @Test func aDamagedGameSaysWhichFileAndRunsOnTheEnginesNumbers() throws {
        try Fixtures.withTemporaryFolder { folder in
            let missing = BaseGame(folder: folder.appendingPathComponent("nowhere"))
            #expect(missing.problem?.hasPrefix("The game's own files are missing") == true && missing.definitions == .engine)
            let copy = folder.appendingPathComponent("Common")
            try FileManager.default.copyItem(at: Self.bundled.folder, to: copy)
            #expect(BaseGame(folder: copy).problem == nil && BaseGame(folder: copy).definitions == .base)

            try FileManager.default.removeItem(at: copy.appendingPathComponent("power/plants.xml"))
            #expect(BaseGame(folder: copy).problem?.hasSuffix("power: it has no spec files.") == true)
            try "<definitions".write(to: copy.appendingPathComponent("power/plants.xml"), atomically: true, encoding: .utf8)
            let damaged = BaseGame(folder: copy)
            #expect(damaged.problem?.contains("power: plants.xml: ") == true && damaged.definitions == .engine)

            let city = CitySimulation(map: TerrainGenerator.generate(seed: 1), seed: 1, definitions: damaged.definitions)
            for _ in 0..<200 { city.tick() }
        }
    }

    // The copy in `common/` has everything the game's own files did, but only this version's is as good.
    @Test func theCopyInCommonStandsInForMissingFiles() throws {
        try Fixtures.withTemporaryFolder { folder in
            let folders = GameFolders.beside(folder), missing = BaseGame(folder: folder.appendingPathComponent("nowhere"))
            func load(_ build: String) -> SpecFolders.LoadedMods { folders.load(build: build, folders.modsFolder, ModSwitches(), game: missing) }
            let without = load("1")
            #expect(without.definitions == .engine && without.ticker == .blank && without.problems.isEmpty)

            try SpecFolders.refreshBase(folders.commonFolder, build: "1")
            let with = load("1")
            #expect(with.problems.isEmpty && with.definitions.ordinances == CityDefinitions.base.ordinances && with.definitions.building("solar-panel") != nil)
            #expect(with.definitions.advisors.allSatisfy { $0.role != nil && $0.portrait != nil } && with.ticker.messages.count == CityMessage.allCases.count)
            #expect(load("2").definitions == .engine)
            #expect(FileManager.default.fileExists(atPath: folders.commonFolder.appendingPathComponent("zones/zones.xml").path))
        }
    }

    @Test func aResourceFolderIsFoundByEitherEndingOrSaidToBeMissing() throws {
        try Fixtures.withTemporaryFolder { folder in
            for (name, ending) in [("Mac_Mac", "bundle"), ("Linux_Linux", "resources")] {
                let made = folder.appendingPathComponent("\(name).\(ending)")
                try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
                try "here".write(to: made.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
                let found = ResourceFolder.find(name, in: [folder.appendingPathComponent("elsewhere"), folder])
                #expect(try String(contentsOf: found.appendingPathComponent("file.txt"), encoding: .utf8) == "here")
            }
            #expect(!FileManager.default.fileExists(atPath: ResourceFolder.find("Nobody_Nobody", in: [folder]).path))
            #expect(!FileManager.default.fileExists(atPath: ResourceFolder.find("Nobody_Nobody", in: []).path))
        }
    }

    // It stops the game when a folder is missing, where `ResourceFolder` lets it say so.
    @Test func nothingGoesByBundleModule() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        var read = 0
        for package in try FileManager.default.contentsOfDirectory(atPath: root.path) where package.hasPrefix("citylimits-") {
            let sources = root.appendingPathComponent(package).appendingPathComponent("Sources")
            for case let file as URL in try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)) where file.pathExtension == "swift" {
                read += 1
                #expect(try !String(contentsOf: file, encoding: .utf8).contains("Bundle.module."), "\(file.path)")
            }
        }
        #expect(read > 100)
    }
}
