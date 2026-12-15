import Foundation
import Testing

@testable import CityLimitsCore

/// Files the tests read: some written by the C# build (legacy/csharp), to check the two read the
/// same formats.
enum Fixtures {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    /// A new, empty folder for a test to write in, removed when `body` returns.
    static func withTemporaryFolder<T>(_ body: (URL) throws -> T) rethrows -> T {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-tests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder)
    }
}

struct DefinitionTests {
    @Test func theBaseGamesFilesReadBackAsTheBaseGame() throws {
        #expect(try CityDefinitions.base.applying(CityDefinitions.base.specFiles()) == .base)
    }

    @Test func theCSharpBuildsBaseFilesReadAsTheBaseGame() {
        let (definitions, problem) = SpecFolders.loadBase(Fixtures.url("common-0.5"))
        #expect(problem == nil)
        #expect(definitions == .base)
    }

    @Test func aModChangesOnlyWhatItLists() throws {
        let zones = SpecFile("zones.json", """
            { "format": "2.2", "zones": [ { "id": "commercial", "name": "Market", "price": 40 }, { "id": "residential", "houses": 4 } ] }
            """)
        let changed = try CityDefinitions.base.applying([zones])
        #expect(changed.zone(.commercial).name == "Market")
        #expect(changed.zone(.commercial).price == 40)
        #expect(changed.zone(.residential).houses == 4)
        #expect(changed.zone(.residential).price == 100)
        #expect(changed.plant(.coalPowerPlant) == CityDefinitions.base.plant(.coalPowerPlant))
    }

    @Test func aLaterFileWins() throws {
        let first = SpecFile("a/power.json", #"{ "format": "2.0", "plants": [ { "id": "coal", "capacity": 900 } ] }"#)
        let second = SpecFile("b/power.json", #"{ "format": "2.2", "plants": [ { "id": "coal", "capacity": 1200, "price": 10 } ] }"#)
        let changed = try CityDefinitions.base.applying([first, second])
        #expect(changed.plant(.coalPowerPlant).capacity == 1200)
        #expect(changed.plant(.coalPowerPlant).price == 10)
    }

    @Test func everyKindOfFileApplies() throws {
        let changed = try CityDefinitions.base.applying([
            SpecFile("services.json", #"{ "format": "2.2", "services": [ { "id": "fire", "strength": 150, "reach": 2 } ] }"#),
            SpecFile("facilities.json", #"{ "format": "2.2", "facilities": [ { "id": "airport", "pollution": 40, "influences": [ { "effect": "crime", "strength": 10, "reach": 1 } ] } ] }"#),
            SpecFile("infrastructure.json", #"{ "format": "2.2", "infrastructure": [ { "id": "road", "carriesPower": false }, { "id": "bridge", "price": 70 } ] }"#),
            SpecFile("economy.json", #"{ "format": "2.2", "startingFunds": 50000, "taxRate": 6 }"#),
            SpecFile("ordinances.json", #"{ "format": "2.2", "ordinances": [ { "id": "salesTax", "effects": [] } ] }"#),
        ])
        #expect(changed.service(.fireStation).strength == 150)
        #expect(changed.facility(.airport).influences == [InfluenceSpec(effect: .crime, strength: 10, reach: 1)])
        #expect(!changed.infrastructure.roadCarriesPower)
        #expect(changed.infrastructure.bridge == 70)
        #expect(changed.economy == EconomySpec(startingFunds: 50000, taxRate: 6))
        #expect(changed.ordinance("salesTax")?.effects.isEmpty == true)
    }

    @Test(arguments: [
        (#"{ "format": "2.2", "zones": [ { "id": "commercial", "price": -5 } ] }"#,
         "zones.json: zones[0].price: needs a number from 0 to 1000000, not -5."),
        (#"{ "format": "2.2", "zones": [ { "id": "commercial", "cost": 5 } ] }"#,
         "zones.json: zones[0].cost: is not a field definitions have."),
        (#"{ "format": "2.2", "zones": [ { "id": "farm" } ] }"#,
         "zones.json: zones[0].id: 'farm' is not one of residential, commercial, industrial."),
        (#"{ "format": "2.2", "zones": [ { "id": "commercial" }, { "id": "commercial" } ] }"#,
         "zones.json: zones[1].id: 'commercial' is defined twice."),
        (#"{ "format": "2.2", "zones": [ { "id": "commercial", "valueClasses": 2 } ] }"#,
         "zones.json: zones[0].valueClasses: a mod can't change it, because each class needs its own drawings."),
        (#"{ "format": "2.2", "zones": [ { "id": "commercial", "populations": [1, 2] } ] }"#,
         "zones.json: zones[0].populations: needs 5 levels, one for each building drawing, not 2."),
        (#"{ "format": "3.0", "zones": [] }"#,
         "zones.json: format: this is format 3.0; this version of CityLimits reads up to 2.2."),
        (#"{ "format": "1.0", "zones": [] }"#,
         "zones.json: format: this is format 1.0; this version of CityLimits reads 2.x."),
        (#"{ "zones": [] }"#, "zones.json: format: is required."),
        (#"{ "format": "2.2", "zones": [ "#, "zones.json: the file is not valid JSON at line 1, column 31: it ends too soon."),
    ])
    func aBadFileIsRefusedSayingWhere(text: String, message: String) {
        #expect(throws: FormatError(message)) { try CityDefinitions.base.applying([SpecFile("zones.json", text)]) }
    }

    @Test func olderFilesAreFor0Point4() {
        #expect(throws: FormatError("plants.json: isn't a spec file; spec files are \(SpecFormat.fileNames.joined(separator: ", ")).")) {
            try CityDefinitions.base.applying([SpecFile("plants.json", #"{ "format": "2.2", "plants": [] }"#)])
        }
        #expect(throws: FormatError("infrastructure.json: infrastructure[0].carriesPower: is from format 2.1; this file is 2.0.")) {
            try CityDefinitions.base.applying([SpecFile("infrastructure.json", #"{ "format": "2.0", "infrastructure": [ { "id": "road", "carriesPower": false } ] }"#)])
        }
    }

    @Test func modsLoadFromAFolderInIdOrderAndABadOneIsSkippedWhole() throws {
        try Fixtures.withTemporaryFolder { folder in
            func mod(_ id: String, manifestId: String? = nil, _ files: [String: String]) throws {
                let directory = folder.appendingPathComponent(id)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try #"{ "format": "2.2", "id": "\#(manifestId ?? id)", "name": "Mod \#(id)", "version": "1.0" }"#
                    .write(to: directory.appendingPathComponent("mod.json"), atomically: true, encoding: .utf8)
                for (path, text) in files {
                    let file = directory.appendingPathComponent(path)
                    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try text.write(to: file, atomically: true, encoding: .utf8)
                }
            }
            try mod("b-later", ["deep/er/zones.json": #"{ "format": "2.2", "zones": [ { "id": "commercial", "price": 60 } ] }"#])
            try mod("a-first", ["zones.json": #"{ "format": "2.2", "zones": [ { "id": "commercial", "price": 40, "name": "Market" } ] }"#])
            try mod("c-broken", ["zones.json": #"{ "format": "2.2", "zones": [ { "id": "commercial", "price": 1 } ] }"#,
                                 "power.json": #"{ "format": "2.2", "plants": [ { "id": "coal", "capacity": 0 } ] }"#])
            try mod("d-misnamed", manifestId: "other", [:])

            let (definitions, problems) = SpecFolders.loadMods(folder, onto: .base)
            #expect(definitions.zone(.commercial).price == 60)
            #expect(definitions.zone(.commercial).name == "Market")
            #expect(definitions.mods.map(\.id) == ["a-first", "b-later"])
            #expect(problems == [
                "The mod 'c-broken' was skipped: power.json: plants[0].capacity: needs a number from 1 to 1000000, not 0.",
                "The mod 'd-misnamed' was skipped: mod.json: id: 'other' must be the mod's folder name, 'd-misnamed', in lowercase letters, digits, and single hyphens.",
            ])
        }
    }

    // MARK: XML

    private static func xml(_ entries: String, root: String = #"version="1""#) -> SpecFile {
        SpecFile("any-name.xml", "<definitions \(root)>\n\(entries)\n</definitions>")
    }

    @Test func xmlChangesOnlyWhatItLists() throws {
        let changed = try CityDefinitions.base.applying([Self.xml("""
            <!-- Comments are welcome. -->
            <zone id="commercial" name="Market &amp; hall" price="40"/>
            <zone id="residential" trips="industrial" populations="1 2 3 4"/>
            <plant id="coal" capacity="900"/>
            <service id="fire" strength="150" reach="2"/>
            <facility id="airport" pollution="40"><influences><influence effect="crime" strength="10" reach="1"/></influences></facility>
            <facility id="stadium"><influences/></facility>
            <infrastructure id="road" carriesPower="false"/>
            <ordinance id="salesTax" money="-3"><effects><effect on="crime" amount="-5"/></effects></ordinance>
            <economy startingFunds="50000"/>
            """)])
        #expect(changed.zone(.commercial).name == "Market & hall" && changed.zone(.commercial).price == 40)
        #expect(changed.zone(.residential).tripsTo == [.industrial] && changed.zone(.residential).populations == [1, 2, 3, 4])
        #expect(changed.zone(.residential).price == 100)
        #expect(changed.plant(.coalPowerPlant).capacity == 900)
        #expect(changed.service(.fireStation).reach == 2)
        #expect(changed.facility(.airport).influences == [InfluenceSpec(effect: .crime, strength: 10, reach: 1)])
        #expect(changed.facility(.stadium).influences.isEmpty)
        #expect(!changed.infrastructure.roadCarriesPower && changed.infrastructure.road == 10)
        #expect(changed.ordinance("salesTax")?.effects == [.crime: -5])
        #expect(changed.economy == EconomySpec(startingFunds: 50000, taxRate: 7))
    }

    @Test func whatAReaderDoesntKnowIsIgnoredAndNoted() throws {
        let ignored = IgnoredParts()
        var root = try XMLFields.root(XMLTag.parse("""
            <definitions version="1" xmlns:x="urn:x" x:colour="red" requires="">
              <zone id="commercial" price="40" prise="50"><music file="a.ogg"/></zone>
              <monorail id="loop"/>
            </definitions>
            """), "definitions", ignored: ignored)
        var definitions = CityDefinitions.base
        try definitions.apply(&root, folder: nil)
        #expect(definitions.zone(.commercial).price == 40)
        #expect(ignored.lines == [
            "line 2, <zone>: 'prise' isn't something this version knows, so it's ignored.",
            "line 2: <music> isn't something this version knows here, so it's ignored.",
            "line 3: <monorail> isn't something this version knows here, so it's ignored.",
        ])
    }

    @Test(arguments: [
        (#"<zone id="commercial" price="-5"/>"#, "line 2, <zone> price: needs a number from 0 to 1000000, not -5."),
        (#"<zone id="commercial" price="cheap"/>"#, "line 2, <zone> price: needs a whole number, not 'cheap'."),
        (#"<zone price="5"/>"#, "line 2, <zone> id: is required."),
        ("<zone id=\"commercial\"/>\n<zone id=\"commercial\"/>", "line 3, <zone> id: 'commercial' is defined twice."),
        (#"<infrastructure id="road" carriesPower="yes"/>"#, "line 2, <infrastructure> carriesPower: needs true or false, not 'yes'."),
        ("<economy taxRate=\"5\"/>\n<economy taxRate=\"6\"/>", "line 3, <economy>: is given twice."),
        (#"<zoneType id="Grand Hotel" on="commercial" name="Hotel"/>"#, "line 2, <zoneType> id: 'Grand Hotel' needs to be lowercase letters, digits, and single hyphens."),
        (#"<zoneType id="commercial" on="commercial" name="Hotel"/>"#, "line 2, <zoneType> id: 'commercial' is a core zone, which <zone> changes."),
        (#"<zoneType id="hotel" on="tourism" name="Hotel"/>"#, "line 2, <zoneType> on: 'tourism' is not one of residential, commercial, industrial."),
        (#"<zoneType id="hotel" on="commercial"/>"#, "line 2, <zoneType> name: is required."),
        (#"<zoneType id="hotel" on="commercial" name="Hotel" houses="3"/>"#, "line 2, <zoneType> houses: only a residential zone grows single houses."),
        (#"<zoneType id="hotel" on="commercial" name="Hotel"><art icon="a.png"/></zoneType>"#, "line 2, <art> icon: only definitions read from a file can name art."),
    ])
    func badXMLIsRefusedSayingWhere(entries: String, message: String) {
        #expect(throws: FormatError("any-name.xml: \(message)")) { try CityDefinitions.base.applying([Self.xml(entries)]) }
    }

    @Test(arguments: [
        ("<definitions version=\"1\">\n<zone id=\"commercial\">\n</definitions>", "the file is not valid XML at line 3"),
        ("", "the file is not valid XML at line 1"),
        ("<!DOCTYPE definitions [<!ENTITY a \"b\">]><definitions version=\"1\"/>", "the file has a DOCTYPE, which CityLimits doesn't read: take it out."),
        ("<?xml version=\"1.0\" encoding=\"UTF-16\"?><definitions version=\"1\"/>", "the file needs to be UTF-8, and say so or leave its encoding out."),
        ("<mod version=\"1\"/>", "needs to be a <definitions> file, not a <mod> one."),
        ("<definitions/>", "line 1, <definitions> version: is required."),
        ("<definitions version=\"2\"/>", "line 1, <definitions> version: this is version 2; this version of CityLimits reads 1."),
        ("<definitions version=\"1\" requires=\"monorails\"/>", "line 1, <definitions> requires: it needs monorails, which this version of CityLimits doesn't have."),
        (String(repeating: "<a>", count: 100), "line 1: nests more than 32 deep."),
    ])
    func aDocumentThatCantBeReadIsRefused(text: String, message: String) {
        do {
            _ = try CityDefinitions.base.applying([SpecFile("a.xml", text)])
            Issue.record("'\(text.prefix(40))' was read")
        } catch {
            #expect(error.message.hasPrefix("a.xml: " + message), "\(error.message)")
        }
    }

    @Test func xmlWritesBackWhatItReads() throws {
        let tag = XMLTag("a", [("b", "1 < 2 & \"3\"\n4"), ("gone", nil)], children: [XMLTag("c", text: "Two lines\n\nand > one"), XMLTag("d")])
        #expect(try XMLTag.parse(tag.document()) == tag)
        #expect(try XMLTag.parse("<a>one\n   two\n \n three</a>").text == "one two\n\nthree")
    }

    @Test func aModInXMLAddsZoneTypesWithArtOfItsOwn() throws {
        try Fixtures.withTemporaryFolder { folder in
            func write(_ path: String, _ text: String) throws {
                let file = folder.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: file, atomically: true, encoding: .utf8)
            }
            try write("tourism/mod.xml", #"<mod version="1" id="tourism" name="Tourism"><description>Hotels.</description></mod>"#)
            try write("tourism/zones/hotels.xml", """
                <definitions version="1">
                  <zoneType id="hotel" on="commercial" name="Hotel" price="150">
                    <art drawings="art/hotel.png" icon="art/icon.png"/>
                  </zoneType>
                  <zone id="commercial" populations="2 4 6 8 10"/>
                </definitions>
                """)
            // A mod.xml is read before a mod.json, whose files are for older versions.
            try write("tourism/mod.json", "not JSON")
            try write("tourism/zones.json", "not JSON")
            try write("tourism/._hidden.xml", "not XML")
            let one = SpecFolders.loadMods(folder, onto: .base)
            #expect(one.problems == [])
            #expect(one.definitions.mods == [AppliedMod(id: "tourism", name: "Tourism", version: nil)])
            let hotel = try #require(one.definitions.zoneTypes["hotel"])
            #expect(hotel.use == .commercial && hotel.price == 150 && hotel.populations == [2, 4, 6, 8, 10])
            #expect(hotel.drawings?.hasSuffix("/tourism/art/hotel.png") == true && hotel.selectedIcon == nil)

            // A later mod's zone type takes the place of one with its id, whole.
            try write("winter/mod.xml", #"<mod version="1" id="winter" name="Winter"/>"#)
            try write("winter/a.xml", #"<definitions version="1"><zoneType id="hotel" on="commercial" name="Ski lodge"/></definitions>"#)
            let two = SpecFolders.loadMods(folder, onto: .base).definitions
            #expect(two.zoneTypes.count == 1 && two.zoneTypes["hotel"]?.name == "Ski lodge")
            #expect(two.zoneTypes["hotel"]?.price == 100 && two.zoneTypes["hotel"]?.drawings == nil)

            for path in ["../tourism/art/hotel.png", "/etc/passwd", "art/../../x.png", ""] {
                try write("winter/a.xml", "<definitions version=\"1\"><zoneType id=\"hotel\" on=\"commercial\" name=\"Lodge\"><art drawings=\"\(path)\"/></zoneType></definitions>")
                let bad = SpecFolders.loadMods(folder, onto: .base)
                #expect(bad.problems == ["The mod 'winter' was skipped: a.xml: line 1, <art> drawings: '\(path)' needs to be a file in the same folder, or in a folder within it."])
                #expect(bad.definitions.zoneTypes["hotel"]?.name == "Hotel")
            }
        }
    }

    @Test func theBaseFilesAreWrittenOnceABuild() throws {
        try Fixtures.withTemporaryFolder { folder in
            let common = folder.appendingPathComponent("common")
            // A version before left JSON there, which would only repeat what the XML says.
            try FileManager.default.createDirectory(at: common, withIntermediateDirectories: true)
            try #"{ "format": "2.2", "zones": [] }"#.write(to: common.appendingPathComponent("zones.json"), atomically: true, encoding: .utf8)
            #expect(try SpecFolders.refreshBase(common, build: "0.6.100"))
            #expect(!FileManager.default.fileExists(atPath: common.appendingPathComponent("zones.json").path))
            #expect(try !SpecFolders.refreshBase(common, build: "0.6.100"))
            #expect(SpecFolders.loadBase(common).definitions == .base)
            try #"<definitions version="1"><zone id="industrial" price="cheap"/></definitions>"#
                .write(to: common.appendingPathComponent("zones.xml"), atomically: true, encoding: .utf8)
            let (definitions, problem) = SpecFolders.loadBase(common)
            #expect(definitions == .base)
            #expect(problem?.hasSuffix("zones.xml: line 1, <zone> price: needs a whole number, not 'cheap'.") == true)
        }
    }

    @Test(arguments: [("cheap-commerce", true), ("a", true), ("Cheap", false), ("double--hyphen", false), ("-lead", false), ("", false)])
    func idsAreLowercaseWordsJoinedByHyphens(id: String, valid: Bool) {
        #expect(SpecFormat.isValidId(id) == valid)
    }
}

struct JSONTests {
    @Test func textRoundTrips() throws {
        let value = JSON.object([
            ("name", .string("Quote \" and \\ and \n and é")), ("numbers", .array([.int(1), .int(-2)])),
            ("nested", .object([("ok", .bool(true)), ("nothing", .null)])), ("empty", .array([])),
        ])
        #expect(try JSON.parse(value.text()) == value)
        #expect(value.text().contains("[ 1, -2 ]"))
    }

    @Test func badTextIsRefused() {
        #expect(throws: FormatError.self) { try JSON.parse(#"{ "a": 1, "a": 2 }"#) }
        #expect(throws: FormatError.self) { try JSON.parse("[1, 2,]") }
        #expect(throws: FormatError.self) { try JSON.parse("1 2") }
        #expect(throws: FormatError.self) { try JSON.parse(String(repeating: "[", count: 100) + String(repeating: "]", count: 100)) }
        #expect(throws: FormatError("n: needs a whole number.")) {
            var fields = try JSONFields(JSON.parse(#"{ "n": 99999999999999999999 }"#), at: "")
            _ = try fields.int("n")
        }
    }
}
