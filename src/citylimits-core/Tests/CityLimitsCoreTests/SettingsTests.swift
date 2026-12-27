import Foundation
import Testing

@testable import CityLimitsCore

struct SettingsTests {
    @Test func restoringDefaultsLeavesWhatTheWindowDoesNotShow() {
        let changed = GameSettings.read(
            #"{"WindowWidth": 1600, "WindowHeight": 900, "Speed": 3, "AutosaveSlots": 2, "Fullscreen": true, "Disasters": false, "Fires": false, "Monsters": false, "SlidingMenus": false, "MovingSkyline": false, "SkipIntro": true, "SlowForDisasters": false, "ModsOff": ["bylaws"], "Mods": false, "Scripts": false, "SaveOlderFormats": true}"#
        ).settings
        let restored = changed.withDefaults
        let expected = GameSettings.read(#"{"WindowWidth": 1600, "WindowHeight": 900, "Speed": 3, "ModsOff": ["bylaws"], "Mods": false, "Scripts": false, "SaveOlderFormats": true}"#).settings
        #expect(restored == expected && restored != changed)
        #expect(restored.withDefaults == restored)
    }

    @Test func aFileTheCSharpBuildWroteReadsWithItsOwnFieldKept() {
        let text = """
            {"WindowWidth": 1600, "WindowHeight": 900, "Speed": 2, "AutosaveSlots": 2, "Fullscreen": false,
             "Disasters": true, "Fires": false, "Floods": true, "Earthquakes": true, "SaveOlderFormats": true,
             "Meltdowns": false, "AirCrashes": true, "Shipwrecks": true, "Tornadoes": true, "Monsters": false}
            """
        let (settings, warning) = GameSettings.read(text)
        #expect(warning == nil)
        #expect(settings.windowWidth == 1600 && settings.windowHeight == 900)
        #expect(settings.speed == .fast && settings.autosaveSlots == 2)
        #expect(!settings.fires && !settings.meltdowns && !settings.monsters && settings.floods)
        #expect(settings.kept.map(\.key) == ["SaveOlderFormats"])

        // Written back, it reads the same, SaveOlderFormats and all.
        let again = GameSettings.read(settings.text())
        #expect(again.warning == nil)
        #expect(again.settings == settings)
        #expect(settings.text().contains("\"SaveOlderFormats\""))
    }

    @Test func aDamagedFileIsCopiedBesideItselfAndNoCopyIsReplaced() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("settings.json")
        #expect(throws: FormatError.self) { try GameSettings.keepDamaged(file) }
        for (text, name) in [("{\"Speed\": 3,", "settings (damaged).json"), ("{]", "settings (damaged) 2.json")] {
            try Data(text.utf8).write(to: file)
            let copy = try GameSettings.keepDamaged(file)
            #expect(copy.lastPathComponent == name)
            try GameSettings().save(to: file)
            #expect(try String(contentsOf: copy, encoding: .utf8) == text)
        }
    }

    @Test func aMissingSettingTakesItsDefaultQuietly() {
        let (settings, warning) = GameSettings.read(#"{"Speed": 0}"#)
        #expect(warning == nil)
        #expect(settings.speed == .paused)
        #expect(settings.windowWidth == 1280 && settings.autosaveSlots == 1 && settings.disasters)
    }

    @Test func theModsSwitchedOffAreKept() {
        var settings = GameSettings()
        settings.mods = ModSwitches(mods: false, scripts: false, off: ["tourism", "bylaws"])
        #expect(GameSettings.read(settings.text()).settings == settings)

        let (some, warning) = GameSettings.read(#"{"ModsOff": ["bylaws", 3]}"#)
        #expect(some.mods.off == ["bylaws"] && warning?.contains("ModsOff") == true)
        let (none, wrong) = GameSettings.read(#"{"ModsOff": "bylaws", "AutosaveSlots": 2}"#)
        #expect(none.mods.off.isEmpty && none.autosaveSlots == 2 && wrong?.contains("ModsOff") == true)
    }

    @Test func theInterfacesSizeIsKept() {
        var settings = GameSettings()
        settings.interfaceSize = 150
        #expect(GameSettings.read(settings.text()).settings == settings)
        #expect(settings.withDefaults.interfaceSize == 100 && settings != settings.withDefaults)

        let (wrong, warning) = GameSettings.read(#"{"InterfaceSize": 1000}"#)
        #expect(wrong.interfaceSize == 100 && warning?.contains("InterfaceSize 1000, outside 100 to 200") == true)
    }

    @Test func aBadSettingTakesItsDefaultAndIsNamed() {
        let (settings, warning) = GameSettings.read(#"{"WindowWidth": 100, "AutosaveSlots": "two", "Fires": 1, "Speed": 3}"#)
        #expect(settings.windowWidth == 1280 && settings.autosaveSlots == 1 && settings.fires)
        #expect(settings.speed == .superFast)
        let named = warning ?? ""
        #expect(named.contains("WindowWidth 100, outside 640 to 3840"))
        #expect(named.contains("AutosaveSlots that isn't a whole number"))
        #expect(named.contains("Fires that isn't true or false"))
    }

    @Test func theIntroPlaysAndTheSkylineMovesUntilTheyreTurnedOff() {
        let usual = GameSettings.read("{}").settings
        #expect(usual.slidingMenus && usual.movingSkyline && !usual.skipIntro)
        var settings = GameSettings()
        settings.slidingMenus = false
        settings.movingSkyline = false
        settings.skipIntro = true
        #expect(GameSettings.read(settings.text()).settings == settings)
    }

    @Test func tipsShowUntilTheyreTurnedOffAndTheNextOneIsKept() {
        var settings = GameSettings.read("{}").settings
        #expect(settings.tipWindow && settings.tickerTips && settings.nextTip == 0)
        (settings.tipWindow, settings.tickerTips, settings.nextTip) = (false, false, 7)
        #expect(GameSettings.read(settings.text()).settings == settings)
        // Restoring the defaults brings tips back, from where they were.
        let restored = settings.withDefaults
        #expect(restored.tipWindow && restored.tickerTips && restored.nextTip == 7)
        let (bad, warning) = GameSettings.read(#"{"NextTip": -1}"#)
        #expect(bad.nextTip == 0 && warning?.contains("NextTip") == true)
    }

    @Test func aDisasterSlowsTheCityUntilThatsTurnedOff() {
        var settings = GameSettings.read("{}").settings
        #expect(settings.slowForDisasters)
        settings.slowForDisasters = false
        #expect(GameSettings.read(settings.text()).settings == settings && settings != GameSettings())
    }

    @Test(arguments: ["", "[1, 2]", "{not json"])
    func aFileWithNoSettingsGivesTheDefaults(text: String) {
        let (settings, warning) = GameSettings.read(text)
        #expect(settings == GameSettings())
        #expect(warning != nil)
    }

    @Test func aMissingFileGivesTheDefaultsAndSavingWritesOne() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-settings-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("settings.json")
        #expect(GameSettings.load(file).settings == GameSettings())
        #expect(GameSettings.load(file).warning == nil)

        var settings = GameSettings()
        settings.autosaveSlots = 0
        settings.tornadoes = false
        try settings.save(to: file)
        #expect(GameSettings.load(file).settings == settings)
    }

    @Test func disastersNeedTheirMasterSwitch() {
        var settings = GameSettings()
        #expect(settings.randomDisasters == Set(Disaster.allCases))
        settings.floods = false
        #expect(settings.randomDisasters == Set(Disaster.allCases).subtracting([.flood]))
        settings.disasters = false
        #expect(settings.randomDisasters.isEmpty)
    }
}

struct AutosaveTests {
    @Test func anAutosaveIsDueAfterFifteenMinutes() {
        var autosave = Autosave()
        let early = autosave.advance(14 * 60, held: false)
        // Time behind a window, or a broken frame time, doesn't count.
        let held = autosave.advance(10 * 60, held: true)
        let broken = autosave.advance(.nan, held: false)
        let negative = autosave.advance(-5, held: false)
        #expect(!early && !held && !broken && !negative)
        let due = autosave.advance(60, held: false)
        #expect(due)
        #expect(autosave.openSeconds == 0)
    }

    @Test func autosavesSitBesideTheCitysOwnFile() {
        #expect(Autosave.fileName(for: "Port Town", slot: 1) == "Port Town (autosave).ctyx")
        #expect(Autosave.fileName(for: "Port Town", slot: 2, extension: "ctyf") == "Port Town (autosave 2).ctyf")
        #expect(Autosave.fileName(for: "Port Town", slot: 0) == nil && Autosave.fileName(for: "Port Town", slot: Autosave.mostNamed + 1) == nil)
        #expect(Autosave.fileName(for: "", slot: 1) == nil)

        let autosave = URL(fileURLWithPath: "/cities/Port Town (autosave 2).ctyx")
        #expect(Autosave.isAutosave(autosave))
        #expect(!Autosave.isAutosave(URL(fileURLWithPath: "/cities/Port Town.ctyx")))
        #expect(Autosave.cityFile(for: autosave).path == "/cities/Port Town.ctyx")
    }

    private static func town() -> CitySimulation {
        let (width, height) = (TileMap.defaultWidth, TileMap.defaultHeight)
        let city = CitySimulation(map: TileMap(width: width, height: height, terrain: Array(repeating: .grass, count: width * height)), seed: 1)
        city.perform(.rename("Town"))
        return city
    }

    @Test func theNextAutosaveTakesAFreeSlotThenTheOldest() throws {
        try Fixtures.withTemporaryFolder { folder in
            let city = Self.town()
            let first = try Autosave.nextFile(in: folder, for: city, slots: 2)
            #expect(first.lastPathComponent == "Town (autosave).ctyx")
            try CityFiles.write(city, to: first)
            #expect(try Autosave.nextFile(in: folder, for: city, slots: 1) == first)
            let second = try Autosave.nextFile(in: folder, for: city, slots: 2)
            #expect(second.lastPathComponent == "Town (autosave 2).ctyx")
            try CityFiles.write(city, to: second)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -60)], ofItemAtPath: first.path)
            #expect(try Autosave.nextFile(in: folder, for: city, slots: 2) == first)
        }
    }

    /// Two cities can share a name, as a player's Bridgeport and the built-in one do.
    @Test func anAutosaveNeverReplacesAnotherCitys() throws {
        try Fixtures.withTemporaryFolder { folder in
            let (city, other) = (Self.town(), Self.town())
            let theirs = folder.appendingPathComponent("Town (autosave).ctyx"), damaged = folder.appendingPathComponent("Town (autosave 2).ctyx")
            try CityFiles.write(other, to: theirs)
            try Data("not a city".utf8).write(to: damaged)
            let mine = try Autosave.nextFile(in: folder, for: city, slots: 1)
            #expect(mine.lastPathComponent == "Town (autosave 3).ctyx")
            try CityFiles.write(city, to: mine)
            #expect(try Autosave.nextFile(in: folder, for: city, slots: 1) == mine && Autosave.nextFile(in: folder, for: other, slots: 1) == theirs)
            #expect(CityFiles.isCity(city, in: mine) && !CityFiles.isCity(city, in: theirs) && !CityFiles.isCity(city, in: damaged))
            #expect(!CityFiles.isCity(city, in: Autosave.cityFile(for: mine)))

            for slot in 4...Autosave.mostNamed { try Data().write(to: folder.appendingPathComponent(#require(Autosave.fileName(for: "Town", slot: slot)))) }
            #expect(throws: FormatError("50 other cities called Town have autosaves.")) { try Autosave.nextFile(in: folder, for: Self.town(), slots: 1) }
        }
    }

    @Test func anAutosaveIsNotedUntilItsPutAway() throws {
        try Fixtures.withTemporaryFolder { folder in
            let note = UnsavedNote(file: folder.appendingPathComponent("settings/unsaved.json"))
            #expect(try note.read() == nil)
            try note.remove()
            for slot in 1...2 {
                let name = try #require(Autosave.fileName(for: "São Town", slot: slot))
                try note.write(folder.appendingPathComponent(name))
                #expect(try note.read() == name)
            }
            try note.remove()
            #expect(try note.read() == nil)
        }
    }

    /// Nothing but an autosave among the player's cities is offered to them.
    @Test(arguments: [
        "", "not a note", "[]", "{}", #"{"Autosave": 3}"#, #"{"Autosave": "Town.ctyx"}"#, #"{"Autosave": "../Town (autosave).ctyx"}"#,
        #"{"Autosave": "/etc/Town (autosave).ctyx"}"#,
    ])
    func aNoteThatNamesNoAutosaveIsRefused(text: String) throws {
        try Fixtures.withTemporaryFolder { folder in
            let note = UnsavedNote(file: folder.appendingPathComponent("unsaved.json"))
            try Data(text.utf8).write(to: note.file)
            #expect(throws: FormatError.self) { try note.read() }
        }
    }

    @Test func aFireHoldsSavingUntilItsOut() throws {
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 4), seed: 4)
        #expect(!city.holdsSaving)
        let spot = try #require((0..<city.map.height).lazy.flatMap { y in (0..<city.map.width).lazy.map { (x: $0, y: y) } }
            .first { city.hazards.canBurn($0.x, $0.y) })
        _ = city.hazards.ignite(spot.x, spot.y)
        #expect(city.holdsSaving)
        #expect(city.disastersUnderWay == [.fireReported])
        city.hazards.putOut(spot.x, spot.y)
        #expect(!city.holdsSaving)
        #expect(city.disastersUnderWay.isEmpty)
    }
}
