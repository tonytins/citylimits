import Foundation
import Testing

@testable import CityLimitsCore

struct SavingTests {
    private static let older = FormatError("It's a save from before version 1 of the city file. CityLimits 0.6 opens it, and what it saves opens here.")

    // Saves from before version 1, under their own names and the one a few early ones have, and
    // files that are damaged: a player sees each in the list, and is told why it won't open.
    @Test(arguments: [("Port.cl", older), ("Port.fcl", older), ("Port.ctyx", older), ("Port.CTYX", nil), ("Port.cty", nil)])
    func aFileThatCantBeReadIsListedAndRefusedSayingWhy(name: String, refusal: FormatError?) throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent(name)
            let old = refusal == nil ? Data("not a city".utf8) : try Data(contentsOf: Fixtures.url("port-town-0.5.cl"))
            try old.write(to: file)
            let thrown = #expect(throws: FormatError.self) { try CityFiles.read(file) }
            if let refusal { #expect(thrown == refusal) }
            #expect(CityFiles.list(folder).map(\.name) == ["Port"] && CityFiles.list(folder)[0].isUnreadable)
            #expect(try Data(contentsOf: file) == old)
        }
    }

    // The JSON is for looking into, and a city's copy of it isn't another city.
    @Test func aCityAsJSONIsntListed() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("Port.ctyf")
            try Data("{}".utf8).write(to: file)
            #expect(CityFiles.list(folder).isEmpty)
            #expect(throws: FormatError("The file is a city file as JSON, for looking into. 'citylimits-converter' makes it a city again.")) {
                try CityFiles.read(file)
            }
        }
    }

    @Test func onlyACityFileAndAMicropolisCityAreWritten() {
        Fixtures.withTemporaryFolder { folder in
            for type in ["cl", "fcl", "ctyf"] {
                #expect(throws: FormatError("New.\(type) isn't a city file.")) {
                    try CityFiles.write(SimulationParityTests.scriptedPort(fullSize: true), to: folder.appendingPathComponent("New.\(type)"))
                }
            }
        }
    }

    // A city taken at any step runs on step for step as if it had never stopped: the two are run
    // side by side for a year, compared as they go.
    @Test(arguments: [0, 7, CityCalendar.stepsPerYear + 3, 3 * CityCalendar.stepsPerYear + 5])
    func aRestoredCityRunsOnInStepWithTheOriginal(steps: Int) throws {
        let original = SimulationParityTests.scriptedPort()
        original.run(steps: steps)
        let restored = try CityFiles.restore(snapshot: CityFiles.snapshot(original)).city
        for _ in 0..<8 {
            #expect(CityFiles.snapshot(restored) == CityFiles.snapshot(original))
            for city in [original, restored] { city.run(steps: CityCalendar.stepsPerYear / 8) }
        }
        #expect(SimulationParityTests.hash(restored.map) == SimulationParityTests.hash(original.map))
    }

    @Test func hazardsAndSpritesSurviveASnapshot() throws {
        let city = SimulationParityTests.scriptedTown(nuclear: true)
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        for disaster in Disaster.allCases { city.strike(disaster) }
        #expect(city.hazards.fires.count > 0 && city.hazards.radiation.count > 0)
        #expect(city.menaces.tornado != nil)
        let restored = try CityFiles.restore(snapshot: CityFiles.snapshot(city)).city
        #expect(restored.hazards.fires.count == city.hazards.fires.count)
        #expect(restored.hazards.floods.count == city.hazards.floods.count)
        #expect(restored.hazards.radiation.count == city.hazards.radiation.count)
        #expect(restored.menaces.tornado == city.menaces.tornado)
        #expect(restored.menaces.monster == city.menaces.monster)
        #expect(CityFiles.snapshot(restored) == CityFiles.snapshot(city))
    }

    @Test(arguments: [
        (#""funds": "#, #""cheats": true, "funds": "#, "cheats: is not a field a save has."),
        (#""random": ""#, #""random": "zz"#, "random: needs 16 hexadecimal digits."),
        (#""tick": 100"#, #""tick": 101"#, "cityTime: a city 101 steps old is at count 6, not 6."),
    ])
    func aBadSnapshotIsRefusedSayingWhere(find: String, replace: String, message: String) throws {
        let city = SimulationParityTests.scriptedTown()
        city.run(steps: 100)
        let text = CityFiles.snapshot(city)
        #expect(text.contains(find))
        let broken = text.replacingOccurrences(of: find, with: replace)
        if message.hasPrefix("cityTime") {
            // 101 steps is still count 6, so it loads; one count further is refused.
            #expect(throws: Never.self) { try CityFiles.restore(snapshot: broken) }
            #expect(throws: FormatError("cityTime: a city 116 steps old is at count 7, not 6.")) {
                try CityFiles.restore(snapshot: text.replacingOccurrences(of: find, with: #""tick": 116"#))
            }
        } else {
            #expect(throws: FormatError(message)) { try CityFiles.restore(snapshot: broken) }
        }
    }

    @Test func aMapThatIsntWholeIsRefused() throws {
        let city = SimulationParityTests.scriptedTown()
        let text = CityFiles.snapshot(city).replacingOccurrences(of: "\"map\": {\n    \"width\": 64", with: "\"map\": {\n    \"width\": 2000")
        #expect(throws: FormatError("map.width: needs a number from 1 to 1024, not 2000.")) { try CityFiles.restore(snapshot: text) }
    }

    @Test func filesAreWrittenReadAndListed() throws {
        try Fixtures.withTemporaryFolder { folder in
            let city = SimulationParityTests.scriptedTown(fullSize: true)
            city.rename("Riverton")
            city.run(steps: CityCalendar.stepsPerYear)
            let file = folder.appendingPathComponent(CityFiles.fileName(for: city.name)!)
            let export = folder.appendingPathComponent(CityFiles.fileName(for: city.name, extension: MicropolisImport.fileExtension)!)
            try CityFiles.write(city, to: file)
            try CityFiles.write(city, to: file)
            try CityFiles.write(city, to: export)
            #expect(CityFiles.snapshot(try CityFiles.read(file).city) == CityFiles.snapshot(city))
            let listed = CityFiles.list(folder)
            #expect(listed.count == 2)
            #expect(listed.allSatisfy { $0.name == "Riverton" && $0.funds == city.treasury.funds && $0.date == city.date })
            #expect(throws: FormatError.self) { try CityFiles.read(folder.appendingPathComponent("missing.ctyx")) }
        }
    }

    @Test(arguments: [("Riverton", "Riverton.ctyx"), ("What? No!", "What_ No!.ctyx"), ("CON", "_CON.ctyx"), ("Dots...", "Dots.ctyx")])
    func aCityIsSavedUnderASafeName(name: String, file: String) {
        #expect(CityFiles.fileName(for: name) == file)
    }
}
