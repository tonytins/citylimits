import CityLimitsCore
import Foundation

/// The version both sides of a region need to share, as their cities have to play alike: the
/// `major.minor.patch` of a build's whole version.
public func playingVersion(_ version: String) -> String { String(version.prefix { $0 != "+" }) }

/// What a player says once the connection is sealed. `docs/network.md` lists the lines.
public enum PlayerLine: Equatable, Sendable {
    /// Always the first. The code is an invite's, or nil from a player the host already trusts.
    case join(version: String, definitions: String, code: String?, name: String)
    case found(Int, seed: Int32, name: String)
    case open(Int, city: String)
    case command(Int, CityCommand)
    case bye

    public var line: String {
        switch self {
        case .join(let version, let definitions, let code, let name): "join \(version) \(definitions) \(code ?? "-") \(name)"
        case .found(let number, let seed, let name): "found \(number) \(seed) \(name)"
        case .open(let number, let city): "open \(number) \(city)"
        case .command(let number, let command): "do \(number) \(command.line)"
        case .bye: "bye"
        }
    }

    public init(line: String) throws(FormatError) {
        var words = Words(line)
        switch words.next() {
        case "join":
            let (version, definitions, code) = (words.next(), words.next(), words.next())
            guard !version.isEmpty, !definitions.isEmpty, !code.isEmpty else { throw Words.problem }
            self = .join(version: version, definitions: definitions, code: code == "-" ? nil : code, name: words.rest)
        case "found":
            let (number, seed) = (try words.number(), try words.number(in: Int(Int32.min)...Int(Int32.max)))
            self = .found(number, seed: Int32(seed), name: words.rest)
        case "open": self = .open(try words.number(), city: words.rest)
        case "do": self = .command(try words.number(), try CityCommand(line: words.rest))
        case "bye" where words.rest.isEmpty: self = .bye
        default: throw Words.problem
        }
    }
}

/// What a host says once the connection is sealed.
public enum HostLine: Equatable, Sendable {
    /// The host is being asked whether to trust the player.
    case wait
    /// The player is in, with their city, if they've founded one.
    case welcome(city: String?)
    /// Ends the connection. It may also come before the seal, as a hint nothing vouches for.
    case no(Refusal)
    case founded(city: String)
    /// A city the player opened: the step it's at, and how many bytes its save and its log come
    /// to, which follow as `data`.
    case city(String, step: Int, save: Int, log: Int)
    case data(Data)
    /// What became of the request with that number.
    case took(Int)
    case refused(Int, reason: String)
    /// A command the open city took, at the step it's at.
    case at(Int, CityCommand)
    /// The open city's checksum at a step.
    case check(Int, UInt64)
    /// The clock has come to a step, and every city with it.
    case run(Int)
    case speed(GameSpeed)

    /// The most bytes a `data` line carries, in whole base64.
    public static let dataBytes = 6138

    public var line: String {
        switch self {
        case .wait: "wait"
        case .welcome(let city): "welcome \(city ?? "-")"
        case .no(let refusal): "no \(refusal.text)"
        case .founded(let city): "founded \(city)"
        case .city(let city, let step, let save, let log): "city \(city) \(step) \(save) \(log)"
        case .data(let data): "data \(data.base64EncodedString())"
        case .took(let number): "took \(number)"
        case .refused(let number, let reason): "refused \(number) \(reason)"
        case .at(let step, let command): "at \(step) \(command.line)"
        case .check(let step, let checksum): "check \(step) \(checksum.hex)"
        case .run(let step): "run \(step)"
        case .speed(let speed): "speed \(speed)"
        }
    }

    public init(line: String) throws(FormatError) {
        var words = Words(line)
        switch words.next() {
        case "wait": self = .wait
        case "welcome":
            let city = words.rest
            guard city == "-" || SpecFormat.isValidId(city) else { throw Words.problem }
            self = .welcome(city: city == "-" ? nil : city)
        case "no": self = .no(Refusal(text: words.rest))
        case "founded":
            guard SpecFormat.isValidId(words.rest) else { throw Words.problem }
            self = .founded(city: words.rest)
        case "city":
            let city = words.next()
            guard SpecFormat.isValidId(city) else { throw Words.problem }
            self = .city(city, step: try words.number(), save: try words.number(), log: try words.number())
        case "data":
            guard let data = Data(base64Encoded: words.rest) else { throw Words.problem }
            self = .data(data)
        case "took": self = .took(try words.number())
        case "refused": self = .refused(try words.number(), reason: words.rest)
        case "at": self = .at(try words.number(), try CityCommand(line: words.rest))
        case "check":
            let step = try words.number()
            guard words.rest.utf8.count == 16, words.rest.allSatisfy(\.isHexDigit), let checksum = UInt64(words.rest, radix: 16) else { throw Words.problem }
            self = .check(step, checksum)
        case "run": self = .run(try words.number())
        case "speed":
            guard let speed = GameSpeed.allCases.first(where: { "\($0)" == words.rest }) else { throw Words.problem }
            self = .speed(speed)
        default: throw Words.problem
        }
    }
}

/// Why a host ended a connection.
public enum Refusal: Hashable, Sendable {
    /// The player's CityLimits isn't the host's version, which this is.
    case version(String)
    /// The player's mods or game data aren't the host's. This is the host's mods, as a list to read.
    case mods(String)
    /// The host wants the hybrid key exchange, which the player's system doesn't have.
    case hybrid
    /// The player isn't trusted yet, and has no invite that still works.
    case invite
    case name
    /// Too many people are connected, or waiting.
    case busy
    /// The host said no, or said nothing for too long.
    case denied
    case removed
    /// The same player connected again.
    case replaced
    /// The player went quiet, or said something that isn't in the protocol.
    case silent
    case garbled
    /// The host has stopped.
    case closing
    /// A reason from a newer version.
    case other(String)

    private static let plain: [(word: String, refusal: Refusal)] = [
        ("hybrid", .hybrid), ("invite", .invite), ("name", .name), ("busy", .busy), ("denied", .denied), ("removed", .removed),
        ("replaced", .replaced), ("silent", .silent), ("garbled", .garbled), ("closing", .closing),
    ]

    public var text: String {
        switch self {
        case .version(let version): "version \(version)"
        case .mods(let mods): "mods \(mods)"
        case .other(let text): text
        default: Self.plain.first { $0.refusal == self }!.word
        }
    }

    init(text: String) {
        var words = Words(text)
        switch words.next() {
        case "version": self = .version(words.rest)
        case "mods": self = .mods(words.rest)
        case let word: self = Self.plain.first { $0.word == word }?.refusal ?? .other(String(text.prefix(80)))
        }
    }
}

/// Takes a line apart at its spaces, by bytes, as a name may start with a mark that joins itself
/// to the space before it.
private struct Words {
    static let problem = FormatError("It isn't a line of the protocol.")
    private var left: Substring.UTF8View

    init(_ line: String) { left = line[...].utf8 }

    var rest: String { String(Substring(left)) }

    mutating func next() -> String {
        let word = left.prefix { $0 != UInt8(ascii: " ") }
        left = left[word.endIndex...].dropFirst()
        return String(Substring(word))
    }

    mutating func number(in range: ClosedRange<Int> = 0...Int(Int32.max)) throws(FormatError) -> Int {
        guard let number = Int(next()), range.contains(number) else { throw Self.problem }
        return number
    }
}
