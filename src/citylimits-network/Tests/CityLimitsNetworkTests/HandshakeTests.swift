import CityLimitsCore
import Crypto
import Foundation
import Testing

@testable import CityLimitsNetwork

/// Someone on a system with X-Wing, or on a Mac without it.
private func someone(hybrid: Bool) throws(FormatError) -> Identity {
    try Identity(classical: KeyExchange.classical.makeKey(), hybrid: hybrid ? KeyExchange.hybrid.makeKey() : nil)
}

private func hostExchange(_ host: Identity) -> KeyExchange { host.hybrid == nil ? .classical : .hybrid }

/// What's between the two sides: each line passes through `change`, with its place from 0.
private func connect(
    _ player: Identity, _ host: Identity, fingerprint: String? = nil, exchange: KeyExchange? = nil, requiresHybrid: Bool = false,
    first: String = "hi", change: (Int, String) -> String = { _, line in line }
) throws(FormatError) -> (player: SealedLines, host: HostHandshake.Player) {
    var left = try PlayerHandshake(player, hostFingerprint: fingerprint ?? host.publicIdentity.fingerprint, hostExchange: exchange ?? hostExchange(host))
    var right = HostHandshake(host, requiresHybrid: requiresHybrid)
    let keys = try right.answer(change(0, left.hello))
    let proof = try left.prove(change(1, keys))
    let last = try right.answer(change(2, proof))
    var lines = try left.finish(change(3, last))
    let sealed = try lines.seal(first)
    return (lines, try right.finish(change(4, sealed)))
}

/// Changes a bit of a line's base64, at a place from 0 to 1 along its bytes.
private func flip(_ line: String, at place: Double) -> String {
    var words = line.split(separator: " ").map(String.init)
    var bytes = Data(base64Encoded: words[words.count - 1])!
    bytes[min(Int(Double(bytes.count) * place), bytes.count - 1)] ^= 1
    words[words.count - 1] = bytes.base64EncodedString()
    return words.joined(separator: " ")
}

struct HandshakeTests {
    private static let everyone: [(player: Bool, host: Bool)] = [(true, true), (true, false), (false, true), (false, false)]

    @Test(arguments: everyone)
    func bothSidesKnowEachOtherAndTalk(hasHybrid: (player: Bool, host: Bool)) throws {
        let (player, host) = (try someone(hybrid: hasHybrid.player), try someone(hybrid: hasHybrid.host))
        var (left, right) = try connect(player, host)
        #expect(right.identity == player.publicIdentity && right.line == "hi")
        #expect(right.keyExchange == (hasHybrid.player && hasHybrid.host ? .hybrid : .classical))
        for number in 0..<3 {
            #expect(try right.lines.open(left.seal("tax \(number)")) == "tax \(number)")
            #expect(try left.open(right.lines.seal("ok \(number) é")) == "ok \(number) é")
        }
    }

    @Test(arguments: [true, false], 0..<5)
    func aLineChangedAnywhereEndsTheConnection(hybrid: Bool, line: Int) throws {
        let (player, host) = (try someone(hybrid: hybrid), try someone(hybrid: hybrid))
        for place in [0, 0.2, 0.4, 0.6, 0.8, 0.95, 1] {
            #expect(throws: FormatError.self, "line \(line) at \(place)") {
                try connect(player, host) { number, text in number == line ? flip(text, at: place) : text }
            }
        }
    }

    @Test func aHostThatIsNotTheOneExpectedLearnsNothing() throws {
        let (player, host, other) = (try someone(hybrid: true), try someone(hybrid: true), try someone(hybrid: true))
        var sent = 0
        #expect(throws: FormatError("The host isn't the one expected: its keys have changed, or someone is in between.")) {
            try connect(player, other, fingerprint: host.publicIdentity.fingerprint) { number, line in
                sent = number
                return line
            }
        }
        // It got the player's hello, which says nothing about them, and no answer to its keys.
        #expect(sent == 1)
    }

    /// Someone in between who has both public identities, and no private key.
    @Test func knowingTheHostsKeysIsNotBeingTheHost() throws {
        let (player, host) = (try someone(hybrid: true), try someone(hybrid: true))
        struct Posing: ExchangeKey {
            let seed = Data()
            let publicKey: Data
            func open(_ locked: Data) throws(FormatError) -> SymmetricKey { SymmetricKey(size: .bits256) }
        }
        let known = host.publicIdentity
        let posing = Identity(classical: Posing(publicKey: known.classical), hybrid: Posing(publicKey: known.hybrid!))
        #expect(throws: FormatError.self) { try connect(player, posing, fingerprint: known.fingerprint) }
        let player2 = player.publicIdentity
        let posingPlayer = Identity(classical: Posing(publicKey: player2.classical), hybrid: Posing(publicKey: player2.hybrid!))
        #expect(throws: FormatError.self) { try connect(posingPlayer, host) }
    }

    @Test func nobodyIsTalkedDownToTheWeakerExchange() throws {
        let (player, host) = (try someone(hybrid: true), try someone(hybrid: true))
        // An invite changed to say the host has no hybrid.
        #expect(throws: FormatError("The invite asks for a weaker key exchange than the host has. Ask the host for another.")) {
            try connect(player, host, exchange: .classical)
        }
        // A hello changed on the way.
        #expect(throws: FormatError.self) {
            try connect(player, host) { number, line in number == 0 ? line.replacingOccurrences(of: "hybrid", with: "classical") : line }
        }
        // The host's hybrid key left out, with someone in between to answer for it.
        let weakened = Identity(classical: host.classical, hybrid: nil)
        #expect(weakened.publicIdentity.fingerprint != host.publicIdentity.fingerprint)
        #expect(throws: FormatError.self) { try connect(player, weakened, fingerprint: host.publicIdentity.fingerprint) }
    }

    /// CityLimits' own player never does this, so the test says the lines itself.
    @Test func aHostTurnsAwayAPlayerWhoHasTheHybridAndDoesNotUseIt() throws {
        let host = try someone(hybrid: true)
        let exchange = KeyExchange.classical
        func proof(of player: Identity) throws -> (HostHandshake, line: String) {
            var right = HostHandshake(host, requiresHybrid: false)
            let once = try exchange.makeKey()
            var noise = Handshake.noise(exchange)
            for bytes in [once.publicKey, Data()] { noise.mix(bytes) }
            let keys = try right.answer("hello citylimits/1 classical \(once.publicKey.base64EncodedString())")
            let bytes = Data(base64Encoded: String(keys.dropFirst("shake ".count)))!
            noise.mix(Data(bytes.prefix(exchange.lockedBytes)))
            noise.mix(secret: try once.open(Data(bytes.prefix(exchange.lockedBytes))))
            _ = try noise.open(Data(bytes.dropFirst(exchange.lockedBytes).dropLast(Noise.tagBytes)))
            _ = try noise.open(Data(bytes.suffix(Noise.tagBytes)))
            let locked = try exchange.lock(to: host.publicIdentity.classical)
            var message = try noise.seal(locked.bytes)
            noise.mix(secret: locked.secret)
            message += try noise.seal(player.publicIdentity.bytes) + noise.seal(Data())
            return (right, "shake \(message.base64EncodedString())")
        }
        var (right, line) = try proof(of: someone(hybrid: true))
        #expect(throws: FormatError("The player asked for a weaker key exchange than both sides have.")) { try right.answer(line) }
        // The same lines from a player without one are taken.
        (right, line) = try proof(of: someone(hybrid: false))
        #expect(try right.answer(line).hasPrefix("shake "))
    }

    @Test func aHostCanRequireTheHybrid() throws {
        let host = try someone(hybrid: true)
        #expect(throws: FormatError.self) { try connect(someone(hybrid: false), host, requiresHybrid: true) }
        #expect(try connect(someone(hybrid: true), host, requiresHybrid: true).host.keyExchange == .hybrid)
    }

    @Test(arguments: [
        "", "hello", "hello citylimits/1 hybrid", "hello citylimits/1 hybrid AAAA", "hello citylimits/2 hybrid AAAA", "hello citylimits/1 magic AAAA",
        "shake AAAA", "GET / HTTP/1.1", String(repeating: "hello ", count: 5000),
    ])
    func aBadHelloIsRefused(line: String) throws {
        var host = HostHandshake(try someone(hybrid: true), requiresHybrid: false)
        #expect(throws: FormatError.self) { try host.answer(line) }
        // And the connection is over, whatever comes next.
        let hello = try PlayerHandshake(someone(hybrid: true), hostFingerprint: "", hostExchange: .hybrid).hello
        #expect(throws: FormatError.self) { try host.answer(hello) }
    }

    @Test func stepsOutOfOrderAreRefused() throws {
        let (player, host) = (try someone(hybrid: false), try someone(hybrid: false))
        var left = try PlayerHandshake(player, hostFingerprint: host.publicIdentity.fingerprint, hostExchange: .classical)
        var right = HostHandshake(host, requiresHybrid: false)
        #expect(throws: FormatError.self) { try left.finish("shake AAAA") }
        #expect(throws: FormatError.self) { try right.finish("sealed AAAA") }
        let keys = try right.answer(left.hello)
        _ = try left.prove(keys)
        #expect(throws: FormatError.self) { try left.prove(keys) }
    }

    @Test func aHandshakePlayedAgainIsRefused() throws {
        let (player, host) = (try someone(hybrid: true), try someone(hybrid: true))
        var lines: [String] = []
        _ = try connect(player, host) { _, line in
            lines.append(line)
            return line
        }
        var again = HostHandshake(host, requiresHybrid: false)
        _ = try again.answer(lines[0])
        #expect(throws: FormatError.self) { try again.answer(lines[2]) }
    }
}

struct SealedLinesTests {
    private func pair() throws -> (SealedLines, SealedLines) {
        let (player, host) = try connect(someone(hybrid: false), someone(hybrid: false))
        return (player, host.lines)
    }

    @Test func aLineRepeatedLeftOutOrMovedDoesNotOpen() throws {
        // Repeated, left out, and left out after one that came.
        for (isFirstSent, next) in [(true, 0), (false, 1), (true, 2)] {
            var (left, right) = try pair()
            let lines = try (0..<3).map { try left.seal("line \($0)") }
            if isFirstSent { #expect(try right.open(lines[0]) == "line 0") }
            #expect(throws: FormatError.self, "line \(next)") { try right.open(lines[next]) }
            // Nothing opens after that, the right one either.
            #expect(throws: FormatError.self) { try right.open(lines[isFirstSent ? 1 : 0]) }
        }
    }

    @Test func aSidesOwnLineDoesNotOpenForIt() throws {
        var (left, _) = try pair()
        let line = try left.seal("mine")
        #expect(throws: FormatError.self) { try left.open(line) }
    }

    @Test func linesHaveALimit() throws {
        var (left, right) = try pair()
        let longest = String(repeating: "x", count: SealedLines.maxBytes)
        let sealed = try left.seal(longest)
        #expect(sealed.utf8.count == SealedLines.maxSealedBytes)
        #expect(try right.open(sealed) == longest)
        #expect(throws: FormatError.self) { try left.seal(longest + "x") }
        #expect(throws: FormatError.self) { try left.seal("two\nlines") }
        // Neither counted as sent.
        #expect(try right.open(left.seal("")) == "")
    }

    @Test(arguments: ["", "hi", "sealed", "sealed ", "sealed !!!", "sealed AAAA", "SEALED AAAA", "sealed " + String(repeating: "A", count: 20_000)])
    func whatIsNotSealedDoesNotOpen(line: String) throws {
        var (_, right) = try pair()
        #expect(throws: FormatError.self) { try right.open(line) }
    }
}
