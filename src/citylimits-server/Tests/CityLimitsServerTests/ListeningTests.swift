import CityLimitsCore
import Dispatch
import Foundation
import Testing

@testable import CityLimitsNetwork
@testable import CityLimitsServer

/// The program listening, on a thread of its own, and talked to as a person and a player would.
private final class Program: Sendable {
    private let input = Inbox<String?>()
    let output = Inbox<String>()
    private let code = Inbox<Int32>()

    init(_ arguments: [String]) {
        Thread.detachNewThread { [input, output, code] in
            let runner = ServerRunner(
                version: "0.7.1+abc", definitions: { _ in (.base, []) }, input: { input.next(before: .now() + 600) ?? nil }, output: { output.put($0) },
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

    private func link(_ identity: Identity, _ invite: Invite, version: String = "0.7.1") -> RegionLink {
        RegionLink(KnownRegion(invite), identity, code: invite.code, name: "Ann", version: version, art: ArtCache(folder: temporary.url.appendingPathComponent("art")))
    }

    /// Runs links as a game does, until something is so.
    private func run(_ links: RegionLink..., seconds: Double = 30, until isSo: () -> Bool) -> Bool {
        let end = DispatchTime.now() + seconds
        while !isSo(), .now() < end {
            for link in links { link.update(0.01) }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return isSo()
    }

    /// Starts a program with a player in it who has founded a city.
    private func playing(_ folder: String) throws -> (Program, RegionLink, port: Int) {
        let program = Program([folder, "--new", "--listen", "0"])
        _ = try program.said { _ in true }
        let invite = try Invite(text: text(program.ask(#"{"do":"invite","address":"localhost"}"#), "invite"))
        let identity = try Identity.make()
        let link = link(identity, invite)
        try #require(run(link) { link.stage == .waitingForTrust })
        _ = try program.ask(#"{"do":"trust","player":"\#(identity.publicIdentity.fingerprint)"}"#)
        try #require(run(link) { link.stage == .withoutCity })
        link.found(.northwest, name: "Port Town") { _ in }
        try #require(run(link) { link.stage == .playing })
        return (program, link, invite.port)
    }

    @Test func aPlayerJoinsTheProgramOverTheNetwork() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let program = Program([folder, "--new", "--listen", "0"])
        let listening = try program.said { _ in true }
        #expect(listening.hasPrefix(#"{"event":"listening","port":"#))
        let invite = try Invite(text: text(program.ask(#"{"do":"invite","address":"localhost"}"#), "invite"))
        #expect(try program.ask(#"{"do":"run","steps":1}"#).hasPrefix(#"{"ok":false"#))

        let identity = try Identity.make()
        let link = link(identity, invite)
        #expect(run(link) { link.stage == .waitingForTrust })
        let waiting = try text(program.said { $0.hasPrefix(#"{"event":"waiting""#) }, "player")
        #expect(waiting == identity.publicIdentity.fingerprint)
        #expect(try program.ask(#"{"do":"trust","player":"\#(waiting)"}"#) == #"{"ok":true}"#)
        #expect(run(link) { link.stage == .withoutCity })
        link.found(.northwest, name: "Port Town") { _ in }
        #expect(run(link) { link.stage == .playing })
        #expect(try program.ask(#"{"do":"set","speed":"superFast"}"#) == #"{"ok":true,"speed":"superFast","disasters":"Fire Flood Earthquake Meltdown PlaneCrash Shipwreck Tornado Monster","requiresHybrid":false,"agents":"off"}"#)
        // The answer comes with the city already changed.
        var taxWhenAnswered: Int?
        link.request(.setTaxRate(9)) { _ in taxWhenAnswered = link.city?.budget.taxRate }
        var refusal: RegionClient.Answer?
        link.request(.setTaxRate(99)) { refusal = $0 }
        let start = link.city?.tickCount ?? 0
        #expect(run(link) { (link.city?.tickCount ?? 0) > start + 200 && taxWhenAnswered != nil && refusal != nil })
        #expect(taxWhenAnswered == 9 && refusal == .city(.refused(.taxRateOutOfRange)))
        #expect(link.stage == .playing && link.speed == .superFast)
        #expect(try program.ask(#"{"do":"players"}"#).contains(#""name":"Ann","role":"mayor","state":"here","city":"northwest"}"#))

        // The end of the input isn't the end of the program, and stopping tells who's there.
        #expect(try program.ask(#"{"do":"stop"}"#) == #"{"ok":true}"#)
        #expect(run(link) { link.stage == .ended(.refused(.closing)) })
        #expect(program.exitCode() == 0)
        let region = try Region(opening: URL(fileURLWithPath: folder), definitions: .base, warn: { _ in })
        #expect(region.step >= start + 200)
    }

    @Test func anAgentWatchesOverTheNetwork() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let (program, mayor, _) = try playing(folder)
        #expect(try program.ask(#"{"do":"invite","address":"localhost","as":"agent"}"#).hasPrefix(#"{"ok":false"#))
        #expect(try program.ask(#"{"do":"set","agents":"chat"}"#).hasSuffix(#""agents":"chat"}"#))
        #expect(try program.ask(#"{"do":"invite","address":"localhost","as":"robot"}"#).hasPrefix(#"{"ok":false"#))
        let invite = try Invite(text: text(program.ask(#"{"do":"invite","address":"localhost","as":"agent"}"#), "invite"))
        let agent = RegionLink(
            KnownRegion(invite), try .make(), code: invite.code, name: "Bot", isAgent: true, version: "0.7.1", art: ArtCache(folder: temporary.url.appendingPathComponent("art")))
        #expect(run(mayor, agent) { agent.stage == .waitingForTrust })
        let waiting = try program.said { $0.contains(#""name":"Bot""#) }
        #expect(waiting.contains(#""role":"agent""#))
        _ = try program.ask(#"{"do":"trust","player":"\#(text(waiting, "player"))"}"#)
        #expect(run(mayor, agent) { agent.stage == .withoutCity })
        agent.visit(.northwest)
        #expect(run(mayor, agent) { agent.stage == .playing })
        // The mayor leaves, and the clock with them. The agent's still there.
        mayor.leave()
        _ = try program.said { $0.hasPrefix(#"{"event":"left""#) }
        let before = try program.ask(#"{"do":"status"}"#)
        _ = run(agent, seconds: 1) { false }
        #expect(try program.ask(#"{"do":"status"}"#) == before && agent.stage == .playing)
    }

    @Test func aConnectionThatBreaksIsMadeAgain() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let (program, link, _) = try playing(folder)
        let before = try #require(link.city)
        link.pipe?.close()
        var answer: RegionClient.Answer? = .refused("never")
        link.request(.setTaxRate(3)) { answer = $0 }
        #expect(run(link) { link.stage == .broken })
        // Nothing is left waiting, and the city stays on the screen while it stands still.
        #expect(answer == nil && link.city === before && link.speed == .paused)
        #expect(run(link) { link.stage == .playing })
        #expect(link.city !== before)
        let there = try #require(link.city)
        #expect(run(link) { there.tickCount > before.tickCount })
        link.leave()
        #expect(link.stage == .ended(.left))
        _ = try program.said { $0.hasPrefix(#"{"event":"left""#) }
        _ = try program.said { $0.hasPrefix(#"{"event":"left""#) }
        _ = try program.ask(#"{"do":"stop"}"#)
        #expect(program.exitCode() == 0)
    }

    @Test func aPlayerWaitsForAHostWhoWentAwayAndComesBack() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let (program, link, port) = try playing(folder)
        link.request(.setTaxRate(4)) { _ in }
        #expect(run(link) { link.city?.budget.taxRate == 4 })
        // As when the host's computer sleeps: the connection goes, and nobody is there for a while.
        link.pipe?.close()
        // Before then it would still say goodbye, which ends a link for good.
        _ = try program.said { $0.hasPrefix(#"{"event":"left""#) }
        _ = try program.ask(#"{"do":"stop"}"#)
        #expect(program.exitCode() == 0)
        #expect(run(link) { link.stage == .broken })
        _ = run(link, seconds: 2) { false }
        #expect(link.stage == .broken || link.stage == .connecting)
        let again = Program([folder, "--listen", "\(port)"])
        _ = try again.said { $0.contains("listening") }
        #expect(run(link) { link.stage == .playing && link.city?.budget.taxRate == 4 })
        _ = try again.ask(#"{"do":"stop"}"#)
        #expect(again.exitCode() == 0)
    }

    @Test func whoeverCannotJoinHearsWhyAndIsNotTriedAgain() throws {
        let folder = temporary.url.appendingPathComponent("region").path
        let program = Program([folder, "--new", "--listen", "0"])
        _ = try program.said { _ in true }
        let invite = try Invite(text: text(program.ask(#"{"do":"invite","address":"localhost"}"#), "invite"))
        let old = link(try .make(), invite, version: "0.6.9")
        #expect(run(old) { old.stage == .ended(.refused(.version("0.7.1"))) })
        let region = try KnownRegion(Invite(text: invite.text.replacingOccurrences(of: invite.fingerprint, with: String(repeating: "0", count: 64))))
        let wrong = RegionLink(region, try .make(), code: invite.code, name: "Ann", version: "0.7.1", art: ArtCache(folder: temporary.url))
        #expect(run(wrong) { if case .ended(.failed) = wrong.stage { true } else { false } })
        _ = try program.ask(#"{"do":"stop"}"#)
        #expect(program.exitCode() == 0)
        let nobody = link(try .make(), invite)
        #expect(run(nobody) { nobody.stage == .ended(.unreachable) }, "\(nobody.stage)")
    }
}
