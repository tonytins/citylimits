import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork
@testable import CityLimitsServer

/// A region hosted as the game does it, with its players over loopback.
@MainActor
struct HostedRegionTests {
    private let temporary = try! TemporaryFolder()

    private func host(_ name: String = "region", isNew: Bool = true, port: Int = 0) -> HostedRegion {
        HostedRegion(.init(temporary.url.appendingPathComponent(name), isNew: isNew), port: port, version: "0.7.1", definitions: .base)
    }

    private func link(_ identity: Identity, to standing: HostedRegion.Standing, name: String, code: String? = nil) -> RegionLink {
        let region = KnownRegion(address: "localhost", port: standing.port, host: standing.host)
        return RegionLink(region, identity, code: code, name: name, version: "0.7.1", definitions: .base)
    }

    /// Runs them as a game does, frame after frame, until something is so.
    private func run(_ region: HostedRegion, _ links: RegionLink..., until isSo: () -> Bool) async throws -> Bool {
        let end = ContinuousClock.now + .seconds(60)
        while !isSo(), .now < end {
            region.update()
            for link in links { link.update(0.01) }
            try await Task.sleep(for: .milliseconds(10))
        }
        return isSo()
    }

    private func ask<Value: Sendable>(_ region: HostedRegion, _ work: @escaping @Sendable (RegionHost) throws(FormatError) -> Value) async throws -> Value {
        var answer: Result<Value, FormatError>?
        region.ask(work) { answer = $0 }
        #expect(try await run(region) { answer != nil })
        return try #require(answer).get()
    }

    @Test func aHostPlaysInTheirOwnRegionAndSoDoesAGuest() async throws {
        let region = host()
        #expect(region.standing == nil)
        var notices: [RegionHost.Notice] = []
        region.onNotice = { notices.append($0) }
        #expect(try await run(region) { region.standing != nil })
        let standing = try #require(region.standing)

        // The host is let in by their own region, and joins as anyone does.
        let (mine, theirs) = (try Identity.make(), try Identity.make())
        let me = mine.publicIdentity.fingerprint
        try await ask(region) { host throws(FormatError) in try host.admit(me, name: "Ann") }
        let own = link(mine, to: standing, name: "Ann")
        #expect(try await run(region, own) { own.stage == .withoutCity })
        own.found(name: "Port Town", seed: 2000) { _ in }
        #expect(try await run(region, own) { own.stage == .playing })

        let invite = try await ask(region) { host throws(FormatError) in try host.invite(address: "localhost", port: standing.port) }
        let guest = link(theirs, to: standing, name: "Bob", code: invite.code)
        let them = theirs.publicIdentity.fingerprint
        #expect(try await run(region, own, guest) { region.standing?.players.last?.state == .waiting && guest.stage == .waitingForTrust })
        try await ask(region) { host throws(FormatError) in try host.trust(them) }
        #expect(try await run(region, own, guest) { guest.stage == .withoutCity })
        var heard: [RegionClient.News] = []
        guest.onNews = { heard.append($0) }
        own.chat("Welcome") { _ in }
        #expect(try await run(region, own, guest) { heard == [.said(by: "Ann", "Welcome")] })
        #expect(region.standing?.cities == [.init(id: "port-town", name: "Port Town", mayor: me)])
        #expect(try await run(region) { notices.count == 6 })

        // What the region won't do is said, and changes nothing.
        await #expect(throws: FormatError.self) { try await ask(region) { host throws(FormatError) in try host.elect(them, mayorOf: "port-town") } }
        region.close()
        #expect(try await run(region, own, guest) { region.stage == .closed(nil) && own.stage == .ended(.refused(.closing)) })
        #expect(region.waitUntilClosed(seconds: 1))

        // It opens again as it was.
        let again = host(isNew: false)
        #expect(try await run(again) { again.standing != nil })
        #expect(again.standing?.cities.map(\.name) == ["Port Town"] && again.standing?.players.map(\.name) == ["Ann", "Bob"])
        #expect(again.waitUntilClosed(seconds: 20))
    }

    @Test func aRegionThatCannotOpenSaysWhy() async throws {
        let first = host()
        #expect(try await run(first) { first.standing != nil })
        let port = try #require(first.standing).port
        func reason(_ region: HostedRegion) async throws -> String? {
            #expect(try await run(region) { if case .closed = region.stage { true } else { false } })
            if case .closed(let problem) = region.stage { return problem?.message }
            return nil
        }
        #expect(try await reason(host(isNew: false)) == "Another server has the region open.")
        #expect(try await reason(host("other", port: port)) == "Port \(port) is already in use.")
        #expect(try await reason(host("nothing", isNew: false))?.hasPrefix("There's no region at") == true)
        #expect(first.waitUntilClosed(seconds: 20))
    }

    @Test func anAddressOthersCanUseComesFirst() {
        let ranks = ["192.168.1.2", "10.0.0.1", "172.20.1.1", "172.32.0.1", "100.64.0.1", "fd00::1", "127.0.0.1", "169.254.1.1", "::1", "fe80::1", "fe80::1%en0"].map(LocalAddresses.rank)
        #expect(ranks == [0, 0, 0, 1, 1, 2, nil, nil, nil, nil, nil])
    }
}
