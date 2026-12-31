import CityLimitsCore
import Foundation

/// A region a player can connect to: where it is, and who its host has to be.
public struct KnownRegion: Hashable, Sendable {
    public var address: String
    public var port: Int
    public var exchange: KeyExchange
    /// The host's fingerprint.
    public let fingerprint: String
    /// The name of the player's city there, once they have one, to know the region by.
    public var city: String?

    /// A region whose host is at hand, as the host's own is.
    public init(address: String, port: Int, host: PublicIdentity) {
        (self.address, self.port, fingerprint, exchange) = (address, port, host.fingerprint, host.hasHybrid ? .hybrid : .classical)
    }

    public init(_ invite: Invite) {
        (address, port, exchange, fingerprint) = (invite.address, invite.port, invite.exchange, invite.fingerprint)
    }

    init(_ fields: inout JSONFields) throws(FormatError) {
        address = try fields.requiredString("address")
        port = try fields.requiredInt("port", in: 1...65535)
        guard let exchange = KeyExchange(rawValue: try fields.requiredString("keyExchange")) else { throw FormatError("\(fields.at("keyExchange")): isn't one.") }
        self.exchange = exchange
        fingerprint = try fields.requiredString("host")
        guard Data(hex: fingerprint)?.count == 32 else { throw FormatError("\(fields.at("host")): needs 64 hexadecimal digits.") }
        guard Invite.isAddress(address) else { throw FormatError("\(fields.at("address")): '\(address)' isn't an address.") }
        city = try fields.string("city")
    }

    var json: JSON {
        .object(
            [("address", .string(address)), ("port", .int(port)), ("keyExchange", .string(exchange.rawValue)), ("host", .string(fingerprint))]
                + (city.map { [("city", .string($0))] } ?? []))
    }
}

/// The regions a player has been let into, the latest first, and the name they go by, kept in a
/// file so they can go back without another invite.
public struct KnownRegions: Equatable, Sendable {
    private static let formatName = "citylimits-regions"
    private static let formatVersion = 1
    public static let most = 32
    private static let maxBytes = 64 * 1024

    /// What the player calls themselves.
    public var name = ""
    public private(set) var regions: [KnownRegion] = []

    public init() {}

    /// Reads the file, or starts empty without one.
    public static func load(_ file: URL) throws(FormatError) -> KnownRegions {
        guard FileManager.default.fileExists(atPath: file.path) else { return KnownRegions() }
        do throws(FormatError) {
            guard let data = try? Data(contentsOf: file) else { throw FormatError("It couldn't be read.") }
            guard data.count <= maxBytes else { throw FormatError("It's too big to be a list of regions.") }
            return try KnownRegions(text: String(decoding: data, as: UTF8.self))
        } catch {
            throw FormatError("\(file.path): \(error.message)")
        }
    }

    init(text: String) throws(FormatError) {
        var fields = try JSONFields(JSON.parse(text), at: "")
        guard try fields.string("format") == Self.formatName else { throw FormatError("It isn't a list of regions.") }
        let version = try fields.requiredInt("version")
        guard version == Self.formatVersion else { throw FormatError("It's version \(version), and this City Limits reads version \(Self.formatVersion).") }
        name = try fields.requiredString("name")
        for (index, item) in try fields.requiredArray("regions").enumerated() {
            var region = try JSONFields(item, at: "regions[\(index)]")
            regions.append(try KnownRegion(&region))
        }
    }

    var text: String {
        JSON.object([
            ("format", .string(Self.formatName)), ("version", .int(Self.formatVersion)), ("name", .string(name)), ("regions", .array(regions.map(\.json))),
        ]).text()
    }

    public func save(to file: URL) throws(FormatError) { try CityFiles.replace(file, with: Array(text.utf8)) }

    /// Puts a region first, in place of what was known of the same host.
    public mutating func remember(_ region: KnownRegion) {
        var region = region
        if let old = regions.first(where: { $0.fingerprint == region.fingerprint }), region.city == nil { region.city = old.city }
        regions.removeAll { $0.fingerprint == region.fingerprint }
        regions.insert(region, at: 0)
        regions = Array(regions.prefix(Self.most))
    }

    public mutating func forget(_ fingerprint: String) { regions.removeAll { $0.fingerprint == fingerprint } }
}
