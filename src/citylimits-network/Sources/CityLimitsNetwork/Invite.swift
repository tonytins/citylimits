import CityLimitsCore
import Crypto
import Foundation

/// What a host gives a player to join with, as one line to paste:
/// `citylimits://<address>:<port>/1/<key exchange>/<host's fingerprint>/<code>`. Whoever has it
/// can ask to join once, so it's sent to one person, and the host still chooses to trust them.
public struct Invite: Hashable, Sendable {
    public static let codeBytes = 16
    private static let start = "citylimits://"
    private static let version = "1"
    private static let maxBytes = 512

    /// A name, an IPv4 address, or an IPv6 address without its brackets.
    public let address: String
    public let port: Int
    /// The best key exchange the host has.
    public let exchange: KeyExchange
    /// The host's `PublicIdentity.fingerprint`.
    public let fingerprint: String
    /// The code that works once, as hexadecimal digits.
    public let code: String

    /// A new invite to a host, with a code of its own.
    public init(address: String, port: Int, host: PublicIdentity) throws(FormatError) {
        guard Self.isAddress(address) else { throw FormatError("'\(address)' isn't an address.") }
        try JSONFields.check(port, in: 1...65535, at: "port")
        (self.address, self.port) = (address, port)
        exchange = host.hasHybrid ? .hybrid : .classical
        fingerprint = host.fingerprint
        code = SymmetricKey(size: .init(bitCount: Self.codeBytes * 8)).withUnsafeBytes { $0.hex }
    }

    public var text: String {
        let address = address.contains(":") ? "[\(address)]" : address
        return "\(Self.start)\(address):\(port)/\(Self.version)/\(exchange.rawValue)/\(fingerprint)/\(code)"
    }

    /// Reads an invite as it was pasted.
    public init(text pasted: String) throws(FormatError) {
        let text = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= Self.maxBytes, text.hasPrefix(Self.start) else { throw FormatError("It isn't an invite, which starts with \(Self.start)") }
        let parts = text.dropFirst(Self.start.count).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count > 1, !parts[1].isEmpty else { throw FormatError("Part of the invite is missing or changed.") }
        guard parts[1] == Self.version else { throw FormatError("The invite is from another version of City Limits.") }
        guard parts.count == 5, let exchange = KeyExchange(rawValue: parts[2]),
            Data(hex: parts[3])?.count == SHA256.byteCount, Data(hex: parts[4])?.count == Self.codeBytes,
            let colon = parts[0].lastIndex(of: ":"), let port = Int(parts[0][parts[0].index(after: colon)...]), (1...65535).contains(port)
        else { throw FormatError("Part of the invite is missing or changed.") }
        var address = String(parts[0][..<colon])
        let isBracketed = address.hasPrefix("[") && address.hasSuffix("]")
        if isBracketed { address = String(address.dropFirst().dropLast()) }
        guard Self.isAddress(address), address.contains(":") == isBracketed else { throw FormatError("Part of the invite is missing or changed.") }
        (self.address, self.port, self.exchange, fingerprint, code) = (address, port, exchange, parts[3], parts[4])
    }

    /// What a host keeps of a code, which is enough to know it by and not enough to use it.
    public static func mark(of code: String) -> String? {
        guard let bytes = Data(hex: code), bytes.count == codeBytes else { return nil }
        return SHA256.hash(data: Data("citylimits/1 invite ".utf8) + bytes).hex
    }

    public var mark: String { Self.mark(of: code)! }

    static func isAddress(_ text: String) -> Bool {
        let letters = text.contains(":") ? "0123456789abcdefABCDEF:." : "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.-"
        return (1...253).contains(text.utf8.count) && text.utf8.allSatisfy(Set(letters.utf8).contains)
    }
}
