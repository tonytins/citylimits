import CityLimitsCore
import Crypto
import Foundation
import Synchronization
import Testing

@testable import CityLimitsNetwork

/// Whole conversations, recorded with everything random in them, which both sides play again word
/// for word. They were recorded on a Mac, so on Linux they check that its cryptography agrees
/// with Apple's. `docs/network.md` says how the files read, and `check.py` beside them checks
/// them with code of its own.
struct ConversationTests {
    @Test(arguments: KeyExchange.allCases)
    func aRecordedConversationGoesTheSameWay(exchange: KeyExchange) throws {
        let file = try #require(Bundle.module.url(forResource: "Conversations", withExtension: nil)).appendingPathComponent("\(exchange.rawValue).txt")
        let recorded = try String(contentsOf: file, encoding: .utf8)
        var values: [String: [Data]] = [:]
        for line in recorded.split(separator: "\n") where line.hasPrefix("! ") {
            let words = line.split(separator: " ")
            values[String(words[1]), default: []] += try words.dropFirst(2).map { try #require(Data(hex: String($0))) }
        }
        func identity(_ who: String) throws -> Identity {
            let seeds = try #require(values[who])
            return try Identity(classical: KeyExchange.classical.key(seed: seeds[0]), hybrid: seeds.count > 1 ? KeyExchange.hybrid.key(seed: seeds[1]) : nil)
        }
        let once = try exchange.key(seed: #require(values["once"]?.first))
        let locks = Mutex(try #require(values["lock"]))
        let source = Handshake.Source(
            makeKey: { _ throws(FormatError) in once },
            lock: { _, _ throws(FormatError) in
                locks.withLock { left in
                    defer { left.removeFirst(2) }
                    return Locked(bytes: left[0], secret: SymmetricKey(data: left[1]))
                }
            })
        #expect(try Self.converse(identity("player"), identity("host"), source).joined(separator: "\n") == recorded.split(separator: "\n").filter { !$0.hasPrefix("!") && !$0.hasPrefix("#") }.joined(separator: "\n"))
    }

    /// Records the conversations again into the folder the variable names, for a new version of
    /// the handshake.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CITYLIMITS_RECORD"] != nil), arguments: KeyExchange.allCases)
    func record(exchange: KeyExchange) throws {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CITYLIMITS_RECORD"]!)
        let isHybrid = exchange == .hybrid
        func someone() throws -> Identity { try Identity(classical: KeyExchange.classical.makeKey(), hybrid: isHybrid ? KeyExchange.hybrid.makeKey() : nil) }
        let (player, host, once) = (try someone(), try someone(), try exchange.makeKey())
        let locks = Mutex<[Locked]>([])
        let source = Handshake.Source(
            makeKey: { _ throws(FormatError) in once },
            lock: { exchange, key throws(FormatError) in
                let made = try exchange.lock(to: key)
                locks.withLock { $0.append(made) }
                return made
            })
        let lines = try Self.converse(player, host, source)
        func seeds(_ identity: Identity) -> String { [identity.classical.seed.hex, identity.hybrid?.seed.hex].compactMap(\.self).joined(separator: " ") }
        var text = "# A \(exchange.rawValue) handshake and a few lines. docs/network.md says how to read it.\n"
        text += "! player \(seeds(player))\n! host \(seeds(host))\n! once \(once.seed.hex)\n"
        for lock in locks.withLock({ $0 }) { text += "! lock \(lock.bytes.hex) \(lock.secret.withUnsafeBytes { $0.hex })\n" }
        try (text + lines.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent("\(exchange.rawValue).txt"), atomically: true, encoding: .utf8)
    }

    // The conversation's lines as they go over the network, with what's inside the sealed ones.
    private static func converse(_ player: Identity, _ host: Identity, _ source: Handshake.Source) throws -> [String] {
        var lines: [String] = []
        func send(_ mark: String, _ line: String) -> String {
            lines.append("\(mark) \(line)")
            return line
        }
        var left = try PlayerHandshake(player, hostFingerprint: host.publicIdentity.fingerprint, hostExchange: host.hybrid == nil ? .classical : .hybrid, source: source)
        var right = HostHandshake(host, requiresHybrid: false, source: source)
        let keys = send("<", try right.answer(send(">", left.hello)))
        let last = send("<", try right.answer(send(">", left.prove(keys))))
        var sealed = try left.finish(last)
        func say(_ mark: String, _ text: String, _ line: String) -> String {
            lines.append("= \(text)")
            return send(mark, line)
        }
        var joined = try right.finish(say(">", "a first line", sealed.seal("a first line")))
        #expect(joined.identity == player.publicIdentity && joined.line == "a first line")
        #expect(try sealed.open(say("<", "ok", joined.lines.seal("ok"))) == "ok")
        #expect(try joined.lines.open(say(">", "rename Østerbro", sealed.seal("rename Østerbro"))) == "rename Østerbro")
        #expect(try joined.lines.open(say(">", "", sealed.seal(""))) == "")
        return lines
    }
}
