import CityLimitsCommands
import CityLimitsText
import CityLimitsFiles
import Foundation
import Logging
import Testing

@testable import CityLimitsCore

struct MicropolisImportTests {
    // Bridgeport, a city Tony Bark built, in Micropolis' format. The C# build imported it
    // too, and a year on it was at step 3888 with these funds, people, and map.
    @Test func bridgeportImportsAsItDidInTheCSharpBuild() throws {
        let imported = try CityFiles.read(Fixtures.bridgeport, definitions: .base.withoutUpkeep)
        #expect(imported.notes.isEmpty)
        let city = imported.city
        city.run(steps: CityCalendar.stepsPerYear)
        #expect(city.name == "Bridgeport")
        #expect(city.tickCount == 3888)
        #expect(city.treasury.funds == 9946)
        #expect(city.census.cityPopulation == 4400)
        #expect(SimulationParityTests.hash(city.map) == 0xA0E7_C265_2EA4_8F64)
    }

    @Test func aFileOfTheWrongSizeIsRefused() {
        #expect(throws: FormatError("A Micropolis city is 27120 bytes, or 27248 with a header, not 10.")) {
            try MicropolisImport.read(Array(repeating: 0, count: 10), name: "Tiny")
        }
    }

    // A fire in a shop, smoke from a chimney, a road with traffic, a flooded tile, and buildings
    // that can't stand: one on the map's edge, one over another, and a part with no centre.
    @Test func aCityInTroubleOpensAsItIsWithItsBrokenBuildingsCleared() throws {
        var map = Array(repeating: 0, count: 12000)
        func put(_ x: Int, _ y: Int, _ number: Int) { map[y * 120 + x] = number }
        for (dy, row) in [[441, 442, 443], [444, 445, 446], [447, 448, 449]].enumerated() {
            for (dx, number) in row.enumerated() { put(10 + dx, 10 + dy, number) }
        }
        put(10, 10, 58)
        put(12, 12, 45)
        put(11, 10, 900)
        put(20, 20, 82)
        put(30, 30, 49)
        put(0, 50, 427)
        put(13, 11, 616)
        put(40, 40, 423)
        let empty = Array(repeating: Array(repeating: 0, count: 240), count: 6)
        let loaded = try MicropolisImport.read(MicropolisBody(histories: empty, settings: Array(repeating: 0, count: 120), map: map).encoded(), name: "Trouble")
        let city = loaded.city
        #expect(loaded.notes == ["3 tiles of broken buildings became bare ground."])
        #expect(city.hazards.isBurning(10, 10) && city.hazards.isFlooded(30, 30))
        #expect(city.map[12, 12] == TileState(.rubble))
        #expect(city.map[11, 11].use == .commercial && city.map[11, 11].development == 2)
        #expect(city.map[11, 10] == TileState(.grass, .commercial, zonePart: 1))
        #expect(city.map[20, 20] == TileState(.grass, .road) && city.traffic.level(20, 20) == .none)
        for (x, y) in [(0, 50), (13, 11), (40, 40)] { #expect(city.map[x, y] == .grass) }
        #expect(city.budget.roadFunding == CityBudget.fullFunding)
        city.run(steps: 100)
    }

    @Test func aBlankFileImportsAsBareGround() throws {
        let city = try MicropolisImport.read(Array(repeating: 0, count: MicropolisImport.fileBytes), name: "  ").city
        #expect(city.name == "Micropolis city")
        #expect(city.map.width == 120 && city.map[60, 50] == .grass)
    }
}

/// Runs the command line as a script would, keeping what it writes.
final class Console {
    var output: [String] = []
    var error: [String] = []

    func runner(folders: GameFolders) -> CommandLineRunner {
        CommandLineRunner(
            version: "0.6.100-test", folders: folders, builtInScenarios: ScenarioTests.builtIn, text: .english,
            output: { self.output.append($0) }, error: { self.error.append($0) })
    }
}

struct CommandLineTests {
    // The version, the help, and the window don't need a city, and the window says what's wrong itself.
    @Test func damagedGameFilesStopWhatNeedsACity() {
        func run(_ line: String) -> (Invocation, Console) {
            let console = Console()
            var runner = console.runner(folders: .beside(FileManager.default.temporaryDirectory))
            runner.gameProblem = "damaged"
            return (runner.run(line.split(separator: " ").map(String.init)), console)
        }
        for line in ["--headless", "scenario demo-town --headless", "challenge a.xml b.scn"] {
            let (invocation, console) = run(line)
            #expect(invocation == .exit(ExitCode.failure) && console.error == ["error: damaged"] && console.output.isEmpty)
        }
        #expect(run("--version").0 == .exit(ExitCode.success) && run("scenario list").0 == .exit(ExitCode.success) && run("").0 == .window(seed: nil))
    }

    @Test func challengeWritesAFileAndReplacesOneOnlyWhenTold() throws {
        try Fixtures.withTemporaryFolder { folder in
            let source = folder.appendingPathComponent("demo.xml"), file = folder.appendingPathComponent("demo.scn").path
            try DemoTown.text.write(to: source, atomically: true, encoding: .utf8)
            func challenge(_ arguments: [String]) -> (Invocation, Console) {
                let console = Console()
                return (console.runner(folders: .beside(folder)).run(["challenge"] + arguments), console)
            }
            let (done, console) = challenge([source.path, file])
            #expect(done == .exit(ExitCode.success) && console.error.isEmpty && console.output == ["Wrote \(file)"])
            #expect(try ScenarioLoader.load(URL(fileURLWithPath: file)).name == DemoTown.scenario.name)
            let (again, refused) = challenge([source.path, file])
            #expect(again == .exit(ExitCode.failure) && refused.error == ["error: \(file) is already there; --replace writes over it."])
            #expect(challenge([source.path, file, "--replace"]).0 == .exit(ExitCode.success))
        }
    }

    private func run(_ arguments: String, in folder: URL = FileManager.default.temporaryDirectory) -> (Invocation, Console) {
        let console = Console()
        let invocation = console.runner(folders: .beside(folder)).run(arguments.split(separator: " ").map(String.init))
        return (invocation, console)
    }

    @Test(arguments: [
        ("", Invocation.window(seed: nil)),
        ("--seed 42", .window(seed: 42)),
        ("--help", .exit(ExitCode.success)),
        ("--version", .exit(ExitCode.success)),
        ("--ticks 5", .exit(ExitCode.usage)),
        ("--frobnicate", .exit(ExitCode.usage)),
        ("--seed lots", .exit(ExitCode.usage)),
        ("--headless --ticks 200000", .exit(ExitCode.usage)),
        ("build", .exit(ExitCode.usage)),
        ("scenario demo-town", .exit(ExitCode.usage)),
        ("scenario Demo_Town --headless", .exit(ExitCode.usage)),
        ("scenario demo-town --file x.json --headless", .exit(ExitCode.usage)),
        ("scenario list --json", .exit(ExitCode.usage)),
        ("challenge a.xml", .exit(ExitCode.usage)),
        ("challenge a.xml b.scn --seed 5", .exit(ExitCode.usage)),
        ("challenge no-such-scenario.xml b.scn", .exit(ExitCode.failure)),
        ("convert a.ctyx b.cty", .exit(ExitCode.usage)),
        ("scenario no-such-thing --headless", .exit(ExitCode.failure)),
        ("scenario demo-town --headless --ticks 10", .exit(ExitCode.usage)),
        ("--seed -5", .window(seed: -5)),
        ("--seed 5000000000", .exit(ExitCode.usage)),
        ("--seed 1 --seed 2", .exit(ExitCode.usage)),
        ("scenario list --ticks 5", .exit(ExitCode.usage)),
        ("scenario list --headless", .exit(ExitCode.success)),
        ("scenario --help", .exit(ExitCode.success)),
        ("scenario demo-town extra --headless", .exit(ExitCode.usage)),
    ])
    func theCommandLineIsChecked(arguments: String, expected: Invocation) {
        #expect(run(arguments).0 == expected)
    }

    @Test func helpGoesToStdoutAndARefusalToStderr() {
        let (_, help) = run("--help")
        #expect(help.output.joined().contains("USAGE: citylimits"))
        #expect(help.output.joined().contains("Exit codes: 0 done"))
        #expect(help.error.isEmpty)
        let (_, refused) = run("--frobnicate")
        #expect(refused.output.isEmpty)
        #expect(refused.error.joined().contains("--frobnicate"))
        let (_, checked) = run("--ticks 5")
        #expect(checked.error.first == "Error: --ticks only applies with --headless; the window runs until it is closed.")
    }

    @Test func theVersionIsPrinted() {
        #expect(run("--version").1.output == ["CityLimits 0.6.100-test"])
    }

    @Test func scenariosAreListed() {
        let (invocation, console) = run("scenario list")
        #expect(invocation == .exit(ExitCode.success))
        #expect(console.output.first == "demo-town                Demo town")
        #expect(console.output.contains("first-town               First Town (a challenge)"))
    }

    @Test func aScenarioWritesItsReportAsJSONAndItsLogElsewhere() throws {
        let (invocation, console) = run("scenario first-town --headless --json")
        #expect(invocation == .exit(ExitCode.success))
        #expect(console.output.count == 1)
        let report = try JSON.parse(console.output[0])
        let expected = try JSON.parse(String(contentsOf: Fixtures.url("scenario-reports-0.5/first-town.json"), encoding: .utf8))
        #expect(report == expected)
        #expect(console.error.last?.hasPrefix("Scenario passed:") == true)
    }

    @Test func aFailedCheckExitsWithThree() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("wrong.xml")
            try #"<scenario version="1" name="Wrong" seed="1" ends="1900-02"><checks><funds at="1900-02" equals="1"/></checks></scenario>"#
                .write(to: file, atomically: true, encoding: .utf8)
            let (invocation, console) = run("scenario --file \(file.path) --headless")
            #expect(invocation == .exit(ExitCode.checksFailed))
            #expect(console.output.contains { $0.hasPrefix("warning: check 0 at 1900-02, tick 64: FAILED, expected funds equal 1") })
        }
    }

    // The same run as the C# build's `citylimits --headless --ticks 1536`, whose last line this is but
    // for the money: a city starts with $5,000 more now, and paid $61 for its plant.
    @Test func aHeadlessRunGrowsTheDemoTownAsTheCSharpBuildDid() {
        Fixtures.withTemporaryFolder { folder in
            let (invocation, console) = run("--headless --ticks 1536", in: folder)
            #expect(invocation == .exit(ExitCode.success))
            #expect(console.output.contains("Built a coal plant, a power line, a road, and three zones at 70, 43"))
            #expect(console.output.last == "Headless run finished: 1536 ticks, 1902-01, 9 road tiles, 3 zones, 2 developed, $21499")
            // It wrote the base game's files for this build, and played with them.
            #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("common/zones/zones.xml").path))
        }
    }
}

struct DebugSwitchTests {
    @Test func theLogLevelIsReadFromTheEnvironment() {
        #expect(DebugSwitches(environment: [:]).logLevel == .info)
        let debug = DebugSwitches(environment: ["CITYLIMITS_LOG_LEVEL": "DEBUG"])
        #expect(debug.logLevel == .debug)
        #expect(debug.problems.isEmpty)
    }

    @Test func aLevelItCantTakeIsSaidNotIgnored() {
        let switches = DebugSwitches(environment: ["CITYLIMITS_LOG_LEVEL": "loud"])
        #expect(switches.logLevel == .info)
        #expect(switches.problems == ["CITYLIMITS_LOG_LEVEL is 'loud', not one of trace, debug, info, notice, warning, error, critical, so the log stays at info."])
    }

    @Test func theScreensSnapshotGoesWhereTheSwitchSays() {
        #expect(DebugSwitches(environment: [:]).uiSnapshot == nil)
        let switches = DebugSwitches(environment: ["CITYLIMITS_UI_SNAPSHOT": "/tmp/checks/../screen.json"])
        #expect(switches.uiSnapshot?.path == "/tmp/screen.json")
        #expect(switches.problems.isEmpty)
    }

    @Test func anEmptySnapshotPathIsSaidNotIgnored() {
        let switches = DebugSwitches(environment: ["CITYLIMITS_UI_SNAPSHOT": " "])
        #expect(switches.uiSnapshot == nil)
        #expect(switches.problems == ["CITYLIMITS_UI_SNAPSHOT is empty, so no snapshot is written."])
    }
}

struct GameFolderTests {
    @Test func aPortableCopyKeepsEverythingBesideIt() throws {
        try Fixtures.withTemporaryFolder { folder in
            try "{}".write(to: folder.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
            let folders = GameFolders.detect(programFolder: folder, environment: ["HOME": "/home/someone"])
            #expect(folders.isPortable)
            #expect(folders.citiesFolder == folder.appendingPathComponent("Cities"))
        }
    }

    @Test func theDesktopsFoldersAreUsedOtherwise() throws {
        try Fixtures.withTemporaryFolder { folder in
            let config = folder.appendingPathComponent("config")
            try FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
            try #"XDG_DOCUMENTS_DIR="$HOME/Dokumente""#.write(to: config.appendingPathComponent("user-dirs.dirs"), atomically: true, encoding: .utf8)
            let folders = GameFolders.detect(programFolder: folder, environment: ["HOME": "/home/someone", "XDG_CONFIG_HOME": config.path])
            #expect(!folders.isPortable)
            #expect(folders.citiesFolder.path == "/home/someone/Dokumente/CityLimits/Cities")
            #expect(folders.commonFolder == config.appendingPathComponent("CityLimits/common"))
            let plain = GameFolders.detect(programFolder: folder, environment: ["HOME": "/home/someone"])
            #expect(plain.modsFolder.path == "/home/someone/Documents/CityLimits/Mods")
            #expect(plain.settingsFile.path == "/home/someone/.config/CityLimits/settings.json")
        }
    }

    @Test func messagesRepeatAtMostOnceAYear() {
        var filter = CityMessageFilter()
        let passed = [(CityMessage.needPower, 0), (.needPower, 47), (.needPower, 48), (.highCrime, 49)].map { filter.shouldPass($0.0, cityTime: $0.1) }
        #expect(passed == [true, false, true, true])
    }
}
