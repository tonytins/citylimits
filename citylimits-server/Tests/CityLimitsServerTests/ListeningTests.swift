import CityLimitsCore
import CityLimitsNetwork
import Dispatch
import Foundation
import Testing

@testable import CityLimitsServer

/// The program listening, on a thread of its own, and talked to as a person and a player would.
private final class Program: Sendable {
    private let input = Inbox<String?>()
    let output = Inbox<String>()
    private let code = Inbox<Int32>()

    init(_ arguments: [String]) {
        Thread.detachNewThread { [input, output, code] in
            let runner = ServerRunner(
                version: "0.7.1+abc", definitions: { (.base, []) }, input: { input.next(before: .now() + 600) ?? nil }, output: { output.put($0) },
                error: { output.put($0) })
            code.put(runner.run(arguments))
        }
    }

    /// Says a line and returns the answer, which `isAnswer` tells from events between.
    func ask(_ line: String) throws -> String {
        input.put(line)
        return try said { $0.hasPrefix(#"{"ok""#) }
    }

    func said(_ isWanted: (String) -> Bool) throws -> String {
        while let line = output.next(before: .now() + 20) { if isWanted(line) { return line } }
        throw FormatError("The program said nothing.")
    }

    func exitCode() -> Int32? {
        input.put(nil)
        return code.next(before: .now() + 20)
    }
}

struct ListeningTests {
    private let temporary = try! TemporaryFolder()

    private func text(_ line: String, _ key: String) throws -> String {
        var fields = try JSONFields(JSON.parse(line), at: "")
        return try fields.requiredString(key)
    }

    /// A client and its connection, run until something is so.
    private final class NetworkPlayer {
        let client: RegionClient
        private let inbox = Inbox<LineEvent>()
        private var pipe: LinePipe?

        init(_ identity: Identity, _ invite: Invite) throws {
            var send: (String) -> Void = { _ in }
            client = try RegionClient(
                identity, hostFingerprint: invite.fingerprint, hostExchange: invite.exchange, code: invite.code, name: "Ann", version: "0.7.1", definitions: .base,
                send: { send($0) })
            LineDialer.connect(to: invite.address, port: invite.port) { [inbox] in inbox.put($0) }
            send = { [unowned self] in pipe?.send($0) }
        }

        func run(seconds: Double = 20, until isSo: (RegionClient) -> Bool) -> Bool {
            let end = DispatchTime.now() + seconds
            while !isSo(client), .now() < end {
                switch inbox.next(before: .now() + 0.02) {
                case .opened(let pipe):
                    self.pipe = pipe
                    client.start()
                    pipe.readMore()
                case .line(_, let line): client.receive(line)
                case .readAll: pipe?.readMore()
                case .closed: client.connectionClosed()
                case .failed, nil: break
                }
                client.run(steps: 100)
            }
            return isSo(client)
        }

        func hangUp() { pipe?.close() }
    }

    @Test func aPlayerJoinsTheProgramOverTheNetwork() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let program = Program([folder, "--new", "--listen", "0"])
        let listening = try program.said { _ in true }
        #expect(listening.hasPrefix(#"{"event":"listening","port":"#))
        let invite = try Invite(text: text(program.ask(#"{"do":"invite","address":"localhost"}"#), "invite"))
        #expect(try program.ask(#"{"do":"run","steps":1}"#).hasPrefix(#"{"ok":false"#))

        let identity = try Identity.make()
        let player = try NetworkPlayer(identity, invite)
        #expect(player.run { $0.stage == .waitingForTrust })
        let waiting = try text(program.said { $0.hasPrefix(#"{"event":"waiting""#) }, "player")
        #expect(waiting == identity.publicIdentity.fingerprint)
        #expect(try program.ask(#"{"do":"trust","player":"\#(waiting)"}"#) == #"{"ok":true}"#)
        #expect(player.run { $0.stage == .withoutCity })
        player.client.found(name: "Port Town", seed: 2000)
        #expect(player.run { $0.stage == .playing })
        #expect(try program.ask(#"{"do":"set","speed":"superFast"}"#) == #"{"ok":true,"speed":"superFast","disasters":"Fire Flood Earthquake Meltdown PlaneCrash Shipwreck Tornado Monster","requiresHybrid":false}"#)
        player.client.request(.setTaxRate(9))
        let start = player.client.city?.tickCount ?? 0
        #expect(player.run { ($0.city?.tickCount ?? 0) > start + 200 && $0.city?.budget.taxRate == 9 })
        #expect(player.client.stage == .playing)
        #expect(try program.ask(#"{"do":"players"}"#).contains(#""name":"Ann","state":"here","city":"port-town"}"#))

        // The end of the input isn't the end of the program, and stopping tells who's there.
        #expect(try program.ask(#"{"do":"stop"}"#) == #"{"ok":true}"#)
        #expect(player.run { $0.stage == .ended(.refused(.closing)) })
        #expect(program.exitCode() == 0)
        let region = try Region(opening: URL(fileURLWithPath: folder), definitions: .base, warn: { _ in })
        #expect(region.step >= start + 200)
    }

    @Test func aConnectionThatBreaksIsTheHostsToNotice() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let program = Program([folder, "--new", "--listen", "0"])
        _ = try program.said { _ in true }
        let invite = try Invite(text: text(program.ask(#"{"do":"invite","address":"localhost"}"#), "invite"))
        let player = try NetworkPlayer(.make(), invite)
        #expect(player.run { $0.stage == .waitingForTrust })
        player.hangUp()
        #expect(player.run { $0.stage == .ended(.lost) })
        var players = ""
        for _ in 0..<100 where players != #"{"ok":true,"players":[]}"# { players = try program.ask(#"{"do":"players"}"#) }
        #expect(players == #"{"ok":true,"players":[]}"#)
        _ = try program.ask(#"{"do":"stop"}"#)
        #expect(program.exitCode() == 0)
    }
}
