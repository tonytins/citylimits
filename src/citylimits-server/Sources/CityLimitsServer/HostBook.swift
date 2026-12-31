import CityLimitsCore
import CityLimitsNetwork
import Foundation

/// What a host keeps between runs, in the region's folder: their settings, who they trust, and
/// the invites nobody has been let in with yet.
struct HostBook: Equatable {
    /// Someone the host trusts, known by their identity's fingerprint.
    struct Player: Equatable {
        let fingerprint: String
        var name: String
        var role = RegionRole.mayor
        var city: String?
    }

    struct Invitation: Equatable {
        /// `Invite.mark` of the code, so reading the file isn't enough to join with it.
        let mark: String
        /// What whoever uses it is let in as.
        var role = RegionRole.mayor
        /// The first to use it, and the only one who may from then on.
        var fingerprint: String?
    }

    static let fileName = "host.json"
    private static let formatName = "citylimits-host"
    private static let formatVersion = 1
    static let maxInvitations = 16

    var speed = GameSpeed.normal
    /// Which disasters may strike a city whose player is here.
    var disasters = Set(Disaster.allCases)
    var requiresHybrid = false
    var agents = AgentAccess.off
    /// Everyone who's trusted, those who only watch too.
    var players: [Player] = []
    var invitations: [Invitation] = []

    init() {}

    /// The book kept in the folder of a region that size, or a new one when there's none.
    static func open(in folder: URL, of size: RegionLand.Size) throws(FormatError) -> HostBook {
        let file = folder.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: file.path) else { return HostBook() }
        do throws(FormatError) {
            guard let data = try? Data(contentsOf: file) else { throw FormatError("It couldn't be read.") }
            return try HostBook(text: String(decoding: data, as: UTF8.self), size: size)
        } catch {
            throw FormatError("\(file.path): \(error.message)")
        }
    }

    init(text: String, size: RegionLand.Size) throws(FormatError) {
        var fields = try JSONFields(JSON.parse(text), at: "")
        guard try fields.string("format") == Self.formatName else { throw FormatError("It isn't what a City Limits host keeps.") }
        let version = try fields.requiredInt("version")
        guard version == Self.formatVersion else { throw FormatError("It's version \(version), and this City Limits reads version \(Self.formatVersion).") }
        speed = try GameSpeed.named(fields.requiredString("speed"), at: "speed")
        disasters = try Self.disasters(fields.requiredString("disasters"))
        guard let requires = try fields.bool("requiresHybrid") else { throw FormatError("requiresHybrid: is required.") }
        requiresHybrid = requires
        if let name = try fields.string("agents") { agents = try AgentAccess.named(name, at: "agents") }
        for (index, item) in try fields.requiredArray("players").enumerated() { try addPlayer(item, at: "players[\(index)]") }
        for (index, item) in (try fields.array("spectators") ?? []).enumerated() { try addPlayer(item, at: "spectators[\(index)]", isWatching: true) }
        for role in RegionRole.allCases {
            let most = size.most(role)
            guard players.count(where: { $0.role == role }) <= most else { throw FormatError("\(role == .mayor ? "players" : "spectators"): a region has at most \(most) \(role.rawValue)s.") }
        }
        for (index, item) in try fields.requiredArray("invites").enumerated() { try addInvitation(item, at: "invites[\(index)]") }
        for (index, item) in (try fields.array("spectatorInvites") ?? []).enumerated() { try addInvitation(item, at: "spectatorInvites[\(index)]", isWatching: true) }
    }

    private mutating func addPlayer(_ item: JSON, at path: String, isWatching: Bool = false) throws(FormatError) {
        var player = try JSONFields(item, at: path)
        let fingerprint = try player.requiredString("player")
        guard Self.isHash(fingerprint), !players.contains(where: { $0.fingerprint == fingerprint }) else {
            throw FormatError("\(player.at("player")): needs 64 hexadecimal digits that no other player has.")
        }
        let name = try player.requiredString("name")
        if isWatching {
            players.append(Player(fingerprint: fingerprint, name: name, role: try Self.watcher(&player)))
        } else {
            players.append(Player(fingerprint: fingerprint, name: name, city: try player.string("city")))
        }
    }

    private mutating func addInvitation(_ item: JSON, at path: String, isWatching: Bool = false) throws(FormatError) {
        var invite = try JSONFields(item, at: path)
        let mark = try invite.requiredString("code")
        guard Self.isHash(mark) else { throw FormatError("\(invite.at("code")): needs 64 hexadecimal digits.") }
        invitations.append(Invitation(mark: mark, role: isWatching ? try Self.watcher(&invite) : .mayor, fingerprint: try invite.string("player")))
    }

    private static func watcher(_ fields: inout JSONFields) throws(FormatError) -> RegionRole { try fields.bool("agent") == true ? .agent : .spectator }

    var text: String {
        JSON.object([
            ("format", .string(Self.formatName)), ("version", .int(Self.formatVersion)), ("speed", .string("\(speed)")),
            ("disasters", .string(Self.text(disasters))), ("requiresHybrid", .bool(requiresHybrid)), ("agents", .string(agents.rawValue)),
            ("players", .array(players.filter { $0.role == .mayor }.map(Self.json))),
            ("invites", .array(invitations.filter { $0.role == .mayor }.map(Self.json))),
            // Apart, so a version from before there were any never takes a spectator for a mayor.
            ("spectators", .array(players.filter { $0.role != .mayor }.map(Self.json))),
            ("spectatorInvites", .array(invitations.filter { $0.role != .mayor }.map(Self.json))),
        ]).text()
    }

    private static func json(_ player: Player) -> JSON {
        .object([("player", .string(player.fingerprint)), ("name", .string(player.name))] + agent(player.role) + (player.city.map { [("city", .string($0))] } ?? []))
    }

    private static func json(_ invitation: Invitation) -> JSON {
        .object([("code", .string(invitation.mark))] + agent(invitation.role) + (invitation.fingerprint.map { [("player", .string($0))] } ?? []))
    }

    private static func agent(_ role: RegionRole) -> [(key: String, value: JSON)] { role == .agent ? [("agent", .bool(true))] : [] }

    func keep(in folder: URL) throws(FormatError) {
        try CityFiles.replace(folder.appendingPathComponent(Self.fileName), with: Array(text.utf8))
    }

    private static func isHash(_ text: String) -> Bool { text.utf8.count == 64 && text.utf8.allSatisfy(Set("0123456789abcdef".utf8).contains) }

    // As the command that sets them is written, without its word.
    private static let disastersWord = "disasters "

    static func text(_ disasters: Set<Disaster>) -> String { String(CityCommand.setDisasters(disasters).line.dropFirst(disastersWord.count)) }

    static func disasters(_ text: String) throws(FormatError) -> Set<Disaster> {
        guard case .setDisasters(let disasters) = try CityCommand(line: disastersWord + text) else { return [] }
        return disasters
    }
}

extension RegionLand.Size {
    /// How many of each a region has room for.
    func most(_ role: RegionRole) -> Int {
        switch role {
        case .mayor: count
        case .spectator: 8
        case .agent: 4
        }
    }
}

extension RegionRole {
    static func named(_ name: String, at path: String) throws(FormatError) -> RegionRole {
        guard let role = RegionRole(rawValue: name) else { throw FormatError("\(path): '\(name)' isn't one of \(allCases.map(\.rawValue).joined(separator: ", ")).") }
        return role
    }
}

extension AgentAccess {
    static func named(_ name: String, at path: String) throws(FormatError) -> AgentAccess {
        guard let access = AgentAccess(rawValue: name) else { throw FormatError("\(path): '\(name)' isn't one of \(allCases.map(\.rawValue).joined(separator: ", ")).") }
        return access
    }
}

extension GameSpeed {
    static func named(_ name: String, at path: String) throws(FormatError) -> GameSpeed {
        guard let speed = allCases.first(where: { "\($0)" == name }) else {
            throw FormatError("\(path): '\(name)' isn't one of \(allCases.map { "\($0)" }.joined(separator: ", ")).")
        }
        return speed
    }
}
