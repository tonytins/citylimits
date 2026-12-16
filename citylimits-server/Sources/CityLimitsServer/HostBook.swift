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
        var city: String?
    }

    struct Invitation: Equatable {
        /// `Invite.mark` of the code, so reading the file isn't enough to join with it.
        let mark: String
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
    var players: [Player] = []
    var invitations: [Invitation] = []

    init() {}

    /// The book kept in a region's folder, or a new one when there's none.
    static func open(in folder: URL) throws(FormatError) -> HostBook {
        let file = folder.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: file.path) else { return HostBook() }
        do throws(FormatError) {
            guard let data = try? Data(contentsOf: file) else { throw FormatError("It couldn't be read.") }
            return try HostBook(text: String(decoding: data, as: UTF8.self))
        } catch {
            throw FormatError("\(file.path): \(error.message)")
        }
    }

    init(text: String) throws(FormatError) {
        var fields = try JSONFields(JSON.parse(text), at: "")
        guard try fields.string("format") == Self.formatName else { throw FormatError("It isn't what a CityLimits host keeps.") }
        let version = try fields.requiredInt("version")
        guard version == Self.formatVersion else { throw FormatError("It's version \(version), and this CityLimits reads version \(Self.formatVersion).") }
        speed = try GameSpeed.named(fields.requiredString("speed"), at: "speed")
        disasters = try Self.disasters(fields.requiredString("disasters"))
        guard let requires = try fields.bool("requiresHybrid") else { throw FormatError("requiresHybrid: is required.") }
        requiresHybrid = requires
        for (index, item) in try fields.requiredArray("players").enumerated() {
            var player = try JSONFields(item, at: "players[\(index)]")
            let fingerprint = try player.requiredString("player")
            guard Self.isHash(fingerprint), !players.contains(where: { $0.fingerprint == fingerprint }) else {
                throw FormatError("\(player.at("player")): needs 64 hexadecimal digits that no other player has.")
            }
            players.append(Player(fingerprint: fingerprint, name: try player.requiredString("name"), city: try player.string("city")))
        }
        guard players.count <= Region.maxCities else { throw FormatError("players: a region has at most \(Region.maxCities).") }
        for (index, item) in try fields.requiredArray("invites").enumerated() {
            var invite = try JSONFields(item, at: "invites[\(index)]")
            let mark = try invite.requiredString("code")
            guard Self.isHash(mark) else { throw FormatError("\(invite.at("code")): needs 64 hexadecimal digits.") }
            invitations.append(Invitation(mark: mark, fingerprint: try invite.string("player")))
        }
    }

    var text: String {
        JSON.object([
            ("format", .string(Self.formatName)), ("version", .int(Self.formatVersion)), ("speed", .string("\(speed)")),
            ("disasters", .string(Self.text(disasters))), ("requiresHybrid", .bool(requiresHybrid)),
            ("players", .array(players.map { .object([("player", .string($0.fingerprint)), ("name", .string($0.name))] + ($0.city.map { [("city", .string($0))] } ?? [])) })),
            ("invites", .array(invitations.map { .object([("code", .string($0.mark))] + ($0.fingerprint.map { [("player", .string($0))] } ?? [])) })),
        ]).text()
    }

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

extension GameSpeed {
    static func named(_ name: String, at path: String) throws(FormatError) -> GameSpeed {
        guard let speed = allCases.first(where: { "\($0)" == name }) else {
            throw FormatError("\(path): '\(name)' isn't one of \(allCases.map { "\($0)" }.joined(separator: ", ")).")
        }
        return speed
    }
}
