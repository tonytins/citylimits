import CityLimitsCore
import Foundation
import Synchronization
import Testing

@testable import CityLimitsServer

/// A folder of a test's own, removed after it.
final class TemporaryFolder {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-server-\(UUID().uuidString)")

    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }

    deinit { try? FileManager.default.removeItem(at: url) }

    /// The region's folder copied as it is now, which is what a server killed now would leave.
    func copy(of region: Region) throws -> URL {
        let copy = url.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: region.folder, to: copy)
        return copy
    }
}

private final class Warnings {
    var lines: [String] = []
}

private func open(_ folder: URL, _ warnings: Warnings = Warnings()) throws(FormatError) -> Region {
    try Region(opening: folder, definitions: .base, warn: { warnings.lines.append($0) })
}

private func checksums(_ region: Region) -> [String] { region.cities.map { "\($0.id) \($0.city.tickCount) \($0.city.checksum().hex)" } }

struct RegionTests {
    private let temporary = try! TemporaryFolder()

    private func twoCities(year: Int = 1900) throws -> Region {
        let folder = temporary.url.appendingPathComponent("region")
        try Region.create(at: folder, year: year, land: RegionLand(seed: 2000))
        let region = try open(folder)
        try region.found(.northwest, name: "Port Town")
        try region.found(.southeast, name: "Hill Town")
        return region
    }

    private func files(_ folder: URL, _ id: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("cities/\(id)").path).sorted()
    }

    private func command(_ line: String) throws -> CityCommand { try CityCommand(line: line) }

    @Test func aRegionOpensAsItWasWhereverItStopped() throws {
        let region = try twoCities(year: 1950)
        // Through the yearly saves, with commands between and at the same step.
        let script: [(steps: Int, id: String, line: String)] = [
            (0, "northwest", "tax 9"), (5, "southeast", "disasters Fire"), (0, "northwest", "funding 90 80 70"), (700, "northwest", "rename Porto"),
            (64, "southeast", "tax 3"), (900, "southeast", "disasters none"), (31, "northwest", "tax 4"),
        ]
        for (steps, id, line) in script {
            try region.run(steps: steps)
            #expect(try region.perform(command(line), in: id).wasTaken)
            let warnings = Warnings()
            let reopened = try open(temporary.copy(of: region), warnings)
            #expect(checksums(reopened) == checksums(region))
            #expect(reopened.cities.map(\.city.randomDisasters) == region.cities.map(\.city.randomDisasters))
            #expect(reopened.step == region.step && warnings.lines.isEmpty)
        }
        // It goes on the same way too.
        let reopened = try open(temporary.copy(of: region))
        for twin in [region, reopened] { try twin.run(steps: 200) }
        #expect(checksums(reopened) == checksums(region))
        #expect(try files(region.folder, "northwest") == ["3.ctyx", "3.log"])
    }

    @Test func aLineCutShortIsLeftOutAndTheLogGoesOn() throws {
        let region = try twoCities()
        try region.run(steps: 100)
        try region.mark()
        let folder = try temporary.copy(of: region)
        let log = folder.appendingPathComponent("cities/northwest/1.log")
        let handle = try FileHandle(forUpdating: log)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("100 tax 1".utf8))
        try handle.close()
        do {
            let reopened = try open(folder)
            #expect(checksums(reopened) == checksums(region))
            #expect(try reopened.perform(command("tax 2"), in: "northwest").wasTaken)
        }
        #expect(try open(folder).city("northwest").city.budget.taxRate == 2)
    }

    @Test func stoppingDuringASaveLeavesAPairToOpen() throws {
        let region = try twoCities()
        try region.run(steps: 100)
        try region.mark()
        // Between the new log and its save: the old pair is the city.
        let before = try temporary.copy(of: region)
        try Data("half a l".utf8).write(to: before.appendingPathComponent("cities/northwest/2.log"))
        #expect(try checksums(open(before)) == checksums(region))
        // Between the save and clearing the old pair away: the new one is.
        let old = try temporary.copy(of: region).appendingPathComponent("cities/northwest")
        #expect(try region.save() == [])
        let after = try temporary.copy(of: region)
        for name in ["1.ctyx", "1.log"] {
            try FileManager.default.copyItem(at: old.appendingPathComponent(name), to: after.appendingPathComponent("cities/northwest/\(name)"))
        }
        #expect(try checksums(open(after)) == checksums(region))
        #expect(try files(after, "northwest") == ["2.ctyx", "2.log"])
    }

    @Test func aFoundingCutShortIsNoCity() throws {
        let region = try twoCities()
        let folder = try temporary.copy(of: region)
        try FileManager.default.removeItem(at: folder.appendingPathComponent("cities/northwest/1.ctyx"))
        let warnings = Warnings()
        let reopened = try open(folder, warnings)
        #expect(reopened.cities.map(\.id) == ["southeast"] && warnings.lines.count == 1)
        try reopened.found(.northwest, name: "Port Town")
        #expect(checksums(reopened) == checksums(region))
    }

    /// A kill can leave one city's log further along than another's.
    @Test func citiesCatchUpToTheOneFurthestAlong() throws {
        let region = try twoCities()
        let early = try temporary.copy(of: region)
        try region.run(steps: 130)
        try region.mark()
        let folder = try temporary.copy(of: region)
        let log = folder.appendingPathComponent("cities/northwest/1.log")
        try FileManager.default.removeItem(at: log)
        try FileManager.default.copyItem(at: early.appendingPathComponent("cities/northwest/1.log"), to: log)
        #expect(try checksums(open(folder)) == checksums(region))
    }

    @Test func aCityInADisasterIsKeptByItsLog() throws {
        let region = try twoCities()
        var months = 0
        while !region.cities.contains(where: { $0.city.holdsSaving }), months < 1500 {
            try region.run(steps: CityCalendar.stepsPerMonth)
            months += 1
        }
        let struck = region.cities.filter { $0.city.holdsSaving }.map(\.id)
        try #require(!struck.isEmpty, "no disaster struck either city")
        #expect(try region.save() == struck)
        #expect(try checksums(open(temporary.copy(of: region))) == checksums(region))
    }

    @Test func aLogThatCannotBeReplayedStopsTheRegionOpening() throws {
        let region = try twoCities()
        try region.run(steps: 100)
        try region.mark()
        let folder = try temporary.copy(of: region)
        let log = folder.appendingPathComponent("cities/northwest/1.log")
        let text = try String(contentsOf: log, encoding: .utf8)
        // A checksum another version's city would have had.
        try (text + "100 checksum 0123456789abcdef\n").write(to: log, atomically: true, encoding: .utf8)
        let thrown = #expect(throws: FormatError.self) { try open(folder) }
        #expect(thrown?.message.contains("northwest/1.log can't be replayed") == true)
        // Its remedy: the save opens alone, and the city catches up.
        try FileManager.default.removeItem(at: log)
        let warnings = Warnings()
        #expect(try checksums(open(folder, warnings)) == checksums(region))
        #expect(warnings.lines.count == 1)
    }

    @Test func aFolderThatIsNoRegionIsRefused() throws {
        #expect(throws: FormatError.self) { try open(temporary.url) }
        let file = temporary.url.appendingPathComponent("region.json")
        for text in [
            "", "[]", #"{"format":"other","version":1,"year":1900}"#, #"{"format":"citylimits-region","version":5,"year":1900,"cities":4,"seed":1}"#,
            #"{"format":"citylimits-region","version":4,"year":1900,"seed":1}"#, #"{"format":"citylimits-region","version":4,"year":1900,"cities":5,"seed":1}"#,
            #"{"format":"citylimits-region","version":2,"year":-1,"seed":1}"#, #"{"format":"citylimits-region","version":2,"year":1900}"#,
            #"{"format":"citylimits-region","version":2,"year":1900,"seed":2147483648}"#, #"{"format":"citylimits-region","version":1,"year":1900}"#,
        ] {
            try text.write(to: file, atomically: true, encoding: .utf8)
            #expect(throws: FormatError.self, "\(text)") { try open(temporary.url) }
        }
        // A later version may say more.
        try #"{"format":"citylimits-region","version":2,"year":1920,"seed":-5,"motto":"Hi"}"#.write(to: file, atomically: true, encoding: .utf8)
        let region = try open(temporary.url)
        #expect(region.year == 1920 && region.land.seed == -5)
        #expect(throws: FormatError.self) { try Region.create(at: temporary.url, land: RegionLand(seed: 1)) }
    }

    @Test func aRegionKeepsTheLandItWasGiven() throws {
        let folder = temporary.url.appendingPathComponent("shaped")
        let draft = LandDraft(seed: 2000, settings: TerrainSettings(sea: [.west], middle: .lake), region: .four)
        draft.paint(.clear, from: (150, 20), to: (200, 60), size: 7)
        let land = RegionLand(seed: 2000, map: draft.map)
        try Region.create(at: folder, land: land)
        func founded(_ quarter: RegionLand.Quarter) throws -> [TileKind] {
            let region = try open(folder)
            #expect(region.land == land)
            try region.found(quarter, name: "Town")
            let map = try region.city(quarter.rawValue).city.map
            return (0..<100).flatMap { y in (0..<120).map { x in map[x, y].kind } }
        }
        for quarter in [RegionLand.Quarter.northeast, .southwest] {
            let map = land.map(of: quarter)
            #expect(try founded(quarter) == (0..<100).flatMap { y in (0..<120).map { x in map[x, y].kind } })
        }

        // Without its land whole, it says so and isn't grown another.
        let file = folder.appendingPathComponent("land.txt")
        for text in ["", String(land.text.dropFirst(5)), nil] {
            if let text { try text.write(to: file, atomically: true, encoding: .utf8) } else { try FileManager.default.removeItem(at: file) }
            let problem = #expect(throws: FormatError.self) { try open(folder) }
            #expect(problem?.message.contains("land.txt") == true)
        }
        try land.text.write(to: file, atomically: true, encoding: .utf8)
        #expect(try open(folder).cities.count == 2)
    }

    /// Four stays at the version earlier ones read, and they refuse nine.
    @Test func onlyARegionOfNineNeedsTheNewVersion() throws {
        func basics(_ size: RegionLand.Size) throws -> String {
            let folder = temporary.url.appendingPathComponent("\(size)")
            try Region.create(at: folder, land: RegionLand(seed: 2000, size: size))
            _ = try open(folder)
            return try String(contentsOf: folder.appendingPathComponent("region.json"), encoding: .utf8)
        }
        let (four, nine) = (try basics(.four), try basics(.nine))
        #expect(four.contains("\"version\": 3,") && !four.contains("cities"))
        #expect(nine.contains("\"version\": 4,") && nine.contains("\"cities\": 9,"))
    }

    @Test func aRegionOfNineOpensAsItWas() throws {
        let folder = temporary.url.appendingPathComponent("nine")
        try Region.create(at: folder, land: RegionLand(seed: 2000, size: .nine))
        let region = try open(folder)
        for quarter in RegionLand.Quarter.allCases.reversed() { try region.found(quarter, name: "The \(quarter.rawValue)") }
        try region.run(steps: 1)
        #expect(region.cities.map(\.quarter) == RegionLand.Quarter.allCases)
        #expect(try region.city("middle").city.neighbours.nextDoor.mapValues(\.name) == [.north: "The north", .east: "The east", .south: "The south", .west: "The west"])
        #expect(try region.city("southeast").city.neighbours.nextDoor.mapValues(\.name) == [.north: "The east", .west: "The south"])
        #expect(try region.perform(command("tax 9"), in: "middle").wasTaken)
        try region.run(steps: 100)
        try region.mark()
        #expect(try checksums(open(temporary.copy(of: region))) == checksums(region))
    }

    @Test func anOlderRegionStillGrowsItsLand() throws {
        let file = temporary.url.appendingPathComponent("region.json")
        try #"{"format":"citylimits-region","version":2,"year":1900,"seed":2000}"#.write(to: file, atomically: true, encoding: .utf8)
        #expect(try open(temporary.url).land == RegionLand(seed: 2000))
        // Opening gives it an id, and leaves it one that the version it's from can read.
        let kept = try String(contentsOf: file, encoding: .utf8)
        #expect(kept.contains("\"id\"") && kept.contains("\"version\": 2,"))
        #expect(!FileManager.default.fileExists(atPath: temporary.url.appendingPathComponent("land.txt").path))
    }

    @Test func aRegionOpensInOneServerAtATime() throws {
        var region: Region? = try twoCities()
        let folder = region!.folder
        #expect(throws: FormatError("Another server has the region open.")) { try open(folder) }
        region = nil
        #expect(try open(folder).cities.count == 2)
    }

    @Test func aCityFoundedLaterIsOnTheSameClock() throws {
        let region = try twoCities()
        try region.run(steps: 1000)
        try region.mark()
        try region.found(.northeast, name: "New Town")
        let city = try region.city("northeast").city
        #expect(city.tickCount == region.step && city.foundedYear == 1901)
        #expect(city.treasury.funds == CityDefinitions.base.economy.startingFunds)
        #expect(city.randomDisasters == Set(Disaster.allCases))
        #expect(try checksums(open(temporary.copy(of: region))) == checksums(region))
    }
}

struct ServerRunnerTests {
    private let temporary = try! TemporaryFolder()

    private func run(_ arguments: [String], _ lines: [String] = []) -> (code: Int32, output: [String], error: [String]) {
        var (output, error): ([String], [String]) = ([], [])
        let waiting = Mutex(lines[...])
        let runner = ServerRunner(
            version: "test", definitions: { _ in (.base, []) }, input: { waiting.withLock { $0.popFirst() } }, output: { output.append($0) }, error: { error.append($0) })
        let code = runner.run(arguments)
        return (code, output, error)
    }

    @Test func aServerWithDamagedGameFilesOpensNoRegion() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var error: [String] = []
        var runner = ServerRunner(version: "test", definitions: { _ in (.base, []) }, input: { nil }, output: { _ in }, error: { error.append($0) })
        runner.gameProblem = "damaged"
        #expect(runner.run([folder.path, "--new"]) == 1 && error == ["error: damaged"])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    private static let script = [
        #"{"do":"found","city":"northwest","name":"Port Town"}"#, "",
        #"{"do":"command","city":"northwest","command":"tax 9"}"#, #"{"do":"run","steps":800}"#,
        #"{"do":"save"}"#, #"{"do":"status"}"#, #"{"do":"stop"}"#, #"{"do":"status"}"#,
    ]

    @Test func twoRunsOfAScriptAnswerAlike() throws {
        let folders = ["a", "b"].map { temporary.url.appendingPathComponent($0).path }
        let runs = folders.map { run([$0, "--new", "--year", "1920", "--seed", "2000"], Self.script) }
        #expect(runs[0].code == 0 && runs[0].error.isEmpty)
        #expect(runs[0].output == runs[1].output)
        #expect(Array(runs[0].output.prefix(4)) == [
            #"{"ok":true,"step":15360,"date":"1920-01"}"#, #"{"ok":true,"taken":true}"#,
            #"{"ok":true,"step":16160,"date":"1921-01"}"#, #"{"ok":true,"unsaved":[]}"#,
        ])
        // Stopped by 'stop', so the last line is never read.
        #expect(runs[0].output.count == 6)
        let again = run([folders[0]], [#"{"do":"status"}"#])
        #expect(again.code == 0 && again.output == [runs[0].output[4]])
    }

    @Test func aBadLineIsAnsweredWithWhyAndChangesNothing() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let bad = [
            "tax 9", "[]", "{}", #"{"do":"dance"}"#, #"{"do":"run"}"#, #"{"do":"run","steps":-1}"#, #"{"do":"run","steps":100001}"#,
            #"{"do":"run","steps":1,"fast":true}"#, #"{"do":"found","city":"../x","name":"X"}"#,
            #"{"do":"found","city":"northeast","name":""}"#, #"{"do":"found","city":"northeast","name":"X","seed":5}"#,
            #"{"do":"found","city":"northwest","name":"X"}"#, #"{"do":"command","city":"x","command":"tax 9"}"#,
            #"{"do":"command","city":"northwest","command":"cheat"}"#,
            #"{"do":"command","city":"northwest","command":"nextdoor east 5 none Hill"}"#, #"{"do":"command","city":"northwest","command":"receive east 5"}"#,
            #"{"do":"command","city":"northwest","command":"mayor Ann"}"#, String(repeating: " ", count: 9000) + "{}",
        ]
        let status = #"{"do":"status"}"#
        let result = run([folder, "--new"], [Self.script[0], status] + bad + [status])
        #expect(result.code == 0)
        for (line, answer) in zip(bad, result.output.dropFirst(2)) { #expect(answer.hasPrefix(#"{"ok":false,"error":""#), "\(line): \(answer)") }
        #expect(result.output.last == result.output[1])
        // A command the city won't take is answered, as it's no mistake in the line.
        #expect(run([folder], [#"{"do":"command","city":"northwest","command":"tax 99"}"#]).output == [#"{"ok":true,"taken":false,"reason":"taxRateOutOfRange"}"#])
    }

    @Test func aRegionTakesFourCitiesAndRunsOnlyWithSome() {
        let found = (RegionLand.Size.four.quarters.map(\.rawValue) + ["northwest", "middle"]).map { #"{"do":"found","city":"\#($0)","name":"C"}"# }
        let result = run([temporary.url.appendingPathComponent("region").path, "--new"], [#"{"do":"run","steps":1}"#] + found)
        #expect(result.output.map { $0.hasPrefix(#"{"ok":true"#) } == [false, true, true, true, true, false, false])
    }

    @Test func aRegionOfNineRuns() {
        let folder = temporary.url.appendingPathComponent("region").path
        let found = (RegionLand.Quarter.allCases.map(\.rawValue) + ["middle"]).map { #"{"do":"found","city":"\#($0)","name":"C"}"# }
        let result = run([folder, "--new", "--cities", "9", "--seed", "2000"], found + [#"{"do":"run","steps":70}"#])
        #expect(result.output.map { $0.hasPrefix(#"{"ok":true"#) } == Array(repeating: true, count: 9) + [false, true])
    }

    @Test(arguments: [[], ["a", "b"], ["a", "--year", "1920"], ["a", "--new", "--year", "1"], ["a", "--port", "1"], ["a", "--cities", "9"], ["a", "--new", "--cities", "5"], ["a", "--seed", "1"], ["a", "--new", "--new-land"], ["a", "--new", "--seed", "x"]])
    func aWrongCommandLineIsRefused(arguments: [String]) {
        let result = run(arguments)
        #expect(result.code == 2 && result.output.isEmpty && !result.error.isEmpty)
    }

    @Test func versionAndHelpAndAMissingRegion() {
        #expect(run(["--version"]).output == ["CityLimits Server test"])
        #expect(run(["--help"]).code == 0)
        #expect(run([temporary.url.appendingPathComponent("none").path]).code == 1)
    }
}
