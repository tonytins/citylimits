import CityLimitsCore
import Crypto
import Foundation

/// Seals the lines one side sends and opens the ones it gets, once a handshake has given them
/// their keys. A sealed line is `sealed <base64>`. Its place in the conversation is part of the
/// seal, so one dropped, repeated, moved, or changed doesn't open.
public struct SealedLines: Sendable {
    /// The most bytes a line has, not counting its line break.
    public static let maxBytes = 8192
    static let word = "sealed "
    /// The most bytes a sealed line has: the longest line and its tag, in base64.
    public static let maxSealedBytes = word.utf8.count + (maxBytes + 16 + 2) / 3 * 4

    private let sendingKey: SymmetricKey
    private let receivingKey: SymmetricKey
    private var sent: UInt64 = 0
    private var received: UInt64 = 0
    private var isBroken = false

    init(sending: SymmetricKey, receiving: SymmetricKey) {
        (sendingKey, receivingKey) = (sending, receiving)
    }

    /// The line sealed, to be sent next.
    public mutating func seal(_ line: String) throws(FormatError) -> String {
        guard line.utf8.count <= Self.maxBytes else { throw FormatError("A line is at most \(Self.maxBytes) bytes.") }
        guard !line.utf8.contains(UInt8(ascii: "\n")) else { throw FormatError("A line can't hold a line break.") }
        let sealed = try Noise.seal(Data(line.utf8), key: sendingKey, number: sent, with: Data())
        sent += 1
        return Self.word + sealed.base64EncodedString()
    }

    /// The line inside a sealed one. Once one doesn't open, none after it does, and the
    /// connection should be closed.
    public mutating func open(_ line: String) throws(FormatError) -> String {
        let problem = FormatError("A line from the other side couldn't be opened.")
        guard !isBroken else { throw problem }
        isBroken = true
        guard line.utf8.count <= Self.maxSealedBytes, line.hasPrefix(Self.word), let bytes = Data(base64Encoded: String(line.dropFirst(Self.word.count))),
            let opened = Noise.open(bytes, key: receivingKey, number: received, with: Data()),
            let text = String(validating: opened, as: UTF8.self), !text.utf8.contains(UInt8(ascii: "\n"))
        else { throw problem }
        received += 1
        isBroken = false
        return text
    }
}
