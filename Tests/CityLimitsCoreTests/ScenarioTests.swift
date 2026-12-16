import Foundation
import Testing

@testable import CityLimitsCore

struct ScenarioTests {
    /// The game's built-in scenarios, beside the game's sources.
    static let builtIn = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/CityLimits/Resources/Scenarios")

    static let catalog = ScenarioCatalog(folders: [builtIn])

    @Test func theCatalogListsTheDemoTownFirst() {
        #expect(Self.catalog.ids() == [
            "demo-town", "aftershock", "bridges", "first-town", "hard-times", "rail", "small-town", "smokestack", "zones-and-bulldozer",
        ])
    }

    // Each built-in scenario, run here, reports exactly what the C# build's run reported
    // (Fixtures/scenario-reports-0.5, from legacy/csharp on the same files).
    @Test(arguments: ["demo-town", "aftershock", "bridges", "first-town", "hard-times", "rail", "small-town", "smokestack", "zones-and-bulldozer"])
    func aBuiltInScenarioRunsAsItDidInTheCSharpBuild(id: String) throws {
        let report = try ScenarioRunner().run(Self.catalog.load(id), source: id)
        let expected = try JSON.parse(String(contentsOf: Fixtures.url("scenario-reports-0.5/\(id).json"), encoding: .utf8))
        #expect(report.passed)
        #expect(report.json() == expected)
        if report.json() != expected {
            // The difference is easier to read as text.
            #expect(report.json().text() == expected.text())
        }
    }

    @Test func aChallengeIsJudgedAtItsEndAndSurvivesASave() throws {
        let scenario = try Self.catalog.load("first-town")
        let city = try CitySimulation.begin(scenario)
        #expect(city.name == "First Town")
        var finished: (won: Bool, goals: [GoalReport])?
        city.onEvent = { if case .challengeFinished(let won, let goals) = $0 { finished = (won, goals) } }

        city.run(steps: scenario.ticks / 2)
        let saved = try CityFiles.read(binary: OldSaves.binaryBytes(city)).city
        #expect(saved.challenge?.name == "First Town")
        #expect(saved.challenge?.endStep == city.challenge?.endStep)
        #expect(CityFiles.flatText(saved) == CityFiles.flatText(city))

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
        #expect(CityFiles.flatText(saved) == CityFiles.flatText(city))
    }

    @Test func challengesAreListedAndTestsAreNot() {
        let listed = Self.catalog.challenges().compactMap { $0.scenario?.name }
        #expect(listed.sorted() == ["Aftershock", "First Town", "Hard Times", "Smokestack"])
    }

    private static func scenario(_ fields: String) -> String {
        #"{ "format": "3.0", "name": "Test", "seed": 1, "ends": "1901-01"\#(fields) }"#
    }

    @Test(arguments: [
        (#"{ "format": "2.2", "name": "Old", "seed": 1, "ends": "1901-01" }"#,
         "format: this is format 2.2; this version of CityLimits reads 3.x. A scenario from 0.4 can be opened in 0.5's editor and saved again there."),
        (scenario(#", "cheats": true"#), "cheats: is not a field a scenario has."),
        (scenario(#", "actions": [ { "at": "1902-01", "tool": "Road", "from": { "x": 1, "y": 1 } } ]"#),
         "actions[0].at: 1902-01 is outside the scenario, which runs from 1900-01 to 1901-01."),
        (scenario(#", "actions": [ { "at": "1900-01", "tool": "Highway", "from": { "x": 1, "y": 1 } } ]"#),
         "actions[0].tool: 'Highway' is not one of Road, ZoneResidential, ZoneCommercial, ZoneIndustrial, Bulldoze, CoalPowerPlant, NuclearPowerPlant, PowerLine, FireStation, PoliceStation, Park, Rail, Stadium, Seaport, Airport."),
        (scenario(#", "actions": [ { "at": "1900-01", "tool": "Road", "from": { "x": 5000, "y": 1 } } ]"#),
         "actions[0].from.x: needs a number from -512 to 1023, not 5000."),
        (scenario(#", "actions": [ { "at": "1900-01", "tool": "Road", "from": { "x": 1, "y": 1 }, "expect": "Built:OffTheMap" } ]"#),
         "actions[0].expect: a stroke that was built has no reason, so 'Built:OffTheMap' can never be met."),
        (scenario(#", "checks": [ { "at": "1900-01", "tile": { "x": 500, "y": 1 }, "use": "Road" } ]"#),
         "checks[0].tile: (500, 1) is outside the 120 by 100 map."),
        (scenario(#", "checks": [ { "at": "1900-01", "count": "Road", "fundsEquals": 5 } ]"#),
         "checks[0]: a count check takes only equals, atLeast, or atMost."),
        (scenario(#", "checks": [ { "at": "1900-01", "week": 5, "fundsEquals": 5 } ]"#),
         "checks[0].week: needs a number from 1 to 4, not 5."),
        (scenario(#", "goals": [ { "measure": "Population", "atLeast": 10, "atMost": 5 } ]"#),
         "goals[0]: atLeast 10 is more than atMost 5, so it can never be met."),
        (scenario(#", "events": [ { "at": "1900-06", "disaster": "Fire", "repeat": { "weeks": 10, "times": 10 } } ]"#),
         "events[0].repeat: striking 10 times, 10 weeks apart, runs past the scenario's end, 1901-01."),
        (scenario(#", "city": "town.fcl""#), "seed: a scenario that starts from a saved city takes its seed, map, money, and date from the city, so it can't also have seed."),
    ])
    func aBadScenarioIsRefusedSayingWhere(text: String, message: String) {
        #expect(throws: FormatError(message)) { try ScenarioLoader.parse(json: text) }
    }

    // The built-in scenarios as JSON, format 3.0, as they were before XML.
    @Test(arguments: ["demo-town", "bridges", "rail", "small-town", "zones-and-bulldozer"])
    func aScenarioReadsTheSameFromItsJSON(id: String) throws {
        let json = try ScenarioLoader.load(Fixtures.url("scenarios-3.0/\(id).json"))
        #expect(try json == Self.catalog.load(id))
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
        (#"<goals><goal measure="Population" atLeast="10" atMost="5"/></goals>"#, "line 2, <goal>: atLeast 10 is more than atMost 5, so it can never be met."),
        (#"<events><disaster at="1900-06" kind="Fire"><repeat weeks="10" times="10"/></disaster></events>"#,
         "line 2, <repeat>: striking 10 times, 10 weeks apart, runs past the scenario's end, 1901-01."),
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
        for saved in [
            try CityFiles.read(binary: OldSaves.binaryBytes(city), definitions: scenario.definitions).city,
            try CityFiles.read(flat: CityFiles.flatText(city), definitions: scenario.definitions).city,
        ] {
            #expect(saved.challenge?.actions.map(\.action.zoneType) == ["hotel", nil])
            #expect(CityFiles.flatText(saved) == CityFiles.flatText(city))
        }
        city.run(steps: 2 * CityCalendar.countsPerMonth * CityCalendar.stepsPerCount)
        #expect(city.map[40, 48].zoneType == 1)
        #expect(!CityFiles.flatText(city).contains("strokeTypes"))
    }

    @Test func theCatalogReadsTheNewestKindOfAScenario() throws {
        try Fixtures.withTemporaryFolder { folder in
            let json = scenarioJSON
            try json.write(to: folder.appendingPathComponent("both.json"), atomically: true, encoding: .utf8)
            try json.write(to: folder.appendingPathComponent("old.json"), atomically: true, encoding: .utf8)
            try Self.xml("").write(to: folder.appendingPathComponent("both.xml"), atomically: true, encoding: .utf8)
            try FileManager.default.copyItem(at: Self.builtIn.appendingPathComponent("first-town.scn"), to: folder.appendingPathComponent("all.scn"))
            for type in ["json", "xml"] { try Data().write(to: folder.appendingPathComponent("all.\(type)")) }
            let catalog = ScenarioCatalog(folders: [folder])
            #expect(catalog.ids() == ["demo-town", "all", "both", "old"])
            #expect(try catalog.load("all").name == "First Town")
            #expect(try catalog.load("both").name == "Test" && catalog.load("old").name == "Old one")
            #expect(catalog.challenges().map(\.file.lastPathComponent) == ["all.scn", "both.xml", "old.json"])
        }
    }

    private var scenarioJSON: String { #"{ "format": "3.0", "name": "Old one", "seed": 1, "ends": "1901-01" }"# }

    // The schemas accept what the game writes and ships; needs xmllint, which macOS has and Linux may not.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: "/usr/bin/xmllint")))
    func theSchemasAcceptTheGamesOwnFiles() throws {
        try Fixtures.withTemporaryFolder { folder in
            func check(_ schema: String, _ files: [String]) throws {
                let lint = Process()
                lint.executableURL = URL(fileURLWithPath: "/usr/bin/xmllint")
                let schemas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../docs/schemas").standardized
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
            var scenarios = [try write("demo.xml", DemoTown.text), try write("hotels.xml", Self.hotels)]
            for id in Self.catalog.ids().dropFirst() {
                scenarios.append(try write("\(id).xml", try ScenarioWriter.text(Self.catalog.load(id))))
                let script = Self.builtIn.appendingPathComponent("\(id).xml").path
                if FileManager.default.fileExists(atPath: script) { scenarios.append(script) }
                let challenge = Self.builtIn.appendingPathComponent("\(id).scn")
                if FileManager.default.fileExists(atPath: challenge.path) {
                    let file = try CityContainer.read(CityFiles.readBytes(challenge), as: .challenge)
                    scenarios.append(try write("\(id)-scn.xml", ChallengeFile.text(file)))
                }
            }
            try check("scenario.v1.xsd", scenarios)
            try check("mod.v1.xsd", [try write("mod.xml", #"<mod version="1" id="a" name="A"><description>B</description></mod>"#)])
        }
    }

    @Test func aScenarioCantReadACityOutsideItsFolder() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("escape.json")
            try #"{ "format": "3.0", "name": "Escape", "city": "../elsewhere.fcl", "ends": "1901-01" }"#.write(to: file, atomically: true, encoding: .utf8)
            #expect(throws: FormatError("city: '../elsewhere.fcl' needs to be a file beside the scenario, or in a folder beside it.")) {
                try ScenarioLoader.load(file)
            }
        }
    }

    @Test func goalsAreWordedFromTheirMeasure() {
        #expect(ScenarioGoal.text(.population, atLeast: 2000, atMost: nil) == "Have a population of at least 2,000")
        #expect(ScenarioGoal.text(.crime, atLeast: nil, atMost: 60) == "Keep average crime at most 60")
        #expect(ScenarioGoal.text(.funds, atLeast: -500, atMost: 1000) == "Have funds from -$500 to $1,000")
    }

    @Test func aRunCanStopEarlyButNotBeforeItsLastAction() throws {
        let demo = DemoTown.scenario
        #expect(throws: FormatError.self) { try ScenarioRunner().run(demo, source: "demo-town", ticks: 10) }
        let report = try ScenarioRunner().run(demo, source: "demo-town", ticks: demo.ticks)
        #expect(report.finalTick == demo.ticks)
    }
}
