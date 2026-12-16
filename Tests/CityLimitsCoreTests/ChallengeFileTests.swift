import Foundation
import Testing

@testable import CityLimitsCore

/// Challenges in their own file, `.scn` version 1: a city and what's asked of the player, in one.
struct ChallengeFileTests {
    private static let file = ScenarioTests.builtIn.appendingPathComponent("aftershock.scn")

    private static func container() throws -> CityContainer {
        try CityContainer.read(CityFiles.readBytes(file), as: .challenge)
    }

    private static func read(_ xml: String) throws -> Scenario {
        let original = try container()
        let box = try CityBoxes.scenario.box(.object([("xml", .string(xml))]))
        return try ScenarioLoader.read(
            CityContainer(.challenge, body: original.body, boxes: [box] + original.boxes.filter { $0.type != "SCEN" }), file: file)
    }

    // The same challenge as 0.5 had it: JSON, with a 2.0 city beside it. Both run on alike.
    @Test func aBuiltInChallengeIsTheOneItWasMadeFrom() throws {
        let old = try ScenarioLoader.load(Fixtures.url("scenarios-3.0/aftershock.json"))
        var new = try ScenarioLoader.load(Self.file)
        #expect(new.cityFile == Self.file)
        new.cityFile = old.cityFile
        #expect(new == old)

        new.cityFile = Self.file
        let cities = [try CitySimulation.begin(old), try CitySimulation.begin(new)]
        for _ in 0..<3 {
            #expect(CityFiles.flatText(cities[0]) == CityFiles.flatText(cities[1]))
            for city in cities { city.run(steps: CityCalendar.stepsPerYear) }
        }
    }

    @Test func aChallengeFromASeedHasTheCityItWouldGrow() throws {
        let old = try ScenarioLoader.load(Fixtures.url("scenarios-3.0/first-town.json"))
        let new = try ScenarioLoader.load(ScenarioTests.builtIn.appendingPathComponent("first-town.scn"))
        #expect(CityFiles.flatText(try CitySimulation.begin(new)) == CityFiles.flatText(try CitySimulation.begin(old)))
    }

    // Its own definitions, strokes, and checks go with it.
    @Test func aChallengeKeepsAllItsXMLHolds() throws {
        let scenario = try ScenarioLoader.parse(ScenarioTests.hotels)
        let container = try ChallengeFile.container(scenario, city: ScenarioRunner.start(scenario))
        #expect(container.boxes.first?.type == "SCEN" && container.boxes.first?.isCritical == true)
        var back = try ScenarioLoader.read(CityContainer.read(container.encoded(), as: .challenge), file: URL(fileURLWithPath: "/hotels.scn"))
        back.cityFile = nil
        #expect(back == scenario)
        let mirror = try CityMirror.json(container, shapes: CityBoxes.shapes(of: .challenge))
        #expect(try CityMirror.file(mirror, shapes: CityBoxes.shapes(of: .challenge)) == container)
    }

    // A city that was being played as another challenge starts this one afresh.
    @Test func aChallengeUnderWayIsLeftOutOfTheFile() throws {
        let scenario = try ScenarioLoader.load(Self.file)
        let city = try CitySimulation.begin(scenario)
        #expect(try city.file()["CHAL"] != nil)
        #expect(try ChallengeFile.container(scenario, city: city)["CHAL"] == nil)
    }

    @Test(arguments: ["seed=\"5\"", "funds=\"5\"", "start=\"1950\""])
    func itsXMLCantSayWhatItsCityDoes(attribute: String) throws {
        #expect(throws: FormatError.self) { try Self.read("<scenario version=\"1\" name=\"Two\" ends=\"1930-01\" \(attribute)/>") }
        _ = try Self.read("<scenario version=\"1\" name=\"One\" ends=\"1930-01\"/>")
    }

    @Test func itsXMLCantNameAnotherCity() {
        #expect(throws: FormatError("line 1, <scenario> city: a challenge's city is in its own file, so it can't name another.")) {
            try Self.read("<scenario version=\"1\" name=\"Two\" ends=\"1930-01\" city=\"other.ctyx\"/>")
        }
    }

    @Test func aFileThatIsntAChallengeIsRefused() throws {
        let original = try Self.container()
        try Fixtures.withTemporaryFolder { folder in
            func load(_ bytes: [UInt8]) throws -> Scenario {
                let file = folder.appendingPathComponent("a.scn")
                try Data(bytes).write(to: file)
                return try ScenarioLoader.load(file)
            }
            // SimCity 2000's scenarios share the extension, and start as IFF files do.
            #expect(throws: FormatError("The file isn't a CityLimits challenge, or it's damaged.")) {
                try load(Array("FORM".utf8) + Array(repeating: 0, count: 40_000))
            }
            let city = try CityContainer(.city, body: original.body, boxes: original.boxes.filter { $0.type != "SCEN" })
            #expect(throws: FormatError("The file is a CityLimits city, not a challenge.")) { try load(city.encoded()) }
            let empty = try CityContainer(.challenge, body: original.body, boxes: city.boxes)
            #expect(throws: FormatError("The file is missing its SCEN part, which says what the challenge is.")) { try load(empty.encoded()) }
            var damaged = original.encoded()
            damaged[damaged.count / 2] ^= 0x55
            #expect(throws: FormatError.self) { try load(damaged) }
        }
        // A challenge's part makes no sense in a city, which refuses it as it would any critical one.
        let confused = try CityContainer(.city, body: original.body, boxes: original.boxes)
        #expect(throws: FormatError.self) { try CityFiles.read(binary: confused.encoded()) }
    }

    @Test func aNewerVersionsPartsAreKeptByTheEditor() throws {
        try Fixtures.withTemporaryFolder { folder in
            let original = try Self.container(), newer = try CityContainer.Box(type: "WTHR", flags: 0, contents: [1, 2, 3])
            let file = folder.appendingPathComponent("Aftershock.scn")
            try Data(CityContainer(.challenge, body: original.body, boxes: original.boxes + [newer]).encoded()).write(to: file)
            let edit = try ScenarioEdit.open(file, saveFolder: folder)
            let city = try edit.openCity()
            #expect(edit.notes == ["A newer CityLimits saved this challenge with parts this version doesn't use (WTHR). They're kept when you save it."])
            try edit.save(city)
            #expect(try CityContainer.read(CityFiles.readBytes(file), as: .challenge)["WTHR"] == newer)
        }
    }

    // An older scenario saved by the editor becomes a .scn, its own files left as they were.
    @Test func theEditorSavesAnOldScenarioAsAChallenge() throws {
        try Fixtures.withTemporaryFolder { folder in
            for name in ["aftershock.json", "aftershock.ctyf"] {
                try FileManager.default.copyItem(at: Fixtures.url("scenarios-3.0/\(name)"), to: folder.appendingPathComponent(name))
            }
            let edit = try ScenarioEdit.open(folder.appendingPathComponent("aftershock.json"), saveFolder: folder)
            let city = try edit.openCity()
            #expect(!edit.hasChanges(city))
            try edit.save(city)
            #expect(!edit.hasChanges(city))
            #expect(try Set(FileManager.default.contentsOfDirectory(atPath: folder.path)) == ["aftershock.json", "aftershock.ctyf", "Aftershock.scn"])
            #expect(try ScenarioEdit.open(edit.file, saveFolder: folder).scenario.goals == edit.scenario.goals)
        }
    }

    // A city on fire, or of a size a file can't hold, isn't saved, and what was there stays.
    @Test func aChallengeThatCantBeSavedLeavesTheFileAlone() throws {
        try Fixtures.withTemporaryFolder { folder in
            let edit = try ScenarioEdit.new(name: "River Run", seed: 7, saveFolder: folder)
            let city = try edit.openCity()
            try edit.save(city)
            let before = try Data(contentsOf: edit.file)
            #expect(city.strike(.fire))
            #expect(throws: FormatError("The city can't be saved during a disaster.")) { try edit.save(city) }
            #expect(try Data(contentsOf: edit.file) == before)

            let small = try ScenarioLoader.parse("<scenario version=\"1\" name=\"Small\" seed=\"1\" ends=\"1901-01\"><map width=\"64\" height=\"64\"/></scenario>")
            let other = ScenarioEdit(scenario: small, file: folder.appendingPathComponent("small.xml"), saveFolder: folder)
            #expect(throws: FormatError("A saved city is 120 by 100 tiles, and this one is 64 by 64.")) { try other.save(other.openCity()) }
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["River Run.scn"])
        }
    }

    @Test func aScenarioConvertsToAChallengeAndToJSONAndBack() throws {
        try Fixtures.withTemporaryFolder { folder in
            func at(_ name: String) -> URL { folder.appendingPathComponent(name) }
            try DemoTown.text.write(to: at("demo.xml"), atomically: true, encoding: .utf8)
            #expect(try CityFiles.convert(at("demo.xml"), to: at("demo.scn")).isEmpty)
            let (script, challenge) = (try ScenarioRunner().run(DemoTown.scenario, source: "a"), try ScenarioRunner().run(ScenarioLoader.load(at("demo.scn")), source: "a"))
            #expect(challenge.passed && challenge.json() == script.json())
            _ = try CityFiles.convert(at("demo.scn"), to: at("demo.ctyf"))
            _ = try CityFiles.convert(at("demo.ctyf"), to: at("again.scn"))
            #expect(try Data(contentsOf: at("again.scn")) == Data(contentsOf: at("demo.scn")))
            #expect(throws: FormatError("demo.scn is a challenge, not a city.")) { try CityFiles.convert(at("demo.scn"), to: at("a.ctyx")) }
            #expect(throws: FormatError.self) { try CityFiles.convert(Fixtures.url("Bridgeport.cty"), to: at("a.scn")) }
        }
    }
}
