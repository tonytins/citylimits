import CityLimitsCore
import Crypto
import Foundation

/// How two sides agree on a secret. Either way one side locks a secret to the other's public key,
/// and only the private key opens it.
public enum KeyExchange: String, CaseIterable, Sendable {
    /// X-Wing: X25519 and the lattice-based ML-KEM-768 together, which hold while either does.
    case hybrid
    /// X25519 alone, for a Mac older than macOS 26, which has no X-Wing.
    case classical

    /// Whether this computer has X-Wing.
    public static var hasHybrid: Bool {
        if #available(macOS 26, *) { true } else { false }
    }

    var publicKeyBytes: Int { self == .hybrid ? 1216 : 32 }
    var lockedBytes: Int { self == .hybrid ? 1120 : 32 }
    static let seedBytes = 32

    func makeKey() throws(FormatError) -> any ExchangeKey {
        try wrapped("A key couldn't be made") {
            switch self {
            case .classical: return ClassicalKey(key: Curve25519.KeyAgreement.PrivateKey())
            case .hybrid:
                guard #available(macOS 26, *) else { throw Self.noHybrid }
                return HybridKey(key: try XWingMLKEM768X25519.PrivateKey.generate())
            }
        }
    }

    /// The key a seed stands for, which is how one is kept.
    func key(seed: Data) throws(FormatError) -> any ExchangeKey {
        try wrapped("A key couldn't be read") {
            switch self {
            case .classical: return ClassicalKey(key: try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: seed))
            case .hybrid:
                guard #available(macOS 26, *) else { throw Self.noHybrid }
                return HybridKey(key: try XWingMLKEM768X25519.PrivateKey(seedRepresentation: seed, publicKey: nil))
            }
        }
    }

    /// Makes a secret and locks it to a public key.
    func lock(to publicKey: Data) throws(FormatError) -> Locked {
        try wrapped("The other side's key can't be used") {
            switch self {
            case .classical:
                let once = Curve25519.KeyAgreement.PrivateKey()
                let shared = try once.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: publicKey))
                let locked = once.publicKey.rawRepresentation
                return Locked(bytes: locked, secret: ClassicalKey.secret(shared, locked: locked, publicKey: publicKey))
            case .hybrid:
                guard #available(macOS 26, *) else { throw Self.noHybrid }
                let result = try XWingMLKEM768X25519.PublicKey(rawRepresentation: publicKey).encapsulate()
                return Locked(bytes: result.encapsulated, secret: result.sharedSecret)
            }
        }
    }

    private static let noHybrid = FormatError("This Mac has no X-Wing, which needs macOS 26.")
}

/// A secret, and the bytes that carry it to the key it's locked to.
struct Locked {
    let bytes: Data
    let secret: SymmetricKey
}

/// A private key of either kind.
protocol ExchangeKey: Sendable {
    var seed: Data { get }
    var publicKey: Data { get }
    /// The secret locked to this key. A secret locked to another key may open as a wrong one
    /// rather than throw, which the next sealed bytes show.
    func open(_ locked: Data) throws(FormatError) -> SymmetricKey
}

private struct ClassicalKey: ExchangeKey {
    let key: Curve25519.KeyAgreement.PrivateKey

    var seed: Data { key.rawRepresentation }
    var publicKey: Data { key.publicKey.rawRepresentation }

    func open(_ locked: Data) throws(FormatError) -> SymmetricKey {
        try wrapped("The other side's key can't be used") {
            let shared = try key.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: locked))
            return Self.secret(shared, locked: locked, publicKey: publicKey)
        }
    }

    // Both public keys go in, so the secret is for this exchange and no other.
    static func secret(_ shared: SharedSecret, locked: Data, publicKey: Data) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data("citylimits/1 x25519".utf8) + locked + publicKey, outputByteCount: 32)
    }
}

@available(macOS 26, *)
private struct HybridKey: ExchangeKey {
    let key: XWingMLKEM768X25519.PrivateKey

    var seed: Data { key.seedRepresentation }
    var publicKey: Data { key.publicKey.rawRepresentation }

    func open(_ locked: Data) throws(FormatError) -> SymmetricKey {
        try wrapped("The other side's key can't be used") { try key.decapsulate(locked) }
    }
}

// The library's errors say nothing a player could use, so ours say what was being done.
private func wrapped<Value>(_ what: String, _ body: () throws -> Value) throws(FormatError) -> Value {
    do {
        return try body()
    } catch let error as FormatError {
        throw error
    } catch {
        throw FormatError("\(what).")
    }
}
