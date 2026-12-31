import CityLimitsCore
import Crypto
import Foundation

/// The four lines that begin a connection, and what comes of them: each side sure of who the
/// other is, and keys nobody else has. It's the pqXX handshake of Post-Quantum Noise (Angel,
/// Dowling, Hülsing, Schwabe, and Weber, 2022), which is Noise's XX with locked secrets in place
/// of Diffie-Hellman:
///
///     player -> e
///     host   <- ekem, s
///     player -> skem, s
///     host   <- skem
///
/// `docs/network.md` describes the lines byte by byte.
enum Handshake {
    static let version = "citylimits/1"
    static let helloWord = "hello"
    static let nextWord = "shake"

    static func noise(_ exchange: KeyExchange) -> Noise {
        Noise(name: "Noise_pqXX_\(exchange == .hybrid ? "XWing" : "25519")_ChaChaPoly_SHA256", prologue: "\(version) \(exchange.rawValue)")
    }

    /// The random parts of a handshake, so a test can play a recorded one again.
    struct Source: Sendable {
        var makeKey: @Sendable (KeyExchange) throws(FormatError) -> any ExchangeKey = { exchange throws(FormatError) in try exchange.makeKey() }
        var lock: @Sendable (KeyExchange, Data) throws(FormatError) -> Locked = { exchange, key throws(FormatError) in try exchange.lock(to: key) }
    }

    /// The bytes of a line after its word, when they're base64 of a size it may have.
    static func bytes(_ line: String, sizes: [Int]) throws(FormatError) -> Data {
        guard line.utf8.count <= SealedLines.maxBytes, line.hasPrefix(nextWord + " "), let bytes = Data(base64Encoded: String(line.dropFirst(nextWord.utf8.count + 1))),
            sizes.contains(bytes.count)
        else { throw FormatError("The other side didn't answer as a City Limits region does.") }
        return bytes
    }
}

/// A player's side of the handshake.
public struct PlayerHandshake {
    private let identity: Identity
    private let hostFingerprint: String
    private let exchange: KeyExchange
    private let once: any ExchangeKey
    private let source: Handshake.Source
    private var noise: Noise
    private var hasProved = false

    /// The first line, which says which key exchange the player chose.
    public let hello: String

    /// Begins a handshake with the host an invite is from, or one that's remembered.
    /// `hostExchange` is the best key exchange the host has, and the player uses it if they can.
    public init(_ identity: Identity, hostFingerprint: String, hostExchange: KeyExchange) throws(FormatError) {
        try self.init(identity, hostFingerprint: hostFingerprint, hostExchange: hostExchange, source: Handshake.Source())
    }

    init(_ identity: Identity, hostFingerprint: String, hostExchange: KeyExchange, source: Handshake.Source) throws(FormatError) {
        exchange = hostExchange == .hybrid && identity.hybrid != nil ? .hybrid : .classical
        (self.identity, self.hostFingerprint, self.source) = (identity, hostFingerprint, source)
        once = try source.makeKey(exchange)
        noise = Handshake.noise(exchange)
        noise.mix(once.publicKey)
        let payload = try noise.seal(Data())
        hello = "\(Handshake.helloWord) \(Handshake.version) \(exchange.rawValue) \((once.publicKey + payload).base64EncodedString())"
    }

    /// Reads the host's keys, makes sure they're the ones expected, and returns the line that
    /// answers. Nothing about the player is sent before that.
    public mutating func prove(_ line: String) throws(FormatError) -> String {
        guard !hasProved else { throw FormatError("The handshake is out of order.") }
        hasProved = true
        let bytes = try Handshake.bytes(line, sizes: PublicIdentity.byteCounts.map { exchange.lockedBytes + $0 + 2 * Noise.tagBytes })
        let locked = bytes.prefix(exchange.lockedBytes)
        noise.mix(Data(locked))
        noise.mix(secret: try once.open(Data(locked)))
        let host = try PublicIdentity(bytes: noise.open(Data(bytes.dropFirst(locked.count).dropLast(Noise.tagBytes))))
        _ = try noise.open(Data(bytes.suffix(Noise.tagBytes)))

        guard host.fingerprint == hostFingerprint else { throw FormatError("The host isn't the one expected: its keys have changed, or someone is in between.") }
        // The fingerprint covers the hybrid key, so a host that has one can't be made out not to.
        guard exchange == .hybrid || host.hybrid == nil || identity.hybrid == nil else {
            throw FormatError("The invite asks for a weaker key exchange than the host has. Ask the host for another.")
        }
        guard let hostKey = host.key(for: exchange) else { throw FormatError("The host has no key for the key exchange its invite asks for.") }
        let answer = try source.lock(exchange, hostKey)
        var message = try noise.seal(answer.bytes)
        noise.mix(secret: answer.secret)
        message += try noise.seal(identity.publicIdentity.bytes)
        message += try noise.seal(Data())
        return "\(Handshake.nextWord) \(message.base64EncodedString())"
    }

    /// Reads the host's last line, which only the host expected could have written, and returns
    /// the sealed lines. The first one the player sends proves who they are in turn.
    public mutating func finish(_ line: String) throws(FormatError) -> SealedLines {
        guard hasProved, let own = identity.key(for: exchange) else { throw FormatError("The handshake is out of order.") }
        let bytes = try Handshake.bytes(line, sizes: [exchange.lockedBytes + 2 * Noise.tagBytes])
        noise.mix(secret: try own.open(noise.open(Data(bytes.dropLast(Noise.tagBytes)))))
        _ = try noise.open(Data(bytes.suffix(Noise.tagBytes)))
        let keys = noise.split()
        return SealedLines(sending: keys.first, receiving: keys.second)
    }

    /// Which key exchange the connection uses, for the game to show.
    public var keyExchange: KeyExchange { exchange }
}

/// A host's side of the handshake.
public struct HostHandshake {
    /// A player who has proved who they are.
    public struct Player {
        public let identity: PublicIdentity
        public let keyExchange: KeyExchange
        /// The first line they sent.
        public let line: String
        public var lines: SealedLines
    }

    private enum Step {
        case hello
        case prove(Noise, KeyExchange, own: any ExchangeKey)
        case first(PublicIdentity, KeyExchange, SealedLines)
        case over
    }

    private let identity: Identity
    private let requiresHybrid: Bool
    private let source: Handshake.Source
    private var step = Step.hello

    /// Waits for a player. `requiresHybrid` turns away anyone without a hybrid key exchange.
    public init(_ identity: Identity, requiresHybrid: Bool) {
        self.init(identity, requiresHybrid: requiresHybrid, source: Handshake.Source())
    }

    init(_ identity: Identity, requiresHybrid: Bool, source: Handshake.Source) {
        (self.identity, self.requiresHybrid, self.source) = (identity, requiresHybrid, source)
    }

    /// Why a hello is refused, when it's for something its player could do something about.
    public func refusal(of hello: String) -> Refusal? {
        let words = hello.prefix(80).split(separator: " ")
        guard words.count > 2, words[0] == Handshake.helloWord else { return nil }
        guard words[1] == Handshake.version else { return .version(Handshake.version) }
        return words[2] == KeyExchange.classical.rawValue && requiresHybrid ? .hybrid : nil
    }

    /// Whether both lines are answered, so the next is for `finish`.
    public var isProved: Bool { if case .first = step { true } else { false } }

    /// Answers one of the two lines a player begins with.
    public mutating func answer(_ line: String) throws(FormatError) -> String {
        let now = step
        step = .over
        switch now {
        case .hello: return try greet(line)
        case .prove(let noise, let exchange, let own): return try answerProof(line, noise, exchange, own)
        case .first, .over: throw FormatError("The handshake is out of order.")
        }
    }

    private mutating func greet(_ line: String) throws(FormatError) -> String {
        let words = line.utf8.count <= SealedLines.maxBytes ? line.split(separator: " ", omittingEmptySubsequences: false).map(String.init) : []
        guard words.count == 4, words[0] == Handshake.helloWord else { throw FormatError("It isn't a player's hello.") }
        guard words[1] == Handshake.version else { throw FormatError("The player has another version of City Limits.") }
        guard let exchange = KeyExchange(rawValue: words[2]), let bytes = Data(base64Encoded: words[3]), bytes.count == exchange.publicKeyBytes else {
            throw FormatError("It isn't a player's hello.")
        }
        guard exchange == .hybrid || !requiresHybrid else { throw FormatError("The host requires the hybrid key exchange, which needs macOS 26 on a Mac.") }
        guard let own = identity.key(for: exchange) else { throw FormatError("The host has no hybrid key.") }

        var noise = Handshake.noise(exchange)
        noise.mix(bytes)
        _ = try noise.open(Data())
        let locked = try source.lock(exchange, bytes)
        noise.mix(locked.bytes)
        noise.mix(secret: locked.secret)
        let message = locked.bytes + (try noise.seal(identity.publicIdentity.bytes)) + (try noise.seal(Data()))
        step = .prove(noise, exchange, own: own)
        return "\(Handshake.nextWord) \(message.base64EncodedString())"
    }

    private mutating func answerProof(_ line: String, _ state: Noise, _ exchange: KeyExchange, _ own: any ExchangeKey) throws(FormatError) -> String {
        var noise = state
        let sealedLock = exchange.lockedBytes + Noise.tagBytes
        let bytes = try Handshake.bytes(line, sizes: PublicIdentity.byteCounts.map { sealedLock + $0 + 2 * Noise.tagBytes })
        noise.mix(secret: try own.open(noise.open(Data(bytes.prefix(sealedLock)))))
        let player = try PublicIdentity(bytes: noise.open(Data(bytes.dropFirst(sealedLock).dropLast(Noise.tagBytes))))
        _ = try noise.open(Data(bytes.suffix(Noise.tagBytes)))
        guard exchange == .hybrid || player.hybrid == nil || identity.hybrid == nil else {
            throw FormatError("The player asked for a weaker key exchange than both sides have.")
        }
        guard let playerKey = player.key(for: exchange) else { throw FormatError("The player has no key for the key exchange they chose.") }
        let answer = try source.lock(exchange, playerKey)
        var message = try noise.seal(answer.bytes)
        noise.mix(secret: answer.secret)
        message += try noise.seal(Data())
        let keys = noise.split()
        step = .first(player, exchange, SealedLines(sending: keys.second, receiving: keys.first))
        return "\(Handshake.nextWord) \(message.base64EncodedString())"
    }

    /// Opens the player's first sealed line, which only they could have sealed. Who they say they
    /// are isn't given out before this.
    public mutating func finish(_ line: String) throws(FormatError) -> Player {
        guard case .first(let player, let exchange, var lines) = step else { throw FormatError("The handshake is out of order.") }
        step = .over
        let first = try lines.open(line)
        return Player(identity: player, keyExchange: exchange, line: first, lines: lines)
    }
}
