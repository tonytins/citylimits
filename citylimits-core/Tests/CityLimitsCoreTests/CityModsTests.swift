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
            "The mod 'strange' was skipped: mod.xml: line 1, <mod> requires: it needs wings, which this version of CityLimits doesn't have.",
        ])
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
