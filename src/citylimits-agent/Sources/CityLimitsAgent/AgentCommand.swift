import ArgumentParser
import CityLimitsCore
import CityLimitsNetwork
import Foundation

/// `citylimits-agent`: watches a region, and prints what it sees as JSON.
struct AgentCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "citylimits-agent",
        abstract: "Watches a region of cities, and prints what it sees as JSON.",
        discussion: """
            An agent looks and changes nothing. The region's host has to turn agents on, make an \
            agent's invite, and let it in. After that it goes to the region it joined last.

            What players wrote themselves is under "fromPlayers". docs/agent.md describes the rest.

            Exit codes: 0 done; 1 the region couldn't be reached or read; 2 the command line was wrong.
            """,
        subcommands: [JoinCommand.self, RegionCommand.self, CityReadCommand.self, MapCommand.self, NewsCommand.self, MCPCommand.self])

    @Flag(help: "Print the version.")
    var version = false
}

/// What one of the subcommands does in a region, or before it's in one.
protocol AgentTask: ParsableCommand {
    func carryOut(_ runner: AgentRunner) throws(FormatError)
}

struct JoinCommand: AgentTask {
    static let configuration = CommandConfiguration(commandName: "join", abstract: "Join a region with an agent's invite, once.")

    @Argument(help: ArgumentHelp("The invite from the region's host, in quotes.", valueName: "invite"))
    var invite: String

    @Option(help: ArgumentHelp("What the players see the agent as.", valueName: "name"))
    var name = "Agent"

    func validate() throws {
        guard CitySimulation.isValidName(name) else { throw ValidationError("--name needs 1 to \(CitySimulation.maxNameLength) characters, with no control characters.") }
        do { _ = try Invite(text: invite) } catch { throw ValidationError(error.message) }
    }

    func carryOut(_ runner: AgentRunner) throws(FormatError) {
        let invite = try Invite(text: invite)
        let region = KnownRegion(invite)
        let watch = try RegionWatch(region, runner.folder, code: invite.code, name: name, version: runner.version, log: runner.error)
        try watch.enter { runner.error("Waiting for the host to let the agent in.") }
        try runner.folder.remember(region, name: name)
        runner.output(try watch.region().line())
        watch.leave()
    }
}

struct RegionCommand: AgentTask {
    static let configuration = CommandConfiguration(commandName: "region", abstract: "Print the region's cities and their mayors.")

    func carryOut(_ runner: AgentRunner) throws(FormatError) { runner.output(try runner.read { watch throws(FormatError) in try watch.region() }.line()) }
}

struct CityReadCommand: AgentTask {
    static let configuration = CommandConfiguration(commandName: "city", abstract: "Print how a city is doing: its budget, demand, power, and problems.")

    @OptionGroup var place: QuarterArgument

    func carryOut(_ runner: AgentRunner) throws(FormatError) { runner.output(try runner.read { watch throws(FormatError) in try watch.city(place.quarter) }.line()) }
}

struct MapCommand: AgentTask {
    static let configuration = CommandConfiguration(commandName: "map", abstract: "Print what stands on a city's map, or on part of it, a character a tile.")

    @OptionGroup var place: QuarterArgument
    @Option(help: "The first column.") var x: Int?
    @Option(help: "The first row.") var y: Int?
    @Option(help: "How many columns.") var width: Int?
    @Option(help: "How many rows.") var height: Int?

    func validate() throws {
        do { _ = try MapArea(x: x, y: y, width: width, height: height) } catch { throw ValidationError("--" + error.message) }
    }

    func carryOut(_ runner: AgentRunner) throws(FormatError) {
        let area = try MapArea(x: x, y: y, width: width, height: height)
        runner.output(try runner.read { watch throws(FormatError) in try watch.map(place.quarter, area) }.line())
    }
}

struct NewsCommand: AgentTask {
    static let configuration = CommandConfiguration(
        commandName: "news", abstract: "Print what happens in the region from now on, a line each, until it's stopped.")

    @Argument(help: ArgumentHelp("A city to hear from too.", valueName: "city"))
    var city: String?

    @Option(help: ArgumentHelp("Stop after a time.", valueName: "seconds"))
    var seconds: Double?

    func validate() throws {
        _ = try city.map(QuarterArgument.quarter)
        if let seconds, !(seconds > 0) { throw ValidationError("--seconds needs a number above 0.") }
    }

    func carryOut(_ runner: AgentRunner) throws(FormatError) {
        let quarter = city.flatMap(RegionLand.Quarter.init)
        try runner.read(onNews: { runner.output($0.line()) }) { watch throws(FormatError) in
            if let quarter { try watch.open(quarter) }
            try watch.listen(seconds: seconds)
        }
    }
}

struct MCPCommand: AgentTask {
    static let configuration = CommandConfiguration(
        commandName: "mcp", abstract: "Offer the region to an AI model as MCP tools, over stdin and stdout.",
        discussion: "An MCP client runs this itself. It connects at the first call, stays connected, and ends with its input.")

    func carryOut(_ runner: AgentRunner) throws(FormatError) {
        let (lines, calls) = (Inbox<String?>(), MCPCalls())
        Thread.detachNewThread { [input = runner.input] in
            while let line = input() {
                calls.note(line)
                lines.put(line)
            }
            calls.end()
            lines.put(nil)
        }
        let tools = AgentTools(runner.folder, version: runner.version, calls: calls, log: runner.error)
        let server = MCPServer(tools, calls: calls, version: playingVersion(runner.version))
        while true {
            if let next = lines.next(before: .now() + Self.beatSeconds) {
                guard let line = next else { break }
                if let answer = server.answer(line) { runner.output(answer) }
            }
            tools.idle()
        }
        tools.leave()
    }

    private static let beatSeconds = 0.05
}

struct QuarterArgument: ParsableArguments {
    /// Where a city can be. A region of four has only the corners.
    static let quarters = RegionLand.Quarter.allCases

    @Argument(help: ArgumentHelp("Where the city is: northwest, northeast, southwest, or southeast, and in a region of nine, also north, west, middle, east, or south.", valueName: "city"))
    var city: String

    var quarter: RegionLand.Quarter { RegionLand.Quarter(rawValue: city)! }

    func validate() throws { _ = try Self.quarter(city) }

    static func quarter(_ name: String) throws -> RegionLand.Quarter {
        guard let quarter = quarters.first(where: { $0.rawValue == name }) else {
            throw ValidationError("'\(name)' isn't one of \(quarters.map(\.rawValue).joined(separator: ", ")).")
        }
        return quarter
    }
}

/// The agent's command line, run apart from the program so tests can run it as a script does.
public struct AgentRunner {
    private enum Exit { static let success: Int32 = 0, failure: Int32 = 1, usage: Int32 = 2 }

    let version: String
    let folder: AgentFolder
    /// The next line, or nil at the end. It's called on a thread of its own.
    let input: @Sendable () -> String?
    let output: (String) -> Void
    let error: (String) -> Void

    public init(version: String, folder: AgentFolder, input: @escaping @Sendable () -> String? = { nil }, output: @escaping (String) -> Void, error: @escaping (String) -> Void) {
        (self.version, self.folder, self.input, self.output, self.error) = (version, folder, input, output, error)
    }

    /// Runs the command line, without the program's name, and returns the exit code.
    public func run(_ arguments: [String]) -> Int32 {
        let command: any ParsableCommand
        do {
            command = try AgentCommand.parseAsRoot(arguments)
        } catch let refusal {
            let asked = AgentCommand.exitCode(for: refusal) == .success
            (asked ? output : error)(AgentCommand.fullMessage(for: refusal))
            return asked ? Exit.success : Exit.usage
        }
        guard let task = command as? any AgentTask else {
            if let root = command as? AgentCommand, root.version { output("CityLimits Agent \(version)") } else { output(AgentCommand.helpMessage()) }
            return Exit.success
        }
        do throws(FormatError) {
            try task.carryOut(self)
            return Exit.success
        } catch let problem {
            error("error: \(problem.message)")
            return Exit.failure
        }
    }

    /// Goes to the region, reads from it, and leaves.
    func read<Value>(onNews: ((JSON) -> Void)? = nil, _ work: (RegionWatch) throws(FormatError) -> Value) throws(FormatError) -> Value {
        let (region, name) = try folder.region()
        let watch = try RegionWatch(region, folder, name: name, version: version, log: error)
        watch.onNews = onNews
        defer { watch.leave() }
        try watch.enter()
        return try work(watch)
    }
}
