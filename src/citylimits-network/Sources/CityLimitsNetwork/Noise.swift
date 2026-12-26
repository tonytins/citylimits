import CityLimitsCore
import Crypto
import Foundation

/// The Noise protocol's running state: a hash of everything said so far, and a key every secret
/// goes into. Its names for them are h and ck, and for these functions MixHash, MixKey,
/// EncryptAndHash, DecryptAndHash, and Split (revision 34, section 5.2).
struct Noise {
    private var hash: Data
    private var chain: Data
    private var key: SymmetricKey?
    private var number: UInt64 = 0

    init(name: String, prologue: String) {
        hash = Data(SHA256.hash(data: Data(name.utf8)))
        chain = hash
        mix(Data(prologue.utf8))
    }

    mutating func mix(_ bytes: Data) {
        hash = Data(SHA256.hash(data: hash + bytes))
    }

    mutating func mix(secret: SymmetricKey) {
        let (first, second) = derive(secret)
        chain = first
        key = SymmetricKey(data: second)
        number = 0
    }

    mutating func seal(_ bytes: Data) throws(FormatError) -> Data {
        guard let key else {
            mix(bytes)
            return bytes
        }
        let sealed = try Self.seal(bytes, key: key, number: number, with: hash)
        number += 1
        mix(sealed)
        return sealed
    }

    mutating func open(_ bytes: Data) throws(FormatError) -> Data {
        guard let key else {
            mix(bytes)
            return bytes
        }
        guard let opened = Self.open(bytes, key: key, number: number, with: hash) else { throw FormatError("The other side isn't who it should be, or what it sent was changed.") }
        number += 1
        mix(bytes)
        return opened
    }

    /// The keys for the lines after the handshake: from the side that began it, and back.
    func split() -> (first: SymmetricKey, second: SymmetricKey) {
        let (first, second) = derive(SymmetricKey(data: Data()))
        return (SymmetricKey(data: first), SymmetricKey(data: second))
    }

    private func derive(_ secret: SymmetricKey) -> (Data, Data) {
        let output = HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, salt: chain, info: Data(), outputByteCount: 64).withUnsafeBytes { Data($0) }
        return (Data(output.prefix(32)), Data(output.suffix(32)))
    }

    // MARK: ChaCha20-Poly1305

    static let tagBytes = 16

    // Four zero bytes, then the number from its lowest byte.
    private static func nonce(_ number: UInt64) throws -> ChaChaPoly.Nonce {
        try ChaChaPoly.Nonce(data: Data(count: 4) + withUnsafeBytes(of: number.littleEndian) { Data($0) })
    }

    static func seal(_ bytes: Data, key: SymmetricKey, number: UInt64, with hash: Data) throws(FormatError) -> Data {
        do {
            let box = try ChaChaPoly.seal(bytes, using: key, nonce: nonce(number), authenticating: hash)
            return box.ciphertext + box.tag
        } catch {
            throw FormatError("A line couldn't be sealed.")
        }
    }

    static func open(_ bytes: Data, key: SymmetricKey, number: UInt64, with hash: Data) -> Data? {
        guard bytes.count >= tagBytes else { return nil }
        guard let nonce = try? nonce(number),
            let box = try? ChaChaPoly.SealedBox(nonce: nonce, ciphertext: bytes.dropLast(tagBytes), tag: bytes.suffix(tagBytes))
        else { return nil }
        return try? ChaChaPoly.open(box, using: key, authenticating: hash)
    }
}
