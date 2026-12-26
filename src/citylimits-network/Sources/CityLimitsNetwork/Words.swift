import CityLimitsCore
import Foundation

/// The version both sides of a region need to share, as their cities have to play alike: the
/// `major.minor.patch` of a build's whole version.
public func playingVersion(_ version: String) -> String { String(version.prefix { $0 != "+" }) }

/// What a player says once the connection is sealed. `docs/network.md` lists the lines.
public enum PlayerLine: Equatable, Sendable {
    /// Always the first. The code is an invite's, or nil from a player the host already trusts. An
    /// agent has to say it is one.
    case join(version: String, isAgent: Bool, code: String?, name: String)
    /// Asks for an art file the region's rules name.
    case fetch(String)
    case found(Int, RegionLand.Quarter, name: String)
    /// Any city in the region, in place of the one that was open. Only the player's own takes their
    /// commands.
    case open(Int, city: String)
    /// Has no city open from now on.
    case close
    case command(Int, CityCommand)
    /// Something for everyone in the region to read.
    case say(Int, String)
    /// Asks how every city looks just now.
    case look(Int)
    /// Presses a button in a mod's window, in the player's own city.
    case press(Int, mod: String, button: String)
    case bye

    public var line: String {
        switch self {
        case .join(let version, let isAgent, let code, let name): "join \(version) \(isAgent ? "agent" : "person") \(code ?? "-") \(name)"
        case .fetch(let name): "fetch \(name)"
        case .found(let number, let quarter, let name): "found \(number) \(quarter.rawValue) \(name)"
        case .open(let number, let city): "open \(number) \(city)"
        case .close: "close"
        case .command(let number, let command): "do \(number) \(command.line)"
        case .say(let number, let text): "say \(number) \(text)"
        case .look(let number): "look \(number)"
        case .press(let number, let mod, let button): "press \(number) \(mod) \(button)"
        case .bye: "bye"
        }
    }

    public init(line: String) throws(FormatError) {
        var words = Words(line)
        switch words.next() {
        case "join":
            let (version, kind, code) = (words.next(), words.next(), words.next())
            guard !version.isEmpty, kind == "person" || kind == "agent", !code.isEmpty else { throw Words.problem }
            self = .join(version: version, isAgent: kind == "agent", code: code == "-" ? nil : code, name: words.rest)
        case "fetch": self = .fetch(try words.art())
        case "found":
            self = .found(try words.number(), try words.quarter(), name: words.rest)
        case "open": self = .open(try words.number(), city: words.rest)
        case "close" where words.rest.isEmpty: self = .close
        case "do": self = .command(try words.number(), try CityCommand(line: words.rest))
        case "say": self = .say(try words.number(), words.rest)
        case "look":
            self = .look(try words.number())
            guard words.rest.isEmpty else { throw Words.problem }
        case "press":
            let (number, mod, button) = (try words.number(), words.next(), words.rest)
            guard SpecFormat.isValidId(mod), SpecFormat.isValidOrdinanceId(button) else { throw Words.problem }
            self = .press(number, mod: mod, button: button)
        case "bye" where words.rest.isEmpty: self = .bye
        default: throw Words.problem
        }
    }
}

/// What a host says once the connection is sealed.
public enum HostLine: Equatable, Sendable {
    /// The host is being asked whether to trust the player.
    case wait
    /// What the region runs on, as a rules file of so many bytes, which follow as `data`. It's the
    /// first thing a player who's in is told.
    case rules(Int)
    /// An art file that was asked for, of so many bytes, which follow as `data`.
    case art(String, Int)
    /// The host doesn't have that file, or has sent it already.
    case noArt(String)
    /// The region's land, as `RegionLand` writes it in so many bytes, which follow as `data`, with
    /// the seed it grew from and the region's name. It comes before `welcome`.
    case land(seed: Int32, bytes: Int, name: String)
    /// A quarter of the land has a city, by this name. It comes for each before `welcome`, and
    /// again when there's a new one or a new name.
    case settled(RegionLand.Quarter, name: String)
    /// A city someone looked at: its people, and its mayor, if it has one. The first time, what
    /// stands on it follows as `picture`, until there's a byte for every tile, and `changed` is nil.
    /// After that, `changed` is how many tiles aren't as they were, which follow as `tiles`.
    case sight(RegionLand.Quarter, people: Int, mayor: CitySight.Mayor?, changed: Int?)
    case picture(Data)
    case tiles(Data)
    /// The player is in, as what the host has them as, with their city, if they've founded one.
    case welcome(RegionRole, city: String?)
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
    /// What a player said, under the name they go by.
    case said(by: String, RegionRole, String)
    /// Someone who watches is here, by this name. It comes when they arrive, and to a newcomer
    /// for each who's here already.
    case watching(String, RegionRole)
    /// What the host said to everyone.
    case announced(String)
    /// The host gave a city to another player. Both are names to show.
    case elected(String, city: String)
    /// The host cheated in a city.
    case cheated(RegionLand.Quarter, CityCommand)
    /// A mod's script cheated in a city, by the mod's id. It comes once for each script and city while a
    /// region is open, with the first cheat, and to a newcomer too.
    case scriptCheated(RegionLand.Quarter, mod: String, CityCommand)
    /// A mod's script in the open city has a headline, by the mod's id.
    case headline(RegionLand.Quarter, mod: String, String)
    /// A mod's window in the player's own city shows this from now on, or is gone, for nil. Each there is comes
    /// after the city does.
    case window(RegionLand.Quarter, mod: String, ModSheet?)

    /// The most bytes a `data`, `picture`, or `tiles` line carries, in whole base64.
    public static let dataBytes = 6138

    /// Bytes cut into as many as a line carries.
    public static func parts(of bytes: [UInt8]) -> [Data] {
        stride(from: 0, to: bytes.count, by: dataBytes).map { Data(bytes[$0..<min($0 + dataBytes, bytes.count)]) }
    }

    public var line: String {
        switch self {
        case .wait: "wait"
        case .rules(let bytes): "rules \(bytes)"
        case .art(let name, let bytes): "art \(name) \(bytes)"
        case .noArt(let name): "noart \(name)"
        case .land(let seed, let bytes, let name): "land \(seed) \(bytes) \(name)"
        case .settled(let quarter, let name): "settled \(quarter.rawValue) \(name)"
        case .sight(let quarter, let people, let mayor, let changed): "sight \(quarter.rawValue) \(people) \(changed.map(String.init) ?? "whole") \(mayor.map { "\($0.isHere ? "here" : "away") \($0.name)" } ?? "none")"
        case .picture(let data): "picture \(data.base64EncodedString())"
        case .tiles(let data): "tiles \(data.base64EncodedString())"
        case .welcome(let role, let city): "welcome \(role.rawValue) \(city ?? "-")"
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
        // A name may have spaces in it, so its length says where it ends.
        case .said(let name, let role, let text): "said \(role.rawValue) \(name.utf8.count) \(name) \(text)"
        case .watching(let name, let role): "watching \(role.rawValue) \(name)"
        case .announced(let text): "announced \(text)"
        case .elected(let name, let city): "elected \(name.utf8.count) \(name) \(city)"
        case .cheated(let quarter, let command): "cheated \(quarter.rawValue) \(command.line)"
        case .scriptCheated(let quarter, let mod, let command): "scriptcheated \(quarter.rawValue) \(mod) \(command.line)"
        case .headline(let quarter, let mod, let text): "headline \(quarter.rawValue) \(mod) \(text)"
        case .window(let quarter, let mod, let sheet): "window \(quarter.rawValue) \(mod) \(sheet?.json.line() ?? "none")"
        }
    }

    public init(line: String) throws(FormatError) {
        var words = Words(line)
        switch words.next() {
        case "wait": self = .wait
        case "rules": self = .rules(try words.number())
        case "art": self = .art(try words.art(), try words.number())
        case "noart": self = .noArt(try words.art())
        case "land":
            let (seed, bytes) = (Int32(try words.number(in: Int(Int32.min)...Int(Int32.max))), try words.number())
            guard CitySimulation.isValidName(words.rest) else { throw Words.problem }
            self = .land(seed: seed, bytes: bytes, name: words.rest)
        case "settled":
            let quarter = try words.quarter()
            guard CitySimulation.isValidName(words.rest) else { throw Words.problem }
            self = .settled(quarter, name: words.rest)
        case "sight":
            let (quarter, people) = (try words.quarter(), try words.number())
            let changed = try words.changed()
            let (state, name) = (words.next(), words.rest)
            switch state {
            case "none" where name.isEmpty: self = .sight(quarter, people: people, mayor: nil, changed: changed)
            case "here" where CitySimulation.isValidName(name), "away" where CitySimulation.isValidName(name):
                self = .sight(quarter, people: people, mayor: .init(name: name, isHere: state == "here"), changed: changed)
            default: throw Words.problem
            }
        case "picture": self = .picture(try words.data())
        case "tiles": self = .tiles(try words.data())
        case "welcome":
            let (role, city) = (try words.role(), words.rest)
            guard city == "-" || SpecFormat.isValidId(city) else { throw Words.problem }
            self = .welcome(role, city: city == "-" ? nil : city)
        case "no": self = .no(Refusal(text: words.rest))
        case "founded":
            guard SpecFormat.isValidId(words.rest) else { throw Words.problem }
            self = .founded(city: words.rest)
        case "city":
            let city = words.next()
            guard SpecFormat.isValidId(city) else { throw Words.problem }
            self = .city(city, step: try words.number(), save: try words.number(), log: try words.number())
        case "data": self = .data(try words.data())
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
        case "said":
            let (role, name) = (try words.role(), try words.name())
            self = .said(by: name, role, try ChatText.checked(words.rest))
        case "watching":
            let role = try words.role()
            guard role != .mayor, CitySimulation.isValidName(words.rest) else { throw Words.problem }
            self = .watching(words.rest, role)
        case "announced": self = .announced(try ChatText.checked(words.rest))
        case "elected":
            let name = try words.name()
            guard CitySimulation.isValidName(words.rest) else { throw Words.problem }
            self = .elected(name, city: words.rest)
        case "cheated":
            let (quarter, command) = (try words.quarter(), try CityCommand(line: words.rest))
            guard command.isCheat else { throw Words.problem }
            self = .cheated(quarter, command)
        case "scriptcheated":
            let (quarter, mod) = (try words.quarter(), words.next())
            let command = try CityCommand(line: words.rest)
            guard SpecFormat.isValidId(mod), command.isCheat else { throw Words.problem }
            self = .scriptCheated(quarter, mod: mod, command)
        case "headline":
            let (quarter, mod) = (try words.quarter(), words.next())
            guard SpecFormat.isValidId(mod), ModSheet.isLine(words.rest, upTo: ChatText.maxLength) else { throw Words.problem }
            self = .headline(quarter, mod: mod, words.rest)
        case "window":
            let (quarter, mod) = (try words.quarter(), words.next())
            guard SpecFormat.isValidId(mod) else { throw Words.problem }
            self = .window(quarter, mod: mod, words.rest == "none" ? nil : try ModSheet(JSON.parse(words.rest)))
        default: throw Words.problem
        }
    }
}

/// What may be said in a region: a line of text, short enough to read on the ticker.
public enum ChatText {
    public static let maxLength = 200
    // A character can be made of any number of marks.
    private static let maxBytes = 800

    /// The text without the space around it, or nil when it can't be said.
    public static func trimmed(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPlain = !trimmed.unicodeScalars.contains { $0.properties.generalCategory == .control || $0.properties.generalCategory == .lineSeparator || $0.properties.generalCategory == .paragraphSeparator }
        return !trimmed.isEmpty && trimmed.count <= maxLength && trimmed.utf8.count <= maxBytes && isPlain ? trimmed : nil
    }

    static func checked(_ text: String) throws(FormatError) -> String {
        guard trimmed(text) == text else { throw Words.problem }
        return text
    }
}

/// Why a host ended a connection.
public enum Refusal: Hashable, Sendable {
    /// The player's CityLimits isn't the host's version, which this is.
    case version(String)
    /// The host wants the hybrid key exchange, which the player's system doesn't have.
    case hybrid
    /// The player isn't trusted yet, and has no invite that still works.
    case invite
    /// The invite is for an agent and a person used it, or the other way round.
    case role
    /// The host lets no agents in.
    case agents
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
        ("hybrid", .hybrid), ("invite", .invite), ("role", .role), ("agents", .agents), ("name", .name), ("busy", .busy), ("denied", .denied), ("removed", .removed),
        ("replaced", .replaced), ("silent", .silent), ("garbled", .garbled), ("closing", .closing),
    ]

    public var text: String {
        switch self {
        case .version(let version): "version \(version)"
        case .other(let text): text
        default: Self.plain.first { $0.refusal == self }!.word
        }
    }

    init(text: String) {
        var words = Words(text)
        switch words.next() {
        case "version": self = .version(words.rest)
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

    /// A name that comes after its length in bytes.
    mutating func name() throws(FormatError) -> String {
        let count = try number()
        let bytes = left.prefix(count)
        guard let name = String(bytes), name.utf8.count == count, left.dropFirst(count).first == UInt8(ascii: " "), CitySimulation.isValidName(name) else { throw Self.problem }
        left = left.dropFirst(count + 1)
        return name
    }

    mutating func art() throws(FormatError) -> String {
        let name = next()
        guard RulesFile.isArtName(name) else { throw Self.problem }
        return name
    }

    func data() throws(FormatError) -> Data {
        guard let data = Data(base64Encoded: rest) else { throw Self.problem }
        return data
    }

    mutating func role() throws(FormatError) -> RegionRole {
        guard let role = RegionRole(rawValue: next()) else { throw Self.problem }
        return role
    }

    mutating func quarter() throws(FormatError) -> RegionLand.Quarter {
        guard let quarter = RegionLand.Quarter(rawValue: next()) else { throw Self.problem }
        return quarter
    }

    // How many of a city's tiles have changed, or nil for the whole of it.
    mutating func changed() throws(FormatError) -> Int? {
        if left.starts(with: "whole ".utf8) {
            _ = next()
            return nil
        }
        return try number(in: 0...CityPicture.bytes)
    }

    mutating func number(in range: ClosedRange<Int> = 0...Int(Int32.max)) throws(FormatError) -> Int {
        guard let number = Int(next()), range.contains(number) else { throw Self.problem }
        return number
    }
}
