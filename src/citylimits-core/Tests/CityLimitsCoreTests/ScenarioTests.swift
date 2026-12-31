import CityLimitsContent
import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

struct ScenarioTests {
    /// The game's built-in scenarios, beside the game's sources.
    static let builtIn = GameContent.bundled.scenarios

    static let catalog = ScenarioCatalog(folders: [builtIn])

    @Test func theCatalogListsTheDemoTownFirst() {
        #expect(Self.catalog.ids() == [
            "demo-town", "aftershock", "bridges", "first-town", "hard-times", "rail", "small-town", "smokestack", "zones-and-bulldozer",
        ])
    }

    @Test(arguments: ["demo-town", "aftershock", "bridges", "first-town", "hard-times", "rail", "small-town", "smokestack", "zones-and-bulldozer"])
    func aBuiltInScenarioPassesItsChecks(id: String) throws {
        #expect(try ScenarioRunner().run(Self.catalog.load(id), source: id).passed)
    }

    // Each built-in scenario, with no upkeep for power plants and venues and no pay for growing, ends as the C# build's run
    // reported (Fixtures/scenario-reports-0.5, from legacy/csharp on the same files). Its checks are
    // left out, as their money has both in it.
    @Test(arguments: ["demo-town", "aftershock", "bridges", "first-town", "hard-times", "rail", "small-town", "smokestack", "zones-and-bulldozer"])
    func aBuiltInScenarioRunsAsItDidInTheCSharpBuild(id: String) throws {
        var scenario = try Self.catalog.load(id)
        scenario.definitions = scenario.definitions.withoutUpkeep.withoutGrowthCash
        let report = try ScenarioRunner().run(scenario, source: id).json().without("checks").without("passed")
        let expected = try JSON.parse(String(contentsOf: Fixtures.url("scenario-reports-0.5/\(id).json"), encoding: .utf8))
            .without("checks").without("passed")
        #expect(report == expected)
        if report != expected {
            // The difference is easier to read as text.
            #expect(report.text() == expected.text())
        }
    }

    @Test func aChallengeIsJudgedAtItsEndAndSurvivesASave() throws {
        let scenario = try Self.catalog.load("first-town")
        let city = try CitySimulation.begin(scenario)
        #expect(city.name == "First Town")
        var finished: (won: Bool, goals: [GoalReport])?
        city.onEvent = { if case .challengeFinished(let won, let goals) = $0 { finished = (won, goals) } }

        city.run(steps: scenario.ticks / 2)
        let saved = try CityFiles.read(bytes: CityFiles.bytes(city)).city
        #expect(saved.challenge?.name == "First Town")
        #expect(saved.challenge?.endStep == city.challenge?.endStep)
        #expect(CitySnapshot(of: saved) == CitySnapshot(of: city))

        city.run(steps: scenario.ticks / 2 + 1)
        #expect(finished?.won == false)
        #expect(finished?.goals.count == scenario.goals.count)
        #expect(city.challenge?.won == false)
        // The city plays on after, and the goals are judged once.
        finished = nil
        city.run(steps: 100)
        #expect(finished == nil)

        // The loaded city reaches the same end.
        saved.run(steps: scenario.ticks / 2 + 1 + 100)
        #expect(CitySnapshot(of: saved) == CitySnapshot(of: city))
    }

    @Test func challengesAreListedAndTestsAreNot() {
        let listed = Self.catalog.challenges().compactMap { $0.scenario?.name }
        #expect(listed.sorted() == ["Aftershock", "First Town", "Hard Times", "Smokestack"])
    }

    private static func xml(_ entries: String, _ attributes: String = "") -> String {
        "<scenario version=\"1\" name=\"Test\" seed=\"1\" ends=\"1901-01\" \(attributes)>\n\(entries)\n</scenario>"
    }

    @Test(arguments: [
        (#"<actions><stroke at="1902-01" tool="Road"><from x="1" y="1"/></stroke></actions>"#,
         "line 2, <stroke> at: 1902-01 is outside the scenario, which runs from 1900-01 to 1901-01."),
        (#"<actions><stroke at="1900-01" tool="Road"><from x="5000" y="1"/></stroke></actions>"#,
         "line 2, <from> x: needs a number from -512 to 1023, not 5000."),
        (#"<actions><stroke at="1900-01" tool="Road"/></actions>"#, "line 2, <stroke> from: is required."),
        (#"<actions><stroke at="1900-01" tool="Road" zoneType="hotel"><from x="1" y="1"/></stroke></actions>"#,
         "line 2, <stroke> zoneType: only a zone tool lays a zone type, not Road."),
        (#"<checks><tile at="1900-01" use="Road"/></checks>"#, "line 2, <tile>: needs a <where> with the tile's x and y."),
        (#"<checks><tile at="1900-01" use="Road"><where x="500" y="1"/></tile></checks>"#, "line 2, <tile>: (500, 1) is outside the 120 by 100 map."),
        (#"<checks><count at="1900-01" of="Road" equal="5"/></checks>"#, "line 2, <count>: needs at least one of equals, atLeast, or atMost."),
        (#"<checks><funds at="1900-01" week="5" equals="5"/></checks>"#, "line 2, <funds> week: needs a number from 1 to 4, not 5."),
        (#"<goals><goal measure="MayorRating" atLeast="101"/></goals>"#, "line 2, <goal> atLeast: needs a number from -100 to 100, not 101."),
        (#"<goals><goal measure="Population" atLeast="10" atMost="5"/></goals>"#, "line 2, <goal>: atLeast 10 is more than atMost 5, so it can never be met."),
        (#"<events><disaster at="1900-06" kind="Fire"><repeat weeks="10" times="10"/></disaster></events>"#,
         "line 2, <repeat>: striking 10 times, 10 weeks apart, runs past the scenario's end, 1901-01."),
        (#"<actions><stroke at="1900-01" tool="Highway"><from x="1" y="1"/></stroke></actions>"#,
         "line 2, <stroke> tool: 'Highway' is not one of Road, ZoneResidential, ZoneCommercial, ZoneIndustrial, Bulldoze, CoalPowerPlant, NuclearPowerPlant, PowerLine, FireStation, PoliceStation, Park, Rail, Stadium, Seaport, Airport, Building, SmallBuilding."),
        (#"<actions><stroke at="1900-01" tool="Road" expect="Built:OffTheMap"><from x="1" y="1"/></stroke></actions>"#,
         "line 2, <stroke> expect: a stroke that was built has no reason, so 'Built:OffTheMap' can never be met."),
        (#"<definitions><zone id="farm"/></definitions>"#, "line 2, <zone> id: 'farm' is not one of residential, commercial, industrial."),
    ])
    func badScenarioXMLIsRefusedSayingWhere(entries: String, message: String) {
        #expect(throws: FormatError(message)) { try ScenarioLoader.parse(Self.xml(entries)) }
    }

    // A test script can't use the player's mods, so it brings the zone types it needs.
    static let hotels = xml("""
        <definitions>
          <zoneType id="hotel" on="commercial" name="Hotel" price="150"/>
          <economy startingFunds="5000"/>
        </definitions>
        <actions>
          <stroke at="1900-01" tool="ZoneCommercial" zoneType="hotel" expect="Built"><from x="44" y="48"/></stroke>
          <stroke at="1900-01" tool="ZoneCommercial" zoneType="inn" expect="Refused:UnknownZoneType"><from x="36" y="48"/></stroke>
          <stroke at="1900-02" tool="ZoneCommercial" zoneType="hotel" expect="Built"><from x="40" y="48"/></stroke>
          <stroke at="1900-02" tool="ZoneCommercial" expect="Built"><from x="36" y="48"/></stroke>
        </actions>
        <checks>
          <tile at="1900-01" zoneType="hotel"><where x="43" y="47"/></tile>
          <funds at="1900-01" atLeast="4841" atMost="4850"/>
          <tile at="1900-02" zoneType="hotel"><where x="36" y="48"/></tile>
        </checks>
        """)

    @Test func aScenarioBringsItsOwnZoneTypes() throws {
        let scenario = try ScenarioLoader.parse(Self.hotels)
        #expect(scenario.funds == 5000)
        // The hotel costs $150, and up to $9 more for trees in its way.
        let report = try ScenarioRunner().run(scenario, source: "hotels")
        #expect(report.actions.map(\.met) == [true, true, true, true])
        #expect(report.checks.map(\.passed) == [true, true, false])
        #expect(report.checks[2].expected == "tile (36, 48) zoneType is hotel" && report.checks[2].actual == "the core zone alone")
        // It's written back with its definitions, whoever saves it.
        #expect(try ScenarioLoader.parse(ScenarioWriter.text(scenario)) == scenario)
    }

    @Test func aChallengesStrokesKeepTheirZoneTypesThroughASave() throws {
        let scenario = try ScenarioLoader.parse(Self.hotels)
        let city = try CitySimulation.begin(scenario)
        city.run(steps: 1)
        let saved = try CitySnapshot(of: city).city(definitions: scenario.definitions).city
        #expect(saved.challenge?.actions.map(\.action.type) == ["hotel", nil])
        #expect(CitySnapshot(of: saved) == CitySnapshot(of: city))
        city.run(steps: 2 * CityCalendar.countsPerMonth * CityCalendar.stepsPerCount)
        #expect(city.map[40, 48].type == 1)
        #expect(city.challenge?.actions.isEmpty == true)
    }

    @Test func theCatalogReadsTheNewestKindOfAScenario() throws {
        try Fixtures.withTemporaryFolder { folder in
            // JSON, as 0.5 wrote, is listed only where nothing newer has the name, to say it can't be read.
            for name in ["both", "old"] { try Data("{}".utf8).write(to: folder.appendingPathComponent("\(name).json")) }
            try Self.xml("").write(to: folder.appendingPathComponent("both.xml"), atomically: true, encoding: .utf8)
            try FileManager.default.copyItem(at: Self.builtIn.appendingPathComponent("first-town.scn"), to: folder.appendingPathComponent("all.scn"))
            for type in ["json", "xml"] { try Data().write(to: folder.appendingPathComponent("all.\(type)")) }
            let catalog = ScenarioCatalog(folders: [folder])
            #expect(catalog.ids() == ["demo-town", "all", "both", "old"])
            #expect(try catalog.load("all").name == "First Town")
            #expect(try catalog.load("both").name == "Test")
            let refusal = "It's a JSON scenario from 0.5, which City Limits doesn't read any more. 0.6 can save it as a .scn with 'citylimits convert', and citylimits-converter makes that one for this version."
            #expect(throws: FormatError(refusal)) { try catalog.load("old") }
            #expect(catalog.challenges().last?.problem == refusal)
            #expect(catalog.challenges().map(\.file.lastPathComponent) == ["all.scn", "both.xml", "old.json"])
        }
    }

    // The schemas accept what the game writes and ships; needs xmllint, which macOS has and Linux may not.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: "/usr/bin/xmllint")))
    func theSchemasAcceptTheGamesOwnFiles() throws {
        try Fixtures.withTemporaryFolder { folder in
            func check(_ schema: String, _ files: [String]) throws {
                let lint = Process()
                lint.executableURL = URL(fileURLWithPath: "/usr/bin/xmllint")
                let schemas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/schemas").standardized
                lint.arguments = ["--noout", "--nonet", "--schema", schemas.appendingPathComponent(schema).path] + files
                let output = Pipe()
                lint.standardError = output
                try lint.run()
                let said = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                lint.waitUntilExit()
                #expect(lint.terminationStatus == 0, "\(said)")
            }
            func write(_ name: String, _ text: String) throws -> String {
                let file = folder.appendingPathComponent(name)
                try text.write(to: file, atomically: true, encoding: .utf8)
                return file.path
            }
            try check("definitions.v1.xsd", CityDefinitions.base.specFiles().map { try write($0.name, $0.text) })
            let common = try GameContent.baseGameFolders.map { BaseGame.bundled.folder.appendingPathComponent($0) }.map { mod in (mod, try SpecFolders.read(mod)) }
            try check("definitions.v1.xsd", common.flatMap { mod, files in files.map { mod.appendingPathComponent($0.name).path } })
            try check("mod.v1.xsd", common.map { $0.0.appendingPathComponent("mod.xml").path })
            let examples = ZoneTypeTests.modding.appendingPathComponent("examples")
            try check("definitions.v1.xsd", ["tourism/zones.xml", "bylaws/ordinances.xml", "parks-advisor/advisors.xml", "night-edition/ticker.xml", "education/education.xml"].map { examples.appendingPathComponent($0).path })
            try check("definitions.v1.xsd", [try write("ticker.xml", #"<definitions version="1"><ticker><pace tips="4" tipsInEmptyCity="1"/><news id="coldSnap" when="month" is="12 1 2" rest="30"><and when="population" above="0"/><headline>Brr</headline></news><silence headlines="flavour tip" stories="all"/></ticker></definitions>"#)])
            let levels = #"<levels base="Low"><level id="high" name="High" money="5"><effects><effect on="crime" amount="-5"/></effects></level><level id="same" name="Same"/></levels>"#
            try check("definitions.v1.xsd", [try write("levels.xml", #"<definitions version="1"><ordinance id="salesTax">\#(levels)</ordinance><ordinance id="incomeTax"><levels/></ordinance></definitions>"#)])
            let services = #"<publicService id="education" name="Education" expectedFrom="5000"/><building id="school" on="hospital" name="School"><provides service="education" strength="80" reach="2"/></building><building id="hut" on="hospital" name="Hut"><provides/><readings><reading label="Reached" of="cover:education"/></readings></building><ordinance id="salesTax"><petition when="cover:education" below="40"/></ordinance>"#
            try check("definitions.v1.xsd", [try write("education.xml", "<definitions version=\"1\">\(services)</definitions>")])
            try check("mod.v1.xsd", ["tourism/mod.xml", "bylaws/mod.xml", "parks-advisor/mod.xml", "night-edition/mod.xml", "education/mod.xml"].map { examples.appendingPathComponent($0).path })
            var scenarios = [try write("demo.xml", DemoTown.text), try write("hotels.xml", Self.hotels)]
            for id in Self.catalog.ids().dropFirst() {
                scenarios.append(try write("\(id).xml", try ScenarioWriter.text(Self.catalog.load(id))))
                let script = Self.builtIn.appendingPathComponent("\(id).xml").path
                if FileManager.default.fileExists(atPath: script) { scenarios.append(script) }
                let challenge = Self.builtIn.appendingPathComponent("\(id).scn")
                if FileManager.default.fileExists(atPath: challenge.path) {
                    let file = try CityContainer.read(DiskFile.read(challenge), as: .challenge)
                    scenarios.append(try write("\(id)-scn.xml", ChallengeFile.text(file)))
                }
            }
            try check("scenario.v1.xsd", scenarios)
            try check("mod.v1.xsd", [try write("mod.xml", #"<mod version="1" id="a" name="A" author="C"><description>B</description><setting id="loudNews" name="Loud" default="on"/><setting id="pace" name="Pace" default="few"><description>D</description><option id="few" name="Few"/><option id="many" name="Many"/></setting></mod>"#)])
            var scripted = CityDefinitions.base
            scripted.mods = [AppliedMod(id: "big", name: "Big", script: "a", scriptParts: ["people.milo": "b"], settings: ["loudNews": "on"])]
            try check("rules.v1.xsd", [try write("scripted-rules.xml", scripted.rules(art: { _ in nil }) { _ in String(repeating: "0", count: 64) + ".lua" })])
            try check("rules.v1.xsd", [try write("base-rules.xml", CityDefinitions.base.rules { _ in nil }), try write("rules.xml", RulesFileTests.changed().rules { _ in RulesFileTests.art })])
        }
    }

    @Test func aScenarioCantReadACityOutsideItsFolder() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("escape.xml")
            try #"<scenario version="1" name="Escape" city="../elsewhere.ctyx" ends="1901-01"/>"#.write(to: file, atomically: true, encoding: .utf8)
            #expect(throws: FormatError("line 1, <scenario> city: '../elsewhere.ctyx' needs to be a file beside the scenario, or in a folder beside it.")) {
                try ScenarioLoader.load(file)
            }
        }
    }

    @Test func goalsAreWordedFromTheirMeasure() {
        #expect(ScenarioGoal.text(.population, atLeast: 2000, atMost: nil) == "Have a population of at least 2,000")
        #expect(ScenarioGoal.text(.crime, atLeast: nil, atMost: 60) == "Keep average crime at most 60")
        #expect(ScenarioGoal.text(.mayorRating, atLeast: -30, atMost: nil) == "Have a mayor rating of at least -30")
        #expect(ScenarioGoal.text(.funds, atLeast: -500, atMost: 1000) == "Have funds from -$500 to $1,000")
    }

    @Test func aRunCanStopEarlyButNotBeforeItsLastAction() throws {
        let demo = DemoTown.scenario
        #expect(throws: FormatError.self) { try ScenarioRunner().run(demo, source: "demo-town", ticks: 10) }
        let report = try ScenarioRunner().run(demo, source: "demo-town", ticks: demo.ticks)
        #expect(report.finalTick == demo.ticks)
    }
}
