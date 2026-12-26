import ArgumentParser
import CityLimitsCore
import CityLimitsNetwork
import Foundation

/// `citylimits-server`: opens a region and does what the lines it's given ask, with no window.
struct ServerCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "citylimits-server",
        abstract: "Runs a region of cities with no window.",
        usage: "citylimits-server <folder> [--new [--cities <4 or 9>] [--year <year>] | --new-land | --catch-up] [--seed <seed>] [--mods <folder>] [--listen <port>]",
        discussion: """
            It reads a line of JSON at a time, such as {"do":"status"}, and answers each with one; \
            docs/server.md lists them. Warnings go to stderr. It stops at {"do":"stop"} or the end \
            of its input, and saves every city that isn't in a disaster.

            With --listen, players can join over the network, and the clock runs while any of \
            them are there. It then stops only at {"do":"stop"} or a signal, such as Ctrl+C.

            Exit codes: 0 done; 1 the region couldn't be opened or kept; 2 the command line was wrong.
            """)

    @Argument(help: ArgumentHelp("The region's folder.", valueName: "folder"))
    var folder: String?

    @Flag(help: "Start a new region in the folder.")
    var new = false

    @Option(help: ArgumentHelp("How many cities a new region has room for, 4 or 9 (default 4).", valueName: "count"))
    var cities: Int?

    @Option(help: ArgumentHelp("The year a new region begins in (default \(CityCalendar.startYear)).", valueName: "year"))
    var year: Int?

    @Flag(help: "Move a region from before cities shared a land to new land, and keep the old one beside it.")
    var newLand = false

    @Flag(help: "Run a region's cities up to one date after it was played alone, and keep a copy of it as it was.")
    var catchUp = false

    @Option(help: ArgumentHelp("What the land grows from, with --new or --new-land (default any).", valueName: "seed"))
    var seed: Int32?

    @Option(help: ArgumentHelp("Have the region run on the mods in a folder from now on.", valueName: "folder"))
    var mods: String?

    @Option(help: ArgumentHelp("Let players join on a port. 0 takes any that's free, and says which.", valueName: "port"))
    var listen: Int?

    @Flag(help: "Print the version.")
    var version = false

    var size: RegionLand.Size { cities.flatMap(RegionLand.Size.init) ?? .four }

    func validate() throws {
        if version { return }
        guard folder != nil else { throw ValidationError("name the region's folder.") }
        guard new || cities == nil else { throw ValidationError("--cities only applies with --new.") }
        if let cities, RegionLand.Size(rawValue: cities) == nil { throw ValidationError("--cities needs 4 or 9, not \(cities).") }
        guard new || year == nil else { throw ValidationError("--year only applies with --new.") }
        guard [new, newLand, catchUp].count(where: { $0 }) < 2 else { throw ValidationError("only one of --new, --new-land, and --catch-up can be used.") }
        guard new || newLand || seed == nil else { throw ValidationError("--seed only applies with --new or --new-land.") }
        if let listen, !(0...65535).contains(listen) { throw ValidationError("--listen needs a port from 0 to 65535, not \(listen).") }
        let years = CityCalendar.startYear...CityCalendar.latestStartYear
        if let year, !years.contains(year) { throw ValidationError("--year needs a year from \(years.lowerBound) to \(years.upperBound), not \(year).") }
    }
}

/// The server's command line, run apart from the program so tests can run it as a script does.
public struct ServerRunner {
    private enum Exit { static let success: Int32 = 0, failure: Int32 = 1, usage: Int32 = 2 }

    public var version: String
    /// The game's data with the mods in a folder, or the installed ones for nil, and what there is
    /// to say about them.
    public var definitions: (URL?) -> (definitions: CityDefinitions, problems: [String])
    /// What's wrong with the game's own files, if they're damaged: no region can be run then.
    public var gameProblem = BaseGame.bundled.problem
    /// The next line, or nil at the end. A region that listens calls it on a thread of its own.
    public var input: @Sendable () -> String?
    public var output: (String) -> Void
    public var error: (String) -> Void

    public init(
        version: String, definitions: @escaping (URL?) -> (definitions: CityDefinitions, problems: [String]),
        input: @escaping @Sendable () -> String?, output: @escaping (String) -> Void, error: @escaping (String) -> Void
    ) {
        (self.version, self.definitions, self.input, self.output, self.error) = (version, definitions, input, output, error)
    }

    /// Runs the command line, without the program's name, and returns the exit code.
    public func run(_ arguments: [String]) -> Int32 {
        let command: ServerCommand
        do {
            command = try ServerCommand.parse(arguments)
        } catch let refusal {
            let asked = ServerCommand.exitCode(for: refusal) == .success
            (asked ? output : error)(ServerCommand.fullMessage(for: refusal))
            return asked ? Exit.success : Exit.usage
        }
        guard !command.version, let path = command.folder else {
            output("CityLimits Server \(version)")
            return Exit.success
        }

        let warn = { (line: String) in self.error("warning: \(line)") }
        let folder = URL(fileURLWithPath: path)
        do throws(FormatError) {
            if let gameProblem { throw FormatError(gameProblem) }
            let (definitions, problems) = definitions(nil)
            // A region that keeps its own rules has no use for what's installed.
            if try RegionRules.kept(in: folder) == nil { problems.forEach(warn) }
            let seed = command.seed ?? Int32.random(in: 0...Int32.max)
            if command.new { try Region.create(at: folder, year: command.year ?? CityCalendar.startYear, land: RegionLand(seed: seed, size: command.size)) }
            if command.newLand {
                let old = try Region.moveToNewLand(folder, land: RegionLand(seed: seed), definitions: definitions, warn: warn)
                error("The region is on new land. The old one is kept in \(old.path).")
            } else if Region.needsNewLand(folder) {
                throw FormatError(
                    "The region is from before cities shared a land. Open it with --new-land to move it: its players and settings carry over, and each city's name, funds, taxes, and ordinances, but nothing that was built. The old region is kept beside it.")
            }
            if command.catchUp {
                let copy = try Region.bringTogether(folder, definitions: definitions, warn: warn)
                error("The region's cities are at one date. It's kept as it was in \(copy.path).")
            } else if Region.datesApart(folder) != nil {
                throw FormatError(
                    "The region was played alone, and its cities are at different dates. Open it with --catch-up to run the ones behind up to the latest, with no mayor and no disasters. A copy of it as it is now is kept beside it.")
            }
            if let path = command.mods {
                let modsFolder = URL(fileURLWithPath: path)
                guard (try? modsFolder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { throw FormatError("There's no folder of mods at \(modsFolder.path).") }
                let (chosen, problems) = self.definitions(modsFolder)
                problems.forEach(warn)
                try Region.changeRules(of: folder, to: chosen, installed: definitions, warn: warn)
            }
            let region = try Region(opening: folder, definitions: definitions, warn: warn)
            if let port = command.listen {
                let server = try RegionServer(region, port: port, version: version, output: output, warn: warn) { notice in output(notice.json.line()) }
                try server.run(input: input)
            } else {
                drive(region)
            }
            for id in try region.save() { warn("\(id) is kept as its last save and its log.") }
            return Exit.success
        } catch let problem {
            error("error: \(problem.message)")
            return Exit.failure
        }
    }

    private func drive(_ region: Region) {
        region.onScripts = { id, news in if case .said(let line) = news { self.error("\(id): \(line)") } }
        var console = RegionConsole(region)
        while !console.isDone, let line = input() {
            if !line.allSatisfy(\.isWhitespace) { output(console.answer(line)) }
        }
    }
}
