import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

/// What a city keeps of the mods it has used, and what's left when one is missing.
struct CityModsTests {
    private static let campus = """
        <definitions version="1">
          <publicService id="education" name="Education"/>
          <building id="school" on="hospital" name="School" price="100"><provides service="education"/></building>
          <building id="fair" on="hospital" name="Fair"><deal fee="100"><petition when="crime" above="0"><headline>A fair</headline></petition></deal></building>
          <zoneType id="dorms" on="residential" name="Dorms"/>
          <ordinance id="curfew" name="Curfew" category="other" money="-1"/>
        </definitions>
        """
    private static let other = #"<definitions version="1"><building id="hut" on="hospital" name="Hut" price="5"/></definitions>"#

    /// The definitions with these mods installed, each with one file.
    private static func installed(_ mods: [(id: String, name: String, xml: String)]) throws -> CityDefinitions {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("city-mods-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for mod in mods {
            let place = folder.appendingPathComponent(mod.id)
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try "<mod version=\"1\" id=\"\(mod.id)\" name=\"\(mod.name)\"/>".write(to: place.appendingPathComponent("mod.xml"), atomically: true, encoding: .utf8)
            try mod.xml.write(to: place.appendingPathComponent("all.xml"), atomically: true, encoding: .utf8)
        }
        let (definitions, problems) = SpecFolders.loadMods(folder, onto: .base)
        try #require(problems == [])
        return definitions
    }

    private static func withCampus() throws -> CityDefinitions { try installed([("campus", "Campus", campus)]) }

    /// A city that uses everything the mod adds, beside a plain zone and a hospital's neighbour.
    private static func city(_ definitions: CityDefinitions) throws -> CitySimulation {
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, definitions: definitions)
        for (action, x, type) in [
            (BuildAction.building, 10, "school"), (.zoneResidential, 14, "dorms"), (.zoneResidential, 18, nil),
        ] as [(BuildAction, Int, String?)] {
            let result = city.perform(.build(BuildStroke(action, x, 10, type: type)))
            try #require(result.wasTaken)
        }
        try #require(city.perform(.setOrdinance("curfew", enacted: true)) == .done)
        try #require(city.perform(.setPublicServiceFunding("education", 60)) == .done)
        _ = city.ordinances.quiet(Petition.dealID(of: "fair"))
        return city
    }

    private static func reopened(_ city: CitySimulation, _ definitions: CityDefinitions = .base) throws -> LoadedCity {
        try CityFiles.read(bytes: CityFiles.bytes(city), definitions: definitions)
    }

    private static let left = ModAdditions(zoneTypes: ["dorms"], buildings: ["school", "fair"], ordinances: ["curfew"], publicServices: ["education"])

    @Test func aModSaysWhatItAdds() throws {
        let definitions = try Self.installed([("campus", "Campus", Self.campus), ("later", "Later", Self.campus.replacing("dorms", with: "flats"))])
        #expect(definitions.mods.map(\.added) == [Self.left, ModAdditions(zoneTypes: ["flats"])])
    }

    private static func folder(_ mods: [(id: String, attributes: String, xml: String?)], _ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mod-order-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for mod in mods {
            let place = folder.appendingPathComponent(mod.id)
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try "<mod version=\"1\" id=\"\(mod.id)\" name=\"\(mod.id)\" \(mod.attributes)/>".write(to: place.appendingPathComponent("mod.xml"), atomically: true, encoding: .utf8)
            try mod.xml?.write(to: place.appendingPathComponent("all.xml"), atomically: true, encoding: .utf8)
        }
        try body(folder)
    }

    @Test func modsGoByTheirOrderAndThenTheirIDs() throws {
        func zone(_ price: Int) -> String { "<definitions version=\"1\"><zone id=\"commercial\" price=\"\(price)\"/></definitions>" }
        let mods = [
            ("a", #"order="MOD200""#, zone(1)), ("b", "", zone(2)), ("c", #"order="mod7""#, zone(3)), ("d", #"order=" MOD100 ""#, zone(4)), ("e", #"order="MOD007""#, zone(5)),
        ]
        try Self.folder(mods.map { ($0.0, $0.1, $0.2) }) { folder in
            let (definitions, problems) = SpecFolders.loadMods(folder, onto: .base)
            #expect(problems == [])
            #expect(definitions.mods.map(\.id) == ["c", "e", "b", "d", "a"])
            // The last has its way.
            #expect(definitions.zones[.commercial]?.price == 1)
            // One that's off keeps its place in the list.
            let listed = SpecFolders.installedMods(folder, onto: .base, switches: ModSwitches(off: ["e"])).mods
            #expect(listed.map(\.folder) == ["c", "e", "b", "d", "a"] && listed[1].state == .off)
        }
    }

    @Test func zerosInFrontOfAnOrderDontCount() throws {
        for (order, number) in [("MOD1", 1), ("MOD01", 1), ("MOD001", 1), ("MOD20", 20), ("MOD020", 20), ("MOD999", 999)] {
            #expect(try ModManifest.read(xml: "<mod version=\"1\" id=\"a\" name=\"A\" order=\"\(order)\"/>", folder: "a").order == number)
        }
    }

    @Test func anOrderThatIsntAModsIsRefused() throws {
        for order in ["GP01", "GP1", "gp1"] {
            #expect(throws: FormatError("line 1, <mod> order: '\(order)' is for a pack that comes with the game. A mod's is MOD and a number from 1 to 999, such as MOD200.")) {
                try ModManifest.read(xml: "<mod version=\"1\" id=\"a\" name=\"A\" order=\"\(order)\"/>", folder: "a")
            }
        }
        for order in ["", "200", "MOD", "MOD0", "MOD1000", "MOD-1", "MOD+1", "MOD 1", "EP01", "MOD٣"] {
            #expect(throws: FormatError("line 1, <mod> order: needs MOD and a number from 1 to 999, such as MOD200, not '\(order)'.")) {
                try ModManifest.read(xml: "<mod version=\"1\" id=\"a\" name=\"A\" order=\"\(order)\"/>", folder: "a")
            }
        }
    }

    // It's for show, so a city never hears of a mod with nothing else.
    @Test func theLastModOnWithASignHangsIt() throws {
        let mods: [(id: String, attributes: String, xml: String?)] = [("a", #"sign="art/a.png" order="MOD300""#, nil), ("b", #"sign="b.png""#, nil), ("c", "", Self.other)]
        try Self.folder(mods) { folder in
            func sign(off: Set<String> = [], all: Bool = true) -> String? {
                let mods = SpecFolders.installedMods(folder, onto: .base, switches: ModSwitches(mods: all, off: off)).mods
                return SpecFolders.sign(of: mods, in: folder).map { $0.path.replacing(folder.standardizedFileURL.path, with: "") }
            }
            #expect(sign() == "/a/art/a.png")
            #expect(sign(off: ["a"]) == "/b/b.png")
            #expect(sign(off: ["a", "b"]) == nil && sign(all: false) == nil)
            #expect(SpecFolders.loadMods(folder, onto: .base).definitions.mods.map(\.id) == ["c"])
        }
        for path in ["../a.png", "/etc/a.png", ""] {
            #expect(throws: FormatError("line 1, <mod> sign: '\(path)' needs to be a file in the mod's folder, or in a folder within it.")) {
                try ModManifest.read(xml: "<mod version=\"1\" id=\"a\" name=\"A\" sign=\"\(path)\"/>", folder: "a")
            }
        }
    }

    // With the game's own files missing, Remove from City would take its buildings out for good.
    @Test func whatTheGameAddsIsNeverAMissingMods() throws {
        // One that isn't in the list would be taken for a mod's. The list may name more.
        let unlisted = ModAdditions(in: .base).subtracting(ModAdditions(in: .engine)).subtracting(.games)
        #expect(unlisted.isEmpty, "add to ModAdditions.games: \(unlisted)")
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5)
        try #require(city.perform(.build(BuildStroke(.smallBuilding, 10, 10, type: CityDefinitions.solarPanel))).wasTaken)
        try #require(city.perform(.setOrdinance("parkingFines", enacted: true)) == .done)
        let without = try Self.reopened(city, .engine)
        #expect(without.notes.isEmpty && without.city.missingMods.isEmpty && !without.city.ordinances.isEnacted("parkingFines"))
        #expect(without.city.perform(.removeMod(MissingMod.unknownID)) == .refused(.modNotMissing))
        // They're all back with the files.
        let back = try Self.reopened(without.city).city
        #expect(back.ordinances.isEnacted("parkingFines") && back.definitions.building(of: back.map[10, 10], on: back.map)?.id == CityDefinitions.solarPanel)
    }

    @Test func aMissingModIsNamedAndRememberedThroughSaves() throws {
        let definitions = try Self.withCampus()
        let city = try Self.city(definitions)
        #expect(city.missingMods.isEmpty)
        var without = try Self.reopened(city)
        #expect(without.notes == ["Campus isn't installed"])
        // Saved without it more than once, it's still known, where the mods played with are forgotten.
        without = try Self.reopened(without.city)
        #expect(without.city.missingMods == [MissingMod(id: "campus", name: "Campus", left: Self.left, zones: 1, buildings: 1)])
        #expect(without.notes == ["Campus isn't installed"])

        let back = try Self.reopened(without.city, definitions)
        #expect(back.city.missingMods.isEmpty && back.city.ordinances.isEnacted("curfew") && back.city.budget.funding(ofPublicService: "education") == 60)
        #expect(CitySnapshot(of: back.city) == CitySnapshot(of: city))
    }

    @Test func removingAModClearsWhatItLeftAndNothingElse() throws {
        let city = try Self.reopened(Self.city(Self.withCampus())).city
        var taken: [CityCommand] = []
        city.onCommand = { taken.append($0) }
        let funds = city.treasury.funds
        #expect(city.perform(.removeMod("campus")) == .done && taken == [.removeMod("campus")])
        for y in 9...11 { for x in 9...11 { #expect(city.map[x, y] == TileState(.grass)) } }
        #expect(city.map[14, 10].use == .residential && city.map[14, 10].type == 0 && city.map[18, 10].use == .residential)
        #expect(city.ordinances.missing.isEmpty && city.ordinances.turnedDown.isEmpty && city.budget.publicServiceFunding.isEmpty)
        #expect(city.treasury.funds == funds && city.missingMods.isEmpty && city.perform(.removeMod("campus")) == .refused(.modNotMissing))
        #expect(city.perform(.undo) == .refused(.nothingToUndo))

        // Nothing of it is in the file, and the mod starts afresh.
        let parts = CitySnapshot(of: city).parts
        #expect(parts["usedMods"] == nil && parts["zoneTypes"] == nil && parts["buildings"] == nil)
        let back = try Self.reopened(city, Self.withCampus()).city
        #expect(!back.ordinances.isEnacted("curfew") && back.budget.funding(ofPublicService: "education") == 100 && back.definitions.mods.count == 1)
    }

    @Test func aModThatsInstalledCantBeRemoved() throws {
        let city = try Self.city(Self.withCampus())
        let before = CitySnapshot(of: city)
        #expect(city.perform(.removeMod("campus")) == .refused(.modNotMissing) && city.perform(.removeMod("?")) == .refused(.modNotMissing))
        #expect(CitySnapshot(of: city) == before)
    }

    @Test func nothingIsRemovedDuringADisaster() throws {
        let city = try Self.reopened(Self.city(Self.withCampus())).city
        city.hazards.ignite(10, 10)
        try #require(!city.disastersUnderWay.isEmpty)
        #expect(city.perform(.removeMod("campus")) == .refused(.disasterUnderWay) && city.missingMods.count == 1)
    }

    @Test func oneOfTwoMissingModsIsRemoved() throws {
        let both = try Self.installed([("campus", "Campus", Self.campus), ("huts", "Huts", Self.other)])
        let made = try Self.city(both)
        made.perform(.build(BuildStroke(.building, 30, 30, type: "hut")))
        let city = try Self.reopened(made).city
        #expect(city.missingMods.map(\.id) == ["campus", "huts"])
        city.perform(.removeMod("campus"))
        #expect(city.missingMods.map(\.id) == ["huts"] && city.map[30, 30].isBuildingCenter)
        // With the other back, it's only said to be there again.
        let back = try Self.reopened(city, Self.installed([("huts", "Huts", Self.other)]))
        #expect(back.notes == ["It was played with no mods, and opens with Huts, so it may play differently."] && back.city.missingMods.isEmpty)
    }

    // A city from before the box, or whose box an older version dropped things from.
    @Test func whatNoKnownModLeftCanBeRemovedToo() throws {
        let city = try Self.city(Self.withCampus())
        var parts = CitySnapshot(of: city).parts
        parts["usedMods"] = nil
        let old = try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: .base)
        #expect(old.notes == [
            "It was played with Campus, and opens with no mods, so it may play differently.",
            "A mod isn't installed",
        ])
        #expect(old.city.missingMods == [MissingMod(id: "?", name: nil, left: Self.left, zones: 1, buildings: 1)])
        #expect(old.city.perform(.removeMod("?")) == .done && old.city.missingMods.isEmpty)
        #expect(!old.city.map[10, 10].isBuildingCenter)
    }

    @Test func whatAModHasDroppedIsStillItsOwn() throws {
        let smaller = try Self.installed([("campus", "Campus", Self.other)])
        let opened = try Self.reopened(Self.city(Self.withCampus()), smaller)
        #expect(opened.notes == ["Campus no longer has everything this city uses"])
        #expect(opened.city.missingMods.isEmpty)
        #expect(try Self.reopened(opened.city).city.missingMods.map(\.id) == ["campus"])
    }

    @Test func aMissingModWithNothingLeftIsForgotten() throws {
        let city = try Self.city(Self.withCampus())
        city.perform(.setOrdinance("curfew", enacted: false))
        city.perform(.setPublicServiceFunding("education", 100))
        _ = city.ordinances.allow(Petition.dealID(of: "fair"))
        for x in [10, 14] { city.perform(.build(BuildStroke(.bulldoze, x, 10))) }
        let without = try Self.reopened(city)
        #expect(without.notes == ["It was played with Campus, and opens with no mods, so it may play differently."])
        #expect(CitySnapshot(of: without.city).parts["usedMods"] == nil)
    }

    /// A script's memory is all some mods leave.
    @Test func whatAScriptRemembersIsKeptUntilItsModIsRemoved() throws {
        let definitions = try Self.withCampus()
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, definitions: definitions)
        let checksum = city.checksum()
        city.remember("{\"integer\":7}", forScriptOf: "campus")
        #expect(city.checksum() == checksum && city.missingMods.isEmpty)

        let without = try Self.reopened(Self.reopened(city).city)
        #expect(without.notes == ["Campus isn't installed"])
        #expect(without.city.missingMods == [MissingMod(id: "campus", name: "Campus", left: ModAdditions(), zones: 0, buildings: 0, hasMemory: true)])
        #expect(try Self.reopened(without.city, definitions).city.scriptMemories == ["campus": "{\"integer\":7}"])
        #expect(without.city.perform(.removeMod("campus")) == .done && without.city.scriptMemories.isEmpty && without.city.missingMods.isEmpty)
        #expect(CitySnapshot(of: without.city).parts["usedMods"] == nil)
    }

    /// So is what it has asked, and a file can't hold a question that couldn't be asked.
    @Test func whatAScriptHasAskedIsKeptUntilItsModIsRemoved() throws {
        let definitions = try Self.withCampus()
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, definitions: definitions)
        let checksum = city.checksum()
        let sheet = ModSheet(title: "Quad?", text: "One line.\nAnother.", figures: [.init("Cost", "$100")], buttons: [.init("yes", "Yes"), .init("no", "No", isEnabled: false)])
        #expect(city.ask(ModQuestion(mod: "campus", id: "quad", sheet)) && !city.ask(ModQuestion(mod: "campus", id: "quad", ModSheet(title: "No answers"))))
        #expect(city.checksum() == checksum && city.modQuestions.map(\.sheet) == [sheet] && city.missingMods.isEmpty)

        let without = try Self.reopened(Self.reopened(city).city).city
        #expect(without.missingMods.map(\.id) == ["campus"] && without.missingMods.first?.hasMemory == true)
        #expect(try Self.reopened(without, definitions).city.modQuestions == city.modQuestions)
        #expect(without.perform(.removeMod("campus")) == .done && without.modQuestions.isEmpty && without.missingMods.isEmpty)

        let json = sheet.json.line()
        #expect(try ModSheet(JSON.parse(json)) == sheet)
        for (from, to) in [("Quad?", ""), ("\"yes\"", "\"no\""), ("$100", "a\\nb"), ("\"text\":\"Yes\"", "\"words\":\"Yes\"")] {
            #expect(json.contains(from))
            #expect(throws: FormatError.self) { try ModSheet(JSON.parse(json.replacing(from, with: to))) }
        }
    }

    /// One with nothing but a script is a mod a city keeps, and one that isn't text is left out whole.
    @Test func aModsScriptIsReadWithIt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("script-mods-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        func make(_ id: String, _ attributes: String = "", script: Data?) throws {
            let place = folder.appendingPathComponent(id)
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try "<mod version=\"1\" id=\"\(id)\" name=\"\(id.capitalized)\"\(attributes)/>".write(to: place.appendingPathComponent("mod.xml"), atomically: true, encoding: .utf8)
            try script?.write(to: place.appendingPathComponent("script.lua"))
        }
        try make("aid", script: Data("memory = 1".utf8))
        try make("broken", script: Data([0x1B, 0xFF, 0xFE]))
        try make("off", script: Data("memory = 2".utf8))
        try make("plain", script: nil)
        try make("strange", " requires=\"wings\"", script: Data())
        let loaded = SpecFolders.installedMods(folder, onto: .base, switches: ModSwitches(off: ["off"]))
        #expect(loaded.definitions.mods.map(\.id) == ["aid", "plain"] && loaded.definitions.mods.map(\.script) == ["memory = 1", nil])
        #expect(loaded.mods.map(\.hasScript) == [true, true, true, false, true] && loaded.mods.map { $0.state == .on } == [true, false, false, true, false])
        // Without scripts, it's there all the same, so no city takes it for missing.
        let quiet = SpecFolders.installedMods(folder, onto: .base, switches: ModSwitches(scripts: false, off: ["off"]))
        #expect(quiet.definitions.mods.map(\.id) == ["aid", "broken", "plain"] && quiet.definitions.mods.allSatisfy { $0.script == nil })
        #expect(quiet.mods.map(\.hasScript) == loaded.mods.map(\.hasScript))
        #expect(SpecFolders.skipped(loaded.mods) == [
            "The mod 'broken' was skipped: script.lua is not UTF-8 text.",
            "The mod 'strange' was skipped: mod.xml: line 1, <mod> requires: it needs wings, which this version of City Limits doesn't have.",
        ])
    }

    // MARK: A bigger mod's files and settings

    private static func withMods(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("bigger-mods-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try body(folder)
    }

    private static func write(_ text: String, _ path: String, in folder: URL) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    @Test func aScriptsOtherFilesComeWithIt() throws {
        try Self.withMods { folder in
            try Self.write("<mod version=\"1\" id=\"big\" name=\"Big\"/>", "big/mod.xml", in: folder)
            for (path, text) in [
                ("script.lua", "first"), ("launches.lua", "a"), ("people/milo.lua", "b"), ("people/script.lua", "c"),
                ("two words.lua", "d"), ("people/v1.5.lua", "e"), ("._launches.lua", "f"), ("notes.txt", "g"),
            ] { try Self.write(text, "big/" + path, in: folder) }
            func mod(_ switches: ModSwitches = ModSwitches()) -> AppliedMod? { SpecFolders.installedMods(folder, onto: .base, switches: switches).definitions.mods.first }
            #expect(mod()?.script == "first" && mod()?.scriptParts == ["launches": "a", "people.milo": "b", "people.script": "c"])
            #expect(mod(ModSwitches(scripts: false))?.scriptParts == [:])

            for index in 0..<SpecFolders.maxScriptParts { try Self.write("", "big/more/part\(index).lua", in: folder) }
            let loaded = SpecFolders.installedMods(folder, onto: .base)
            #expect(loaded.definitions.mods.isEmpty && SpecFolders.skipped(loaded.mods) == ["The mod 'big' was skipped: its script has more than 32 other files."])
        }
    }

    private static let settings = """
        <setting id="tweets" name="Milo's Tweets" default="on"><description>How he takes it.</description></setting>
        <setting id="pace" name="Launches" default="some"><option id="few" name="Every Few Years"/><option id="some" name="Every Year"/></setting>
        """

    @Test func aModsSettingsAreAsThePlayerPicked() throws {
        try Self.withMods { folder in
            try Self.write("<mod version=\"1\" id=\"big\" name=\"Big\">\(Self.settings)</mod>", "big/mod.xml", in: folder)
            func loaded(_ switches: ModSwitches) -> [String: String]? { SpecFolders.installedMods(folder, onto: .base, switches: switches).definitions.mods.first?.settings }
            try Self.write("", "big/script.lua", in: folder)
            let known = try #require(SpecFolders.installedMods(folder, onto: .base).mods.first?.info?.settings)
            #expect(known.map(\.description) == ["How he takes it.", nil])
            #expect(known.map(\.id) == ["tweets", "pace"] && known.map(\.isSwitch) == [true, false] && known[1].options.map(\.name) == ["Every Few Years", "Every Year"])

            var switches = ModSwitches()
            #expect(loaded(switches) == ["tweets": "on", "pace": "some"])
            switches.pick("off", for: known[0], in: "big")
            switches.pick("few", for: known[1], in: "big")
            switches.pick("lots", for: known[1], in: "big")
            #expect(loaded(switches) == ["tweets": "off", "pace": "few"])

            // They're kept, and Restore Defaults, which is about the game, leaves them.
            var kept = GameSettings()
            kept.mods = switches
            #expect(GameSettings.read(kept.text()).settings == kept && kept.withDefaults.mods.picks == switches.picks)

            // Only what differs from the mod's own is kept, and one from an older version of it is passed over.
            switches.pick("on", for: known[0], in: "big")
            switches.pick("some", for: known[1], in: "big")
            #expect(switches.picks.isEmpty)
            #expect(loaded(ModSwitches(picks: ["big": ["pace": "weekly", "gone": "on"]])) == ["tweets": "on", "pace": "some"])
        }
    }

    @Test func picksThatArentTextArePassedOver() {
        let (some, warning) = GameSettings.read(#"{"ModSettings": {"big": {"pace": "few"}, "odd": {"pace": 3}, "worse": 1}, "AutosaveSlots": 2}"#)
        #expect(some.mods.picks == ["big": ["pace": "few"]] && some.autosaveSlots == 2 && warning?.contains("'odd'") == true && warning?.contains("'worse'") == true)
        #expect(GameSettings.read(#"{"ModSettings": [1]}"#).warning?.contains("ModSettings") == true)
    }

    @Test(arguments: [
        (#"<setting id="a b" name="A" default="on"/>"#, "'a b' needs to be"),
        (#"<setting id="a" name="" default="on"/>"#, "name"),
        (#"<setting id="a" name="A name that is far too long to fit on a line" default="on"/>"#, "needs 1 to 32 characters"),
        (#"<setting id="a" name="A"/>"#, "default"),
        (#"<setting id="a" name="A" default="yes"/>"#, "'yes' isn't on or off"),
        (#"<setting id="a" name="A" default="b"><option id="b" name="B"/></setting>"#, "has 1 options"),
        (#"<setting id="a" name="A" default="d"><option id="b" name="B"/><option id="c" name="C"/></setting>"#, "'d' isn't one of its options"),
        (#"<setting id="a" name="A" default="b"><option id="b" name="B"/><option id="b" name="C"/></setting>"#, "'b' is there twice"),
        (#"<setting id="a" name="A" default="on"><option id="on" name="B"/><option id="c" name="C"/></setting>"#, "'on' is a switch's"),
        (#"<setting id="a" name="A" default="on"/><setting id="a" name="B" default="on"/>"#, "'a' is there twice"),
        ("<setting id=\"a\" name=\"A\" default=\"on\"><description>\(String(repeating: "x", count: 121))</description></setting>", "needs 1 to 120 characters"),
        ((0...8).map { "<setting id=\"a\($0)\" name=\"A\" default=\"on\"/>" }.joined(), "a mod can have 8 settings"),
    ])
    func aSettingWrittenWrongSkipsTheMod(settings: String, reason: String) {
        do {
            _ = try ModManifest.read(xml: "<mod version=\"1\" id=\"big\" name=\"Big\">\(settings)</mod>", folder: "big")
            Issue.record("it was read")
        } catch { #expect("\(error)".contains(reason), "\(error)") }
    }

    @Test func rulesCarryAScriptsOtherFilesAndSettings() throws {
        var definitions = CityDefinitions.base
        definitions.mods = [AppliedMod(id: "big", name: "Big", script: "first", scriptParts: ["people.milo": "b", "launches": "a"], settings: ["pace": "few", "tweets": "off"])]
        // Scripts go by their hash, and these by a made-up one.
        var kept: [String: String] = [:]
        let rules = definitions.rules(art: { _ in nil }) { source in
            let name = String(repeating: "\(kept.count)", count: 64) + ".lua"
            kept[name] = source
            return name
        }
        func read(_ rules: String, without gone: String? = nil) throws -> AppliedMod? {
            try CityDefinitions(rules: rules, art: URL(fileURLWithPath: "/art")) { kept[$0] == gone ? nil : kept[$0] }.mods.first
        }
        #expect(try read(rules) == definitions.mods[0])
        // Without one of its files it would only fail, so it plays without any.
        let partial = try #require(try read(rules, without: "b"))
        #expect(partial.script == nil && partial.scriptParts.isEmpty && partial.settings == definitions.mods[0].settings)
        for (from, to) in [("people.milo", "../milo"), ("people.milo", "launches"), ("name=\"launches\" ", "")] {
            #expect(rules.contains(from))
            #expect(throws: FormatError.self) { try read(rules.replacing(from, with: to)) }
        }
    }

    @Test func whoAsksIsKeptWithTheQuestion() throws {
        let city = try Self.city(Self.withCampus())
        let sheet = ModSheet(title: "Quad?", from: "draxon", buttons: [.init("yes", "Yes")])
        #expect(city.ask(ModQuestion(mod: "campus", id: "quad", sheet)))
        #expect(try Self.reopened(city).city.modQuestions.map(\.sheet) == [sheet])
        #expect(try ModSheet(JSON.parse(sheet.json.line())) == sheet)
        // It's an id, and a line from before it reads as from nobody.
        #expect(ModSheet(title: "Quad?", from: "../draxon").problem != nil)
        #expect(!ModSheet(title: "Quad?").json.line().contains("from"))
    }

    @Test func aRegionsRulesSayWhatEachModAdds() throws {
        let definitions = try Self.withCampus()
        #expect(try CityDefinitions(rules: definitions.rules { _ in nil }, art: URL(fileURLWithPath: "/art")).mods == definitions.mods)
    }

    // A region's log, and a city in one, are compared with those of versions that don't know the box.
    @Test func theModsUsedAreNoPartOfTheChecksum() throws {
        let city = try Self.city(Self.withCampus())
        let before = CitySnapshot(of: city).checksum
        city.keptMods = [CityMod(id: "gone", name: "Gone", added: ModAdditions(buildings: ["school"]))]
        #expect(CitySnapshot(of: city).checksum == before)
    }

    @Test(arguments: [
        (["id": "Bad Id"], "usedMods.mods[0].id: 'Bad Id' can't name a mod, or is there twice."),
        (["name": " "], "usedMods.mods[0].name: needs 1 to \(SpecFormat.maxNameLength) characters."),
    ])
    func badModsInASaveAreRefused(changes: [String: String], message: String) throws {
        let city = try Self.city(Self.withCampus())
        var parts = CitySnapshot(of: city).parts
        guard case .array(let mods)? = parts["usedMods"]?.field("mods"), var mod = mods.first else { throw FormatError("no mods") }
        for (key, value) in changes { mod = mod.with(key, .string(value)) }
        parts["usedMods"] = .object([("mods", .array([mod]))])
        #expect(throws: FormatError(message)) { try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: .base) }
        parts["usedMods"] = .object([("mods", .array([mods[0], mods[0]]))])
        #expect(throws: FormatError.self) { try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: .base) }
    }
}
