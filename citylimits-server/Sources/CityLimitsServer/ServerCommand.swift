import ArgumentParser
import CityLimitsCore
import Foundation

/// `citylimits-server`: opens a region and does what the lines it's given ask, with no window.
struct ServerCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "citylimits-server",
        abstract: "Runs a region of cities with no window.",
        usage: "citylimits-server <folder> [--new [--year <year>]] [--listen <port>]",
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

    @Option(help: ArgumentHelp("The year a new region begins in (default \(CityCalendar.startYear)).", valueName: "year"))
    var year: Int?

    @Option(help: ArgumentHelp("Let players join on a port. 0 takes any that's free, and says which.", valueName: "port"))
    var listen: Int?

    @Flag(help: "Print the version.")
    var version = false

    func validate() throws {
        if version { return }
        guard folder != nil else { throw ValidationError("name the region's folder.") }
        guard new || year == nil else { throw ValidationError("--year only applies with --new.") }
        if let listen, !(0...65535).contains(listen) { throw ValidationError("--listen needs a port from 0 to 65535, not \(listen).") }
        let years = CityCalendar.startYear...CityCalendar.latestStartYear
        if let year, !years.contains(year) { throw ValidationError("--year needs a year from \(years.lowerBound) to \(years.upperBound), not \(year).") }
    }
}

/// The server's command line, run apart from the program so tests can run it as a script does.
public struct ServerRunner {
    private enum Exit { static let success: Int32 = 0, failure: Int32 = 1, usage: Int32 = 2 }

    public var version: String
    /// The game's data and the mods every city runs on, and what there is to say about them.
    public var definitions: () -> (definitions: CityDefinitions, problems: [String])
    /// The next line, or nil at the end. A region that listens calls it on a thread of its own.
    public var input: @Sendable () -> String?
    public var output: (String) -> Void
    public var error: (String) -> Void

    public init(
        version: String, definitions: @escaping () -> (definitions: CityDefinitions, problems: [String]),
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
            let (definitions, problems) = definitions()
            problems.forEach(warn)
            if command.new { try Region.create(at: folder, year: command.year ?? CityCalendar.startYear) }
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
        var console = RegionConsole(region)
        while !console.isDone, let line = input() {
            if !line.allSatisfy(\.isWhitespace) { output(console.answer(line)) }
        }
    }
}
