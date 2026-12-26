import Foundation
import Testing

@testable import CityLimitsCore

/// Files the tests read, such as what the C# build (legacy/csharp) reported of each scenario.
enum Fixtures {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    /// Bridgeport, a Micropolis city Tony Bark built, which is kept with the files package's tests.
    static let bridgeport = folder
        .appendingPathComponent("../../../../citylimits-files/Tests/CityLimitsFilesTests/Fixtures/Bridgeport.cty").standardized

    /// Opens a copy of a city in which one of its parts, by its box's name, says something else.
    static func open(
        _ city: CitySimulation, with part: String, as value: JSON, definitions: CityDefinitions = .base
    ) throws(FormatError) -> LoadedCity {
        try open(city, parts: CitySnapshot(of: city).parts.merging([part: value]) { $1 }, definitions)
    }

    /// The same with one field of the neighbours' part changed.
    static func open(_ city: CitySimulation, withNeighbours field: String, as value: JSON) throws(FormatError) -> LoadedCity {
        var parts = CitySnapshot(of: city).parts
        parts["neighbours"] = parts["neighbours"]?.with(field, value)
        return try open(city, parts: parts, .base)
    }

    private static func open(_ city: CitySimulation, parts: [String: JSON], _ definitions: CityDefinitions) throws(FormatError) -> LoadedCity {
        try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: definitions)
    }

    /// A finished file as 0.7 would have started it: with no spare bytes before its first box.
    static func early(_ bytes: [UInt8]) -> [UInt8] { Array(bytes[..<27_131] + bytes[27_136...]) }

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

    @Test func aModChangesOnlyWhatItLists() throws {
        let zones = SpecFile("zones.xml", #"<definitions version="1"><zone id="commercial" name="Market" price="40"/><zone id="residential" houses="4"/></definitions>"#)
        let changed = try CityDefinitions.base.applying([zones])
        #expect(changed.zone(.commercial).name == "Market")
        #expect(changed.zone(.commercial).price == 40)
        #expect(changed.zone(.residential).houses == 4)
        #expect(changed.zone(.residential).price == 100)
        #expect(changed.plant(.coalPowerPlant) == CityDefinitions.base.plant(.coalPowerPlant))
    }

    @Test func aLaterFileWins() throws {
        let first = SpecFile("a/power.xml", #"<definitions version="1"><plant id="coal" capacity="900"/></definitions>"#)
        let second = SpecFile("b/power.xml", #"<definitions version="1"><plant id="coal" capacity="1200" price="10"/></definitions>"#)
        let changed = try CityDefinitions.base.applying([first, second])
        #expect(changed.plant(.coalPowerPlant).capacity == 1200)
        #expect(changed.plant(.coalPowerPlant).price == 10)
    }

    @Test func everyKindOfFileApplies() throws {
        let changed = try CityDefinitions.base.applying([
            SpecFile("services.xml", #"<definitions version="1"><service id="fire" strength="150" reach="2"/></definitions>"#),
            SpecFile("facilities.xml", #"<definitions version="1"><facility id="airport" pollution="40"><influences><influence effect="crime" strength="10" reach="1"/></influences></facility></definitions>"#),
            SpecFile("infrastructure.xml", #"<definitions version="1"><infrastructure id="road" carriesPower="false"/><infrastructure id="bridge" price="70"/></definitions>"#),
            SpecFile("economy.xml", #"<definitions version="1"><economy startingFunds="50000" taxRate="6"/></definitions>"#),
            SpecFile("ordinances.xml", #"<definitions version="1"><ordinance id="salesTax"><effects/></ordinance></definitions>"#),
        ])
        #expect(changed.service(.fireStation).strength == 150)
        #expect(changed.facility(.airport).influences == [InfluenceSpec(effect: .crime, strength: 10, reach: 1)])
        #expect(!changed.infrastructure.roadCarriesPower)
        #expect(changed.infrastructure.bridge == 70)
        #expect(changed.economy == EconomySpec(startingFunds: 50000, taxRate: 6, taxCut: CityDefinitions.base.economy.taxCut, lenders: CityDefinitions.base.economy.lenders))
        #expect(changed.ordinance("salesTax")?.effects.isEmpty == true)
    }

    @Test(arguments: [
        (#"<zone id="commercial" price="-5"/>"#, "zones.xml: line 1, <zone> price: needs a number from 0 to 1000000, not -5."),
        (#"<zone id="farm"/>"#, "zones.xml: line 1, <zone> id: 'farm' is not one of residential, commercial, industrial."),
        (#"<zone id="commercial"/><zone id="commercial"/>"#, "zones.xml: line 1, <zone> id: 'commercial' is defined twice."),
        (#"<zone id="commercial" valueClasses="2"/>"#,
         "zones.xml: line 1, <zone> valueClasses: a mod can't change it, because each class needs its own drawings."),
        (#"<zone id="commercial" populations="1 2"/>"#,
         "zones.xml: line 1, <zone> populations: needs 5 levels, one for each building drawing, not 2."),
    ])
    func aBadFileIsRefusedSayingWhere(entry: String, message: String) {
        #expect(throws: FormatError(message)) {
            try CityDefinitions.base.applying([SpecFile("zones.xml", "<definitions version=\"1\">\(entry)</definitions>")])
        }
    }

    @Test func modsLoadFromAFolderInIdOrderAndABadOneIsSkippedWhole() throws {
        try Fixtures.withTemporaryFolder { folder in
            func mod(_ id: String, manifestId: String? = nil, _ files: [String: String]) throws {
                let directory = folder.appendingPathComponent(id)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try #"<mod version="1" id="\#(manifestId ?? id)" name="Mod \#(id)"/>"#
                    .write(to: directory.appendingPathComponent("mod.xml"), atomically: true, encoding: .utf8)
                for (path, text) in files {
                    let file = directory.appendingPathComponent(path)
                    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try text.write(to: file, atomically: true, encoding: .utf8)
                }
            }
            try mod("b-later", ["deep/er/zones.xml": #"<definitions version="1"><zone id="commercial" price="60"/></definitions>"#])
            try mod("a-first", ["zones.xml": #"<definitions version="1"><zone id="commercial" price="40" name="Market"/></definitions>"#])
            try mod("c-broken", ["zones.xml": #"<definitions version="1"><zone id="commercial" price="1"/></definitions>"#,
                                 "power.xml": #"<definitions version="1"><plant id="coal" capacity="0"/></definitions>"#])
            try mod("d-misnamed", manifestId: "other", [:])
            for (folderName, file) in [("e-json", "mod.json"), ("f-empty", "readme.txt")] {
                let directory = folder.appendingPathComponent(folderName)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try Data("{}".utf8).write(to: directory.appendingPathComponent(file))
            }

            let (definitions, problems) = SpecFolders.loadMods(folder, onto: .base)
            #expect(definitions.zone(.commercial).price == 60)
            #expect(definitions.zone(.commercial).name == "Market")
            #expect(definitions.mods.map(\.id) == ["a-first", "b-later"])
            #expect(problems == [
                "The mod 'c-broken' was skipped: power.xml: line 1, <plant> capacity: needs a number from 1 to 1000000, not 0.",
                "The mod 'd-misnamed' was skipped: mod.xml: line 1, <mod> id: 'other' must be the mod's folder name, 'd-misnamed', in lowercase letters, digits, and single hyphens.",
                "The mod 'e-json' was skipped: it's a JSON mod from 0.5, which CityLimits doesn't read any more. A mod is XML now, with a mod.xml.",
                "The mod 'f-empty' was skipped: it has no mod.xml.",
            ])
        }
    }

    // Nights words an ordinance Bylaws adds, so it can't go on without it.
    @Test func aModSwitchedOffIsLeftOut() throws {
        try Fixtures.withTemporaryFolder { root in
            let folders = GameFolders.beside(root)
            let examples = ZoneTypeTests.modding.appendingPathComponent("examples")
            try FileManager.default.createDirectory(at: folders.modsFolder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: examples.appendingPathComponent("bylaws"), to: folders.modsFolder.appendingPathComponent("bylaws"))
            for (path, text) in [
                ("nights/mod.xml", #"<mod version="1" id="nights" name="Nights" author="Ann"/>"#),
                ("nights/english.dir/_1_ordinances.cst", "1.nightMarket.name ^Moonlight market^"), ("odd/readme.txt", ""),
            ] {
                let file = folders.modsFolder.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: file, atomically: true, encoding: .utf8)
            }
            func states(off: Set<String>) -> [String: InstalledMod.State] {
                let (mods, problems) = folders.installedMods(build: "test", switches: ModSwitches(off: off))
                #expect(problems.isEmpty && mods.map(\.folder) == ["bylaws", "nights", "odd"])
                return Dictionary(uniqueKeysWithValues: mods.map { ($0.folder, $0.state) })
            }
            let unread = InstalledMod.State.skipped("it has no mod.xml.")
            #expect(states(off: []) == ["bylaws": .on, "nights": .on, "odd": unread])
            #expect(states(off: ["nights", "odd"]) == ["bylaws": .on, "nights": .off, "odd": .off])
            let alone = states(off: ["bylaws"])
            #expect(alone["bylaws"] == .off && alone["odd"] == unread)
            guard case .skipped(let problem)? = alone["nights"] else { Issue.record("Nights still plays"); return }
            #expect(problem.contains("nightMarket"))
            #expect(folders.installedMods(build: "test", switches: ModSwitches(off: ["nights"])).mods[1].info?.author == "Ann")

            // With nothing said, it's what the settings file has, as a run with no window uses.
            var settings = GameSettings()
            settings.mods.off = ["bylaws", "nights"]
            try settings.save(to: folders.settingsFile)
            #expect(folders.installed(build: "test").definitions.mods.isEmpty)
            #expect(folders.installed(build: "test", switches: ModSwitches(off: ["nights"])).definitions.mods.map(\.id) == ["bylaws"])
            // With all of them off, each keeps its own switch, and one that's broken isn't looked at.
            settings.mods = ModSwitches(mods: false, off: ["nights"])
            try settings.save(to: folders.settingsFile)
            #expect(folders.installed(build: "test").definitions.mods.isEmpty)
            #expect(folders.installedMods(build: "test", switches: settings.mods).mods.allSatisfy { $0.state == .off })
            #expect(GameSettings.load(folders.settingsFile).settings.mods.off == ["nights"])
            // A folder named outright is used whole.
            #expect(folders.installed(build: "test", mods: folders.modsFolder).definitions.mods.map(\.id) == ["bylaws", "nights"])
        }
    }

    @Test func aModsTableWordsItsOrdinancesOverItsXML() throws {
        try Fixtures.withTemporaryFolder { folder in
            func mod(_ id: String, _ words: String) throws {
                let directory = folder.appendingPathComponent(id)
                try FileManager.default.createDirectory(at: directory.appendingPathComponent("english.dir"), withIntermediateDirectories: true)
                for (path, text) in [
                    ("mod.xml", #"<mod version="1" id="\#(id)" name="Mod"/>"#), ("english.dir/_1_ordinances.cst", words),
                    ("rules.xml", """
                        <definitions version="1">
                          <ordinance id="curfew" name="Curfew" category="safety">
                            <petition when="crime" above="80">Night Owls Grounded</petition>
                            <description>Everyone home by ten</description>
                          </ordinance>
                          <ordinance id="parkingFines"><petition when="never"/></ordinance>
                        </definitions>
                        """),
                ] { try text.write(to: directory.appendingPathComponent(path), atomically: true, encoding: .utf8) }
            }
            try mod("a-good", """
                // The words of a curfew.
                1.curfew.name ^Bedtime^
                2.curfew.petition ^{city} 100%%
                 Awake At Night^
                3.salesTax.description ^A little off every sale^
                4.curfew.motto ^Zzz^
                5.parkingFines.petition ^Never Asked^
                """)
            try mod("b-typo", "1.curfoo.name ^Bedtime^")
            try mod("c-open", "1.curfew.name ^Bedtime")
            try mod("d-twice", "1.curfew.name ^A^\n2.curfew.name ^B^")
            try mod("e-plain", "1.curfew ^Bedtime^")
            try mod("f-long", "1.curfew.name ^\(String(repeating: "z", count: 81))^")

            let (definitions, problems) = SpecFolders.loadMods(folder, onto: .base)
            let curfew = try #require(definitions.ordinance("curfew"))
            #expect(curfew.name == "Bedtime" && curfew.description == "Everyone home by ten")
            #expect(curfew.petition?.headline(in: "Joffburg", mayor: "Mayor") == "Joffburg 100% Awake At Night")
            #expect(definitions.ordinance("salesTax")?.description == "A little off every sale")
            #expect(definitions.ordinance("parkingFines")?.petition == nil)
            // A region's rules carry the words to players without the mod.
            #expect(try CityDefinitions(rules: definitions.rules { _ in nil }, art: folder) == definitions)

            let table = "english.dir/_1_ordinances.cst"
            #expect(definitions.mods.map(\.id) == ["a-good"])
            #expect(problems == [
                "The mod 'b-typo' was skipped: \(table): curfoo.name: 'curfoo' isn't an ordinance.",
                "The mod 'c-open' was skipped: \(table): line 1: the text has no closing ^.",
                "The mod 'd-twice' was skipped: \(table): curfew.name: is given twice.",
                "The mod 'e-plain' was skipped: \(table): 'curfew' needs to be an ordinance's id, a period, and name, description, or petition.",
                "The mod 'f-long' was skipped: \(table): curfew.name: needs 1 to 80 characters, not 81.",
            ])
        }
    }

    @Test func everyTableWordsWhatItsXMLHas() throws {
        try Fixtures.withTemporaryFolder { folder in
            func mod(_ id: String, _ table: String, _ words: String) throws {
                let directory = folder.appendingPathComponent(id)
                try FileManager.default.createDirectory(at: directory.appendingPathComponent("english.dir"), withIntermediateDirectories: true)
                let manifest = directory.appendingPathComponent("mod.xml")
                try #"<mod version="1" id="\#(id)" name="Mod"/>"#.write(to: manifest, atomically: true, encoding: .utf8)
                try Self.words.write(to: directory.appendingPathComponent("rules.xml"), atomically: true, encoding: .utf8)
                try words.write(to: directory.appendingPathComponent("english.dir/\(table).cst"), atomically: true, encoding: .utf8)
            }
            try mod("a-good", "_1_ordinances", "1.taxCut.petition ^Wallets Weep^")
            try mod("a-good", "_2_zones", "1.hotel.name ^Inns^\n2.hotel.description ^Clean sheets^\n3.commercial.name ^Market^\n4.hotel.motto ^Zzz^")
            try mod("a-good", "_3_places", """
                1.vault.name ^Seed bank^
                2.vault.petition ^Hedgehog Offers A Vault^
                3.coal.name ^Smoky plant^
                4.police.description ^Mostly paperwork^
                5.stadium.name ^Arena^
                6.road.description ^Goes places^
                7.bulldozer.description ^Goes through places^
                8.road.name ^Street^
                """)
            try mod("a-good", "_4_advisors", """
                1.moss.role ^Parks^
                2.moss.introduction ^No hurry, {mayor}.^
                3.moss.opinion ^Later.^
                4.moss.opinion.salesTax ^Never.^
                5.finance.opinion.deal-vault ^Is it locked?^
                6.moss.aside.snail ^I won.^
                """)
            try mod("a-good", "_5_topics", "1.greenery.advice ^Lay a park^\n2.traffic.headline ^Cars!^\n3.traffic.advice ^Fewer.^")
            try mod("a-good", "_6_petitioners", "1.fern.plea ^Please, {mayor}.^\n2.fern.name ^Fern H.^\n3.fern.group ^Leaves^\n4.fern.thanks ^Ta.^\n5.fern.grumble ^Hm.^")

            try mod("a-good", "_7_services", "1.education.name ^Schools^\n2.education.motto ^Read^")
            try mod("b-zone", "_2_zones", "1.motel.name ^Inn^")
            try mod("c-place", "_3_places", "1.moat.name ^Moat^")
            try mod("d-both", "_3_places", "1.fire.name ^Fire^")
            try #"<definitions version="1"><building id="fire" on="hospital" name="Bonfire"/></definitions>"#
                .write(to: folder.appendingPathComponent("d-both/z.xml"), atomically: true, encoding: .utf8)
            try mod("e-advisor", "_4_advisors", "1.moss.opinion.sales-tax ^No^")
            try mod("f-half", "_5_topics", "1.roads.headline ^Cars!^")
            try mod("h-service", "_7_services", "1.fire.name ^Fire^")
            try mod("g-long", "_6_petitioners", "1.fern.plea ^\(String(repeating: "z", count: 401))^")

            let (definitions, problems) = SpecFolders.loadMods(folder, onto: .base)
            #expect(definitions.mods.map(\.id) == ["a-good"])
            #expect(definitions.economy.taxCut?.headline == "Wallets Weep")
            let hotel = try #require(definitions.zoneTypes["hotel"])
            #expect(hotel.name == "Inns" && hotel.notes.description == "Clean sheets" && definitions.zone(.commercial).name == "Market")
            let vault = try #require(definitions.buildings.first { $0.id == "vault" })
            #expect(vault.name == "Seed bank" && vault.deal?.petition.headline == "Hedgehog Offers A Vault" && vault.deal?.fee == 300)
            #expect(definitions.plant(.coalPowerPlant).name == "Smoky plant" && definitions.facility(.stadium).name == "Arena")
            #expect(definitions.service(.policeStation).notes.description == "Mostly paperwork")
            #expect(definitions.infrastructure.notes["road"]?.description == "Goes places" && definitions.infrastructure.notes["bulldozer"] == nil)
            let moss = try #require(definitions.advisors.first { $0.id == "moss" })
            #expect(moss.name == "Moss" && moss.role == "Parks" && moss.introduction == "No hurry, {mayor}.")
            #expect(moss.opinions == [.init(ordinance: nil, words: "Later."), .init(ordinance: "salesTax", words: "Never.")] && moss.asides == [.init(id: "snail", words: "I won.")])
            #expect(definitions.advisors.first { $0.id == "finance" }?.opinions == [.init(ordinance: "deal-vault", words: "Is it locked?")])
            func topic(_ id: String) -> AdvisorTopic.Words? { definitions.advisorTopics.first { $0.id == id }?.words }
            #expect(topic("greenery") == .init(headline: "Trees Wanted", advice: "Lay a park") && topic("traffic") == .init(headline: "Cars!", advice: "Fewer."))
            #expect(definitions.publicServices == [PublicServiceSpec(id: "education", name: "Schools")])
            let fern = try #require(definitions.petitioners.first { $0.id == "fern" })
            #expect(fern.name == "Fern H." && fern.group == "Leaves" && fern.thanks == "Ta." && fern.grumble == "Hm." && fern.plea == "Please, {mayor}.")
            // A region's rules carry every one of them.
            #expect(try CityDefinitions(rules: definitions.rules { _ in nil }, art: folder) == definitions)

            #expect(problems == [
                "The mod 'b-zone' was skipped: english.dir/_2_zones.cst: motel.name: 'motel' isn't a zone.",
                "The mod 'c-place' was skipped: english.dir/_3_places.cst: moat.name: 'moat' isn't a building or infrastructure.",
                "The mod 'd-both' was skipped: english.dir/_3_places.cst: fire.name: 'fire' is a mod's building and one of the game's own, so its words have to be in the XML.",
                "The mod 'e-advisor' was skipped: english.dir/_4_advisors.cst: moss.opinion.sales-tax: 'sales-tax' needs 1 to 64 letters and digits, starting with a letter.",
                "The mod 'f-half' was skipped: english.dir/_5_topics.cst: roads: needs its headline and its advice together.",
                "The mod 'g-long' was skipped: english.dir/_6_petitioners.cst: fern.plea: needs 1 to 400 characters, not 401.",
                "The mod 'h-service' was skipped: english.dir/_7_services.cst: fire.name: 'fire' isn't a public service.",
            ])
        }
    }

    // What the tables above word.
    private static let words = """
        <definitions version="1">
          <zoneType id="hotel" on="commercial" name="Hotels"/>
          <building id="vault" on="hospital" name="Vault"><deal petitioner="fern" fee="300"><petition when="budgetTrouble"/></deal></building>
          <publicService id="education" name="Education"/>
          <advisor id="moss" name="Moss"><asides><aside id="snail">We raced.</aside></asides></advisor>
          <topic id="greenery" advisor="moss" when="crime" above="60"><headline>Trees Wanted</headline><advice>Plant some</advice></topic>
        </definitions>
        """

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
        #expect(changed.economy == EconomySpec(startingFunds: 50000, taxRate: 7, taxCut: CityDefinitions.base.economy.taxCut, lenders: CityDefinitions.base.economy.lenders))
    }

    @Test func anOrdinanceHasLevelsOverItsOwnNumbers() throws {
        let lanes = Self.xml("""
            <ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
              <effects><effect on="traffic" amount="-10"/></effects>
              <levels base="Painted">
                <level id="protected" name="Protected" money="-5"><effects><effect on="traffic" amount="-20"/></effects></level>
                <level id="signed" name="Signs only"/>
                <level id="ignored" name="Ignored"><effects/></level>
              </levels>
            </ordinance>
            """)
        let made = try CityDefinitions.base.applying([lanes])
        let ordinance = try #require(made.ordinance("bikeLanes"))
        #expect(ordinance.money == -2 && ordinance.effects == [.traffic: -10])
        #expect(ordinance.levels == OrdinanceLevels(base: "Painted", others: [
            OrdinanceLevel(id: "protected", name: "Protected", money: -5, effects: [.traffic: -20]),
            OrdinanceLevel(id: "signed", name: "Signs only", money: nil, effects: nil),
            OrdinanceLevel(id: "ignored", name: "Ignored", money: nil, effects: [:]),
        ]))

        // A later mod keeps the levels when it only words the ordinance or says when it's asked for,
        // and replaces them whole or takes them away. They go with the numbers they were for.
        func levels(after entry: String) throws -> OrdinanceLevels? {
            try made.applying([Self.xml("<ordinance id=\"bikeLanes\"\(entry)")]).ordinance("bikeLanes")?.levels
        }
        #expect(try levels(after: #" name="Cycle lanes"><petition when="never"/></ordinance>"#) == ordinance.levels)
        #expect(try levels(after: #" money="-3"/>"#) == nil)
        #expect(try levels(after: "><effects/></ordinance>") == nil)
        #expect(try levels(after: #"><levels base="Some"><level id="more" name="More"/></levels></ordinance>"#)
            == OrdinanceLevels(base: "Some", others: [OrdinanceLevel(id: "more", name: "More", money: nil, effects: nil)]))
        #expect(try levels(after: "><levels/></ordinance>") == nil)
        // One of the game's that lost its levels stays without them in a region's rules.
        let watch = try CityDefinitions.base.applying([Self.xml(#"<ordinance id="neighbourhoodWatch" money="-20"/>"#)])
        #expect(watch.ordinance("neighbourhoodWatch")?.levels == nil)
        #expect(try CityDefinitions.base.applying(watch.specFiles()) == watch)
        #expect(CityDefinitions.base.ordinances.filter { $0.levels != nil }.map(\.id) == ["neighbourhoodWatch", "pollutionControls"])
    }

    @Test func aModAddsOrdinancesUpToTheMost() throws {
        let changed = try CityDefinitions.base.applying([Self.xml("""
            <ordinance id="curfew" name="Curfew" category="safety" money="-2"><effects><effect on="crime" amount="-10"/></effects><petition when="crime" above="80"/></ordinance>
            <ordinance id="salesTax" category="other"/>
            <ordinance id="incomeTax"><petition when="taxRate" below="4" priority="3"/></ordinance>
            <ordinance id="parkingFines"><petition when="never"/></ordinance>
            """)])
        #expect(changed.ordinances.count == CityDefinitions.base.ordinances.count + 1)
        #expect(changed.ordinances.last == OrdinanceSpec(id: "curfew", name: "Curfew", money: -2, effects: [.crime: -10], category: .safety, petition: PetitionSpec(condition: .crime, limit: .above(80))))
        #expect(changed.ordinance("salesTax")?.category == .other && changed.ordinance("salesTax")?.money == 6)
        #expect(changed.ordinance("salesTax")?.petition == CityDefinitions.base.ordinance("salesTax")?.petition)
        #expect(changed.ordinance("incomeTax")?.petition == PetitionSpec(condition: .taxRate, limit: .below(4), priority: 3))
        #expect(changed.ordinance("parkingFines")?.petition == nil)
        // Written out and read again, as a region's rules are, it's the same.
        #expect(try CityDefinitions.base.applying(changed.specFiles()) == changed)

        let room = SpecFormat.maxOrdinances - CityDefinitions.base.ordinances.count
        let many = (0...room).map { #"<ordinance id="extra\#($0)" name="Extra" category="other"/>"# }.joined(separator: "\n")
        #expect(throws: FormatError("any-name.xml: line \(room + 2), <ordinance> id: 'extra\(room)' would be ordinance 65; the most is 64.")) {
            try CityDefinitions.base.applying([Self.xml(many)])
        }
    }

    @Test func theAdvisorsFormerIDsStillFindThem() throws {
        let base = CityDefinitions.base
        let changed = try base.applying([Self.xml("""
            <advisor id="kit" role="Banker"/><advisor id="ciara" name="Ciara Bellum"/><advisor id="zack" name="Casey"/>
            <topic id="crime" advisor="zack"/>
            """)])
        #expect(changed.advisors.map(\.id) == ["finance", "planning", "transport"])
        #expect(changed.advisors.map(\.name) == ["Scott Yates", "Ciara Bellum", "Casey"] && changed.advisors[0].role == "Banker")
        #expect(changed.advisorTopics.first { $0.id == "crime" }?.advisor == "transport")
        // A region's rules name every advisor and whose each topic is.
        var rules = base.rules { $0 }
        for (now, then) in [("finance", "kit"), ("planning", "ciara"), ("transport", "zack")] {
            for attribute in ["advisor", "<advisor id"] { rules = rules.replacingOccurrences(of: "\(attribute)=\"\(now)\"", with: "\(attribute)=\"\(then)\"") }
        }
        #expect(rules.contains("\"kit\""))
        #expect(try CityDefinitions(rules: rules, art: URL(fileURLWithPath: "/none")) == base)
        // The same advisor by both ids is one written twice.
        #expect(throws: FormatError.self) { try base.applying([Self.xml("<advisor id=\"kit\"/><advisor id=\"finance\"/>")]) }
    }

    @Test func aDepartmentGoesToWhoeverTakesItLast() throws {
        let base = CityDefinitions.base
        func topic(_ id: String, _ definitions: CityDefinitions) throws -> AdvisorTopic { try #require(definitions.advisorTopics.first { $0.id == id }) }
        // Every department has one advisor, and every topic of the game's has a department.
        for department in AdvisorDepartment.allCases { #expect(base.advisors.filter { $0.departments.contains(department) }.count == 1, "\(department)") }
        #expect(base.advisorTopics.allSatisfy { $0.department != nil })
        let changed = try base.applying([Self.xml(#"<advisor id="moss" name="Moss" departments="environment police"/><advisor id="fern" name="Fern" departments="environment"/>"#)])
        #expect(changed.advisors.map(\.departments) == [[.finance, .utilities], [.planning], base.advisors[2].departments, [.police], [.environment]])
        #expect(try topic("pollution", changed).advisor == "fern" && topic("crime", changed).advisor == "moss" && topic("jobs", changed).advisor == "planning")
        // A later mod's topic goes to whoever has it by then, and what's written out reads the same.
        let back = try changed.applying([Self.xml(#"<advisor id="planning" departments="environment"/>"#)])
        #expect(try topic("cleanAir", back).advisor == "planning")
        for definitions in [changed, back] {
            #expect(try base.applying(definitions.specFiles()) == definitions)
            #expect(try CityDefinitions(rules: definitions.rules { $0 }, art: URL(fileURLWithPath: "/none")) == definitions)
        }
    }

    /// A region hosted before there were departments says whose each topic is, and nothing else.
    @Test func aRegionWithNoDepartmentsKeepsItsAdvisorsTopics() throws {
        let base = CityDefinitions.base
        let rules = base.rules { $0 }.replacing(/\ departments?="[^"]*"/, with: "").replacing(/(<topic id="crime" advisor=)"planning"/) { "\($0.1)\"finance\"" }
        #expect(!rules.contains("department"))
        let read = try CityDefinitions(rules: rules, art: URL(fileURLWithPath: "/none"))
        #expect(read.advisorTopics.map(\.advisor) == base.advisorTopics.map { $0.id == "crime" ? "finance" : $0.advisor })
    }

    /// Each of a topic's two attributes takes the other's names, after its own.
    @Test(arguments: [
        (#"department="police""#, AdvisorDepartment.police, "planning"), (#"advisor="police""#, .police, "planning"),
        (#"advisor="finance""#, nil, "finance"), (#"department="finance""#, .finance, "finance"),
        (#"department="transport""#, nil, "transport"), (#"department="zack""#, nil, "transport"),
        (#"department="education" advisor="finance""#, .education, "transport"),
    ] as [(String, AdvisorDepartment?, String)])
    func aTopicNamesADepartmentOrAnAdvisor(_ owner: String, department: AdvisorDepartment?, advisor: String) throws {
        let changed = try CityDefinitions.base.applying([Self.xml("<topic id=\"traffic\" \(owner)/>")])
        let topic = try #require(changed.advisorTopics.first { $0.id == "traffic" })
        #expect(topic.department == department && topic.advisor == advisor)
    }

    @Test func aModAddsAnAdvisorWhoTakesATopicOver() throws {
        let base = CityDefinitions.base
        let changed = try base.applying([Self.xml("""
            <topic id="traffic" advisor="moss"/>
            <topic id="grid" advisor="moss" when="fireFunding" below="50" people="300"><headline>Trucks  Idle</headline><advice>At {figure}%.</advice></topic>
            <topic id="taxes" when="taxRate" above="9"/>
            <advisor id="moss" name="Moss"/>
            <advisor id="finance" name="Kit"/>
            <advisor id="transport" role="Conductor"><introduction>
                All
                aboard.
                

                Mind the  gap.
            </introduction></advisor>
            """)])
        #expect(changed.advisors.map(\.name) == ["Kit", "Ciara Bellum", "Zack Casey", "Moss"])
        let traffic = try #require(changed.advisorTopics.first { $0.id == "traffic" })
        #expect(traffic == AdvisorTopic(id: "traffic", advisor: "moss", condition: .traffic, limit: .above(60)))
        #expect(changed.advisorTopics.first { $0.id == "taxes" } == AdvisorTopic(id: "taxes", advisor: "finance", department: .finance, condition: .taxRate, limit: .above(9)))
        #expect(changed.advisorTopics.last == AdvisorTopic(id: "grid", advisor: "moss", condition: .fireFunding, limit: .below(50), people: 300, words: .init(headline: "Trucks Idle", advice: "At {figure}%.")))
        // Changed by what the entry gives, and no more.
        #expect(changed.advisors[2] == AdvisorSpec(id: "transport", name: "Zack Casey", role: "Conductor", introduction: "All aboard.\n\nMind the gap.", departments: base.advisors[2].departments))
        #expect(changed.advisorTopics.count == base.advisorTopics.count + 1)
        #expect(try base.applying(changed.specFiles()) == changed)
        // They change nothing in a city, so a region's log replays without them.
        #expect(changed.checksum() == base.checksum())
    }

    @Test(arguments: [("advisor", #"name="A">"#, SpecFormat.maxAdvisors), ("petitioner", #"name="A" issue="crime">"#, SpecFormat.maxPetitioners), ("topic", #"advisor="finance" when="brownout"><headline>A</headline><advice>B</advice>"#, SpecFormat.maxAdvisorTopics)])
    func advisorsPetitionersAndTopicsHaveAMost(kind: String, rest: String, most: Int) {
        let base = CityDefinitions.base
        let room = most - (["advisor": base.advisors.count, "petitioner": base.petitioners.count][kind] ?? base.advisorTopics.count)
        let many = (0...room).map { "<\(kind) id=\"extra\($0)\" \(rest)</\(kind)>" }.joined(separator: "\n")
        #expect(throws: FormatError("any-name.xml: line \(room + 2), <\(kind)> id: 'extra\(room)' would be \(kind) \(most + 1); the most is \(most).")) {
            try base.applying([Self.xml(many)])
        }
    }

    @Test func modsGiveAnAdvisorOpinionsOfTheirOwn() throws {
        let base = CityDefinitions.base
        let one = try base.applying([Self.xml("""
            <advisor id="finance"><opinions><opinion on="naps">Sleep is  free.</opinion><opinion>Hm.</opinion></opinions></advisor>
            """)])
        let both = try one.applying([Self.xml(#"<advisor id="finance"><opinions><opinion on="kites">Up.</opinion><opinion>No.</opinion></opinions></advisor>"#)])
        typealias Opinion = AdvisorSpec.Opinion
        #expect(both.advisors[0].opinions == [Opinion(ordinance: "naps", words: "Sleep is free."), Opinion(ordinance: nil, words: "No."), Opinion(ordinance: "kites", words: "Up.")])
        #expect(try base.applying(both.specFiles()) == both)
        #expect(both.checksum() == base.checksum())
    }

    @Test(arguments: [
        (#"<opinion on="naps">A</opinion><opinion on="naps">B</opinion>"#, "'naps' is given twice."), ("<opinion>A</opinion><opinion>B</opinion>", "'any other' is given twice."),
        ("<opinion/>", "needs 1 to 400 characters, not 0."), (#"<opinion on="a nap">A</opinion>"#, "'a nap' needs 1 to 64 letters and digits, starting with a letter."),
        ((0...SpecFormat.maxOpinions).map { #"<opinion on="a\#($0)">A</opinion>"# }.joined(), "'finance' has 65 opinions, the most there can be."),
    ])
    func anOpinionThatCantBeKeptIsRefused(opinions: String, problem: String) {
        #expect { try CityDefinitions.base.applying([Self.xml("<advisor id=\"finance\"><opinions>\(opinions)</opinions></advisor>")]) } throws: { error in
            (error as? FormatError)?.message.hasSuffix(problem) == true
        }
    }

    @Test func theBasesTopicsAreAllItsAdvisors() {
        let base = CityDefinitions.base
        #expect(Set(base.advisorTopics.map(\.advisor)) == Set(base.advisors.map(\.id)))
        #expect(Set(base.advisorTopics.map(\.id)).count == base.advisorTopics.count)
    }

    @Test func aModAddsAPetitionerWhoTakesAnIssueOver() throws {
        let base = CityDefinitions.base
        let changed = try base.applying([Self.xml("""
            <petitioner id="moss" name="Moss" group="Slow Walkers" issue="pollution"><plea>{ordinance},  please.</plea><thanks>Good.</thanks><grumble>Oh.

            Well.</grumble></petitioner>
            <petitioner id="otis" name="Otis"/>
            <petitioner id="doris" issue="traffic"/>
            """)])
        #expect(changed.petitioner(for: .pollution) == PetitionerSpec(id: "moss", name: "Moss", issue: .pollution, group: "Slow Walkers", plea: "{ordinance}, please.", thanks: "Good.", grumble: "Oh.\n\nWell."))
        #expect(changed.petitioner(for: .brownout) == PetitionerSpec(id: "otis", name: "Otis", issue: .brownout))
        #expect(changed.petitioner(for: .taxRate) == nil && changed.petitioner(for: .traffic)?.id == "doris")
        #expect(try base.applying(changed.specFiles()) == changed)
        #expect(changed.checksum() == base.checksum())
    }

    @Test(arguments: [
        (#"<petitioner id="moss"/>"#, "line 2, <petitioner> id: 'moss' isn't a petitioner yet. A new one needs a name."),
        (#"<petitioner id="moss" issue="crime"/>"#, "line 2, <petitioner> id: 'moss' isn't a petitioner yet. A new one needs a name."),
    ])
    func aPetitionerWithoutWhatItNeedsIsRefused(entry: String, problem: String) {
        #expect(throws: FormatError("any-name.xml: \(problem)")) { try CityDefinitions.base.applying([Self.xml(entry)]) }
    }

    @Test func aPetitionersIssueIsACondition() {
        #expect { try CityDefinitions.base.applying([Self.xml(#"<petitioner id="otis" issue="rain"/>"#)]) } throws: { error in
            (error as? FormatError)?.message.hasPrefix("any-name.xml: line 2, <petitioner> issue: 'rain' is not one of brownout, ") == true
        }
    }

    /// Whoever asks for one of the game's ordinances is somebody, and one to an issue.
    @Test func theBasesPetitionsAllHaveAPetitioner() {
        let base = CityDefinitions.base
        for condition in base.ordinances.compactMap(\.petition?.condition) { #expect(base.petitioner(for: condition) != nil, "\(condition)") }
        #expect(Set(base.petitioners.map(\.issue)).count == base.petitioners.count)
        for deal in base.buildings.compactMap(\.deal) { #expect(base.petitioners.contains { $0.id == deal.petitioner }) }
    }

    @Test func aModChangesWhenResidentsAskForATaxCut() throws {
        let base = CityDefinitions.base
        #expect(base.economy.taxCut.map { base.petitioner(for: $0.condition)?.id } == "doris")
        let changed = try base.applying([Self.xml(#"<economy><taxCut when="taxRate" above="10" priority="90">Wallets Of {city} March On City Hall</taxCut></economy>"#)])
        #expect(changed.economy.taxCut == PetitionSpec(condition: .taxRate, limit: .above(10), priority: 90, headline: "Wallets Of {city} March On City Hall"))
        #expect(changed.economy.startingFunds == base.economy.startingFunds)
        #expect(try base.applying(changed.specFiles()) == changed)
        let never = try base.applying([Self.xml(#"<economy><taxCut when="never"/></economy>"#)])
        #expect(try never.economy.taxCut == nil && base.applying(never.specFiles()) == never)
        #expect(throws: FormatError("any-name.xml: line 2, <ordinance> id: 'taxCut' is what a tax cut goes by, so no ordinance can have it.")) {
            try base.applying([Self.xml(#"<ordinance id="taxCut" name="Tax cut" category="money"/>"#)])
        }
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
        (#"<ordinance id="salesTx" money="3"/>"#, "line 2, <ordinance> id: 'salesTx' isn't an ordinance yet. A new one needs a name and a category."),
        (#"<ordinance id="curfew" name="Curfew"/>"#, "line 2, <ordinance> id: 'curfew' isn't an ordinance yet. A new one needs a name and a category."),
        (#"<ordinance id="late-night" name="Curfew" category="safety"/>"#, "line 2, <ordinance> id: 'late-night' needs 1 to 64 letters and digits, starting with a letter."),
        (#"<ordinance id="curfew" name="Curfew" category="bedtime"/>"#, "line 2, <ordinance> category: 'bedtime' is not one of money, safety, environment, business, other."),
        (#"<ordinance id="salesTax"><levels><level id="high" name="High"/></levels></ordinance>"#, "line 2, <levels> base: is required, to name the ordinance's own level."),
        (#"<ordinance id="salesTax"><levels base="Low"/></ordinance>"#, "line 2, <levels>: needs a level besides 'Low'."),
        (#"<ordinance id="salesTax"><levels base=" "/></ordinance>"#, "line 2, <levels> base: needs 1 to 80 characters, not 0."),
        (#"<ordinance id="salesTax"><levels base="Low"><level name="High"/></levels></ordinance>"#, "line 2, <level> id: is required."),
        (#"<ordinance id="salesTax"><levels base="Low"><level id="high"/></levels></ordinance>"#, "line 2, <level> name: is required."),
        (#"<ordinance id="salesTax"><levels base="Low"><level id="base" name="High"/></levels></ordinance>"#, "line 2, <level> id: 'base' is what the first level goes by, so no other can have it."),
        (#"<ordinance id="salesTax"><levels base="Low"><level id="a" name="A"/><level id="a" name="B"/></levels></ordinance>"#, "line 2, <level> id: 'a' is defined twice."),
        (#"<ordinance id="salesTax"><levels base="Low"><level id="high" name="High" money="1001"/></levels></ordinance>"#, "line 2, <level> money: needs a number from -1000 to 1000, not 1001."),
        (#"<ordinance id="salesTax"><levels base="Low"><level id="high" name="High"><effects><effect on="fires" amount="1"/></effects></level></levels></ordinance>"#, "line 2, <effect> amount: needs a number from -100 to 0, not 1."),
        (#"<ordinance id="salesTax"><levels base="Low"><level id="b" name="B"/><level id="c" name="C"/><level id="d" name="D"/><level id="e" name="E"/><level id="f" name="F"/></levels></ordinance>"#, "line 2, <level> id: 'f' would be level 6; the most is 5, the ordinance's own among them."),
        (#"<ordinance id="salesTax"><levels base="Low"/><levels base="Low"/></ordinance>"#, "line 2, <levels>: is given twice."),
        (#"<advisor id="moss"/>"#, "line 2, <advisor> id: 'moss' isn't an advisor yet. A new one needs a name."),
        (#"<advisor id="finance" portrait="finance.png"/>"#, "line 2, <advisor> portrait: only definitions read from a file can name art."),
        (#"<advisor id="finance" departments="money"/>"#, "line 2, <advisor> departments: 'money' is not one of finance, utilities, transportation, fire, community, planning, environment, police, health, education."),
        (#"<topic id="crime" department="money"/>"#, "line 2, <topic> department: 'money' is not one of finance, utilities, transportation, fire, community, planning, environment, police, health, education."),
        (#"<advisor id="finance"><introduction> </introduction></advisor>"#, "line 2, <introduction>: needs 1 to 400 characters, not 0."),
        (#"<advisor id="finance"><asides><aside>Hm.</aside></asides></advisor>"#, "line 2, <aside> id: is required."),
        (#"<advisor id="finance"><asides><aside id="a">Hm.</aside><aside id="a">Hm.</aside></asides></advisor>"#, "line 2, <aside>: 'a' is given twice."),
        (#"<topic id="traffic"><headline>Jam</headline></topic>"#, "line 2, <topic>: needs its headline and its advice together."),
        (#"<topic id="grid" advisor="finance" when="brownout"/>"#, "line 2, <topic> id: 'grid' isn't a topic yet. A new one needs a department or an advisor, a when, a headline, and advice."),
        (#"<advisor id="Mr Moss" name="Moss"/>"#, "line 2, <advisor> id: 'Mr Moss' needs 1 to 64 letters and digits, starting with a letter."),
        (#"<topic id="traffic" advisor="moss"/>"#, "line 2, <topic> advisor: 'moss' isn't an advisor or a department."),
        (#"<topic id="traffic" people="-1"/>"#, "line 2, <topic> people: needs a number from 0 to 10000000, not -1."),
        (#"<topic id="grid" when="brownout"/>"#, "line 2, <topic> id: 'grid' isn't a topic yet. A new one needs a department or an advisor, a when, a headline, and advice."),
        (#"<topic id="traffic" above="9"/>"#, "line 2, <topic> when: is required with above, below, or is."),
        (#"<topic id="traffic" when="never"/>"#, "line 2, <topic> when: 'never' is not one of brownout, crime, pollution, fires, budgetTrouble, loanTrouble, residentialDemand, commercialDemand, industrialDemand, taxRate, population, traffic, roadFunding, fireFunding, policeFunding, funds, month, powerPlants, nuclearPlants, fireStations, policeStations, unpowered, mayorRating, cover:<public service>."),
        (#"<topic id="traffic" when="roadFunding" below="101"/>"#, "line 2, <topic> below: needs a number from 0 to 100, not 101."),
        (#"<ordinance id="salesTax"><petition/></ordinance>"#, "line 2, <petition> when: is required."),
        (#"<ordinance id="salesTax"><petition when="rain"/></ordinance>"#, "line 2, <petition> when: 'rain' is not one of brownout, crime, pollution, fires, budgetTrouble, loanTrouble, residentialDemand, commercialDemand, industrialDemand, taxRate, population, traffic, roadFunding, fireFunding, policeFunding, funds, month, powerPlants, nuclearPlants, fireStations, policeStations, unpowered, mayorRating, cover:<public service>, never."),
        (#"<ordinance id="salesTax"><petition when="crime"/></ordinance>"#, "line 2, <petition>: crime needs one of above, below, or is."),
        (#"<ordinance id="salesTax"><petition when="crime" above="1" below="9"/></ordinance>"#, "line 2, <petition>: crime needs one of above, below, or is."),
        (#"<ordinance id="salesTax"><petition when="brownout" above="1"/></ordinance>"#, "line 2, <petition>: brownout takes no above, below, or is."),
        (#"<ordinance id="salesTax"><petition when="taxRate" above="21"/></ordinance>"#, "line 2, <petition> above: needs a number from 0 to 20, not 21."),
        (#"<ordinance id="salesTax"><description/></ordinance>"#, "line 2, <description>: needs 1 to 120 characters, not 0."),
        ("<ordinance id=\"salesTax\"><petition when=\"brownout\">\(String(repeating: "a", count: 121))</petition></ordinance>", "line 2, <petition>: needs 1 to 120 characters, not 121."),
        (#"<ordinance id="salesTax"><petition when="brownout" priority="0"/></ordinance>"#, "line 2, <petition> priority: needs a number from 1 to 100, not 0."),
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
            try write("tourism/mod.xml", #"<mod version="1" id="tourism" name="Tourism" author="Ann"><description>Hotels.</description></mod>"#)
            try write("tourism/zones/hotels.xml", """
                <definitions version="1">
                  <zoneType id="hotel" on="commercial" name="Hotel" price="150">
                    <art drawings="art/hotel.png" icon="art/icon.png"/>
                  </zoneType>
                  <zone id="commercial" populations="2 4 6 8 10"/>
                </definitions>
                """)
            // What a mod keeps beside its XML for 0.5 is left alone.
            try write("tourism/mod.json", "not JSON")
            try write("tourism/zones.json", "not JSON")
            try write("tourism/._hidden.xml", "not XML")
            let one = SpecFolders.loadMods(folder, onto: .base)
            #expect(one.problems == [])
            #expect(one.definitions.mods == [AppliedMod(id: "tourism", name: "Tourism", version: nil, author: "Ann", added: ModAdditions(zoneTypes: ["hotel"]))])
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
                .write(to: common.appendingPathComponent("zones/zones.xml"), atomically: true, encoding: .utf8)
            let (definitions, _, problems) = SpecFolders.loadBase(common)
            #expect(definitions == .base && problems.count == 1)
            #expect(problems.first?.hasSuffix("zones: zones.xml: line 1, <zone> price: needs a whole number, not 'cheap'.") == true)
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
