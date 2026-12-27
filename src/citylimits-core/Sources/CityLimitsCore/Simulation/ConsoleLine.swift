/// What someone typed in the developer console: a command of its own, or one for the city. It's more
/// forgiving than the lines a log or a server takes: spaces and capitals don't matter.
public enum ConsoleLine: Hashable, Sendable {
    /// The most months one `run` takes, a hundred years.
    public static let maxMonths = 1200

    case help
    case clear
    case status
    /// Shows the frame rate, or puts it away.
    case frameRate
    /// Allows cheats or not, or, with nothing, asks which.
    case testingCheats(Bool?)
    case run(months: Int)
    /// Ends a run.
    case stop
    case city(CityCommand)

    /// Whether it does what no play could, so it's only taken with cheats allowed.
    public var isCheat: Bool {
        switch self {
        case .run: true
        case .city(let command): command.isCheat
        default: false
        }
    }

    /// Reads a line, or says why it isn't one.
    public init(_ text: String) throws(FormatError) {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first?.lowercased() else { throw FormatError("There's no command.") }
        let values = Array(words.dropFirst())

        func alone(_ line: ConsoleLine) throws(FormatError) -> ConsoleLine {
            guard values.isEmpty else { throw FormatError("'\(first)' takes nothing after it.") }
            return line
        }

        switch first {
        case "help": self = try alone(.help)
        case "clear": self = try alone(.clear)
        case "status": self = try alone(.status)
        case "fps": self = try alone(.frameRate)
        case "stop": self = try alone(.stop)
        case "testingcheats":
            switch values.map({ $0.lowercased() }) {
            case []: self = .testingCheats(nil)
            case ["true"]: self = .testingCheats(true)
            case ["false"]: self = .testingCheats(false)
            default: throw FormatError("'testingcheats' is written: testingcheats true|false")
            }
        case "run":
            guard values.count == 1, let months = Int(values[0]), (1...Self.maxMonths).contains(months) else {
                throw FormatError("'run' is written: run <months, 1 to \(Self.maxMonths)>")
            }
            self = .run(months: months)
        default:
            let known = values.enumerated().map { Self.asWritten($1, at: $0, of: first) }
            self = .city(try CityCommand(line: ([first] + known).joined(separator: " ")))
        }
    }

    // The disasters and tools have capitals in their names, which nobody should have to get right.
    private static func asWritten(_ value: String, at index: Int, of command: String) -> String {
        let names: [String] = switch command {
        case "disaster", "disasters": Disaster.allCases.map(\.fileName) + ["none"]
        case "build" where index == 0: BuildAction.allCases.map(\.fileName)
        case "unlock": TileUse.allCases.compactMap(UnlockSpec.name)
        case "autorenew": ["true", "false"]
        default: []
        }
        return names.first { $0.lowercased() == value.lowercased() } ?? value
    }
}
