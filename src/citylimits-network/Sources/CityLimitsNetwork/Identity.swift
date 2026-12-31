import CityLimitsCore
import Crypto
import Foundation

/// The public half of who someone is: a key of each kind they have. It stands in for a
/// certificate: a host is known by its fingerprint from an invite, and a player by the host's
/// having trusted them.
public struct PublicIdentity: Hashable, Sendable {
    let classical: Data
    /// Missing for an identity made on a Mac older than macOS 26.
    let hybrid: Data?

    static let byteCounts = [KeyExchange.classical.publicKeyBytes, KeyExchange.classical.publicKeyBytes + KeyExchange.hybrid.publicKeyBytes]

    init(classical: Data, hybrid: Data?) {
        (self.classical, self.hybrid) = (classical, hybrid)
    }

    init(bytes: Data) throws(FormatError) {
        guard Self.byteCounts.contains(bytes.count) else { throw FormatError("The other side's keys aren't the right size.") }
        classical = Data(bytes.prefix(KeyExchange.classical.publicKeyBytes))
        hybrid = bytes.count > classical.count ? Data(bytes.dropFirst(classical.count)) : nil
    }

    var bytes: Data { classical + (hybrid ?? Data()) }

    public var hasHybrid: Bool { hybrid != nil }

    /// Names the identity, and covers all of it, so one whose hybrid key was taken out on the way
    /// doesn't pass for the same. 64 lowercase hexadecimal digits.
    public var fingerprint: String { SHA256.hash(data: Data("citylimits/1 identity ".utf8) + bytes).hex }

    func key(for exchange: KeyExchange) -> Data? { exchange == .hybrid ? hybrid : classical }
}

/// Who a player or a host is, kept on their computer and never sent.
public struct Identity: Sendable {
    let classical: any ExchangeKey
    let hybrid: (any ExchangeKey)?

    static let formatName = "citylimits-identity"
    static let formatVersion = 1
    private static let maxBytes = 4096

    init(classical: any ExchangeKey, hybrid: (any ExchangeKey)?) {
        (self.classical, self.hybrid) = (classical, hybrid)
    }

    /// A new identity, with a hybrid key when this computer can have one.
    public static func make() throws(FormatError) -> Identity {
        try Identity(classical: KeyExchange.classical.makeKey(), hybrid: KeyExchange.hasHybrid ? KeyExchange.hybrid.makeKey() : nil)
    }

    public var publicIdentity: PublicIdentity { PublicIdentity(classical: classical.publicKey, hybrid: hybrid?.publicKey) }

    func key(for exchange: KeyExchange) -> (any ExchangeKey)? { exchange == .hybrid ? hybrid : classical }

    // MARK: On disk

    /// The identity kept in a file, or a new one, kept there, when there's no file. A file that
    /// can't be read is an error and not replaced, since the identity in it can't be made again.
    public static func load(orMakeAt file: URL) throws(FormatError) -> Identity {
        let data: Data
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            data = try handle.read(upToCount: maxBytes + 1) ?? Data()
        } catch {
            // Only a missing file means a new identity, not one that's there and can't be opened.
            guard (try? FileManager.default.attributesOfItem(atPath: file.path)) == nil else {
                throw FormatError("\(file.path) couldn't be read: \(error.localizedDescription)")
            }
            let identity = try make()
            try identity.keep(at: file)
            return identity
        }
        do throws(FormatError) {
            guard data.count <= maxBytes else { throw FormatError("It's too big to be an identity.") }
            return try Identity(text: String(decoding: data, as: UTF8.self))
        } catch {
            throw FormatError("\(file.path): \(error.message)")
        }
    }

    var text: String {
        var fields: [(key: String, value: JSON)] = [
            ("format", .string(Self.formatName)), ("version", .int(Self.formatVersion)), ("classical", .string(classical.seed.hex)),
        ]
        if let hybrid { fields.append(("hybrid", .string(hybrid.seed.hex))) }
        return JSON.object(fields).text()
    }

    init(text: String) throws(FormatError) {
        var fields = try JSONFields(JSON.parse(text), at: "")
        guard try fields.string("format") == Self.formatName else { throw FormatError("It isn't a City Limits identity.") }
        let version = try fields.requiredInt("version")
        guard version == Self.formatVersion else { throw FormatError("It's a version \(version) identity, and this City Limits reads version \(Self.formatVersion).") }
        func seed(_ name: String, _ text: String) throws(FormatError) -> Data {
            guard let seed = Data(hex: text), seed.count == KeyExchange.seedBytes else { throw FormatError("\(name): needs \(KeyExchange.seedBytes * 2) hexadecimal digits.") }
            return seed
        }
        classical = try KeyExchange.classical.key(seed: seed("classical", fields.requiredString("classical")))
        if let text = try fields.string("hybrid") {
            guard KeyExchange.hasHybrid else { throw FormatError("It was made on a newer system, and this Mac has no X-Wing, which needs macOS 26.") }
            hybrid = try KeyExchange.hybrid.key(seed: seed("hybrid", text))
        } else {
            hybrid = nil
        }
    }

    // Only its owner may read the file, from the moment it's there.
    private func keep(at file: URL) throws(FormatError) {
        let temporary = file.deletingLastPathComponent().appendingPathComponent(".\(file.lastPathComponent).\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporary) }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let descriptor = open(temporary.path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0o600)
            guard descriptor >= 0 else { throw FormatError(String(cString: strerror(errno))) }
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            try handle.write(contentsOf: Data(text.utf8))
            try handle.synchronize()
            try handle.close()
            // Moving refuses to replace a file, so two programs starting at once can't each keep one.
            try FileManager.default.moveItem(at: temporary, to: file)
        } catch {
            throw FormatError("\(file.path) couldn't be saved: \((error as? FormatError)?.message ?? error.localizedDescription)")
        }
    }
}

// MARK: - Hexadecimal

extension Sequence<UInt8> {
    var hex: String {
        let digits = Array("0123456789abcdef".utf8)
        return String(decoding: flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 15)]] }, as: UTF8.self)
    }
}

extension Data {
    /// Reads lowercase hexadecimal digits, two to a byte.
    init?(hex: String) {
        func value(_ digit: UInt8) -> UInt8? {
            switch digit {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit - UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit - UInt8(ascii: "a") + 10
            default: nil
            }
        }
        let digits = Array(hex.utf8)
        guard digits.count % 2 == 0 else { return nil }
        self.init()
        for index in stride(from: 0, to: digits.count, by: 2) {
            guard let high = value(digits[index]), let low = value(digits[index + 1]) else { return nil }
            append(high << 4 | low)
        }
    }
}
