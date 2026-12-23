import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork
@testable import CityLimitsServer

/// A region hosted as the game does it, with its players over loopback.
@MainActor
struct HostedRegionTests {
    private let temporary = try! TemporaryFolder()

    private func host(_ name: String = "region", _ start: HostedRegion.Start = .new(RegionLand(seed: 2000)), port: Int? = 0) -> HostedRegion {
        HostedRegion(.init(temporary.url.appendingPathComponent(name), start), port: port, version: "0.7.1", definitions: .base)
    }

    private func link(_ identity: Identity, to standing: HostedRegion.Standing, name: String, code: String? = nil) -> RegionLink {
        let region = KnownRegion(address: "localhost", port: standing.port ?? 0, host: standing.host)
        return RegionLink(region, identity, code: code, name: name, version: "0.7.1", art: ArtCache(folder: temporary.url.appendingPathComponent("art")))
    }

    /// Runs them as a game does, frame after frame, until something is so. Players left out
    /// of it say nothing, and the region gives up on them in 30 seconds.
    private func run(_ region: HostedRegion, _ links: RegionLink..., until isSo: () -> Bool) -> Bool {
        let end = ContinuousClock.now + .seconds(60)
        while !isSo(), .now < end {
            region.update()
            for link in links { link.update(0.01) }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return isSo()
    }

    private func ask<Value: Sendable>(_ region: HostedRegion, _ work: @escaping @Sendable (RegionHost) throws(FormatError) -> Value) throws -> Value {
        var answer: Result<Value, FormatError>?
        region.ask(work) { answer = $0 }
        #expect(run(region) { answer != nil })
        return try #require(answer).get()
    }

    @Test func aHostPlaysInTheirOwnRegionAndSoDoesAGuest() throws {
        let region = host()
        #expect(region.standing == nil)
        var notices: [RegionHost.Notice] = []
        region.onNotice = { notices.append($0) }
        #expect(run(region) { region.standing != nil })
        let standing = try #require(region.standing)

        // The host is let in by their own region, and joins as anyone does.
        let (mine, theirs) = (try Identity.make(), try Identity.make())
        let me = mine.publicIdentity.fingerprint
        try ask(region) { host throws(FormatError) in try host.admit(me, name: "Ann") }
        let own = link(mine, to: standing, name: "Ann")
        #expect(run(region, own) { own.stage == .withoutCity })
        own.found(.northwest, name: "Port Town") { _ in }
        #expect(run(region, own) { own.stage == .playing })

        let invite = try ask(region) { host throws(FormatError) in try host.invite(address: "localhost", port: standing.port ?? 0) }
        let guest = link(theirs, to: standing, name: "Bob", code: invite.code)
        let them = theirs.publicIdentity.fingerprint
        #expect(run(region, own, guest) { region.standing?.players.last?.state == .waiting && guest.stage == .waitingForTrust })
        try ask(region) { host throws(FormatError) in try host.trust(them) }
        #expect(run(region, own, guest) { guest.stage == .withoutCity })
        var heard: [RegionClient.News] = []
        guest.onNews = { heard.append($0) }
        own.chat("Welcome") { _ in }
        #expect(run(region, own, guest) { heard == [.said(by: "Ann", .mayor, "Welcome")] })
        #expect(region.standing?.cities == [.init(id: "northwest", name: "Port Town", mayor: me)])
        #expect(run(region, own, guest) { notices.count == 5 })

        // What the region won't do is said, and changes nothing.
        #expect(throws: FormatError.self) { try ask(region) { host throws(FormatError) in try host.elect(them, mayorOf: "northwest") } }
        region.close()
        #expect(run(region, own, guest) { region.stage == .closed(nil) && own.stage == .ended(.refused(.closing)) })
        #expect(region.waitUntilClosed(seconds: 1))

        // It opens again as it was.
        let again = host("region", .asItIs)
        #expect(run(again) { again.standing != nil })
        #expect(again.standing?.cities.map(\.name) == ["Port Town"] && again.standing?.players.map(\.name) == ["Ann", "Bob"])
        #expect(again.waitUntilClosed(seconds: 20))
    }

    @Test func aPlayerHasEveryCityOfARegionWithNoPort() throws {
        let region = host(port: nil)
        #expect(run(region) { region.standing != nil })
        let (standing, mine) = (try #require(region.standing), try Identity.make())
        #expect(standing.port == nil)
        let me = mine.publicIdentity.fingerprint
        try ask(region) { host throws(FormatError) in try host.admit(me, name: "Ann") }
        let own = RegionLink(
            KnownRegion(address: "localhost", port: 0, host: standing.host), mine, code: nil, name: "Ann", version: "0.7.1", art: ArtCache(folder: temporary.url), dial: region.dial)
        #expect(run(region, own) { own.stage == .withoutCity })

        for (quarter, name) in [(RegionLand.Quarter.northwest, "Port Town"), (.southeast, "Hill Town")] {
            let moved = try ask(region) { host throws(FormatError) in
                try host.found(quarter, name: name)
                return try host.move(me, to: quarter.rawValue)
            }
            #expect(moved && run(region, own) { own.stage == .playing && own.city?.name == name })
            var answer: RegionClient.Answer?
            own.request(.setTaxRate(quarter.number + 3)) { answer = $0 }
            #expect(run(region, own) { answer != nil } && answer == .city(.done))
        }
        #expect(try ask(region) { host throws(FormatError) in try host.move(me, to: "northwest") })
        #expect(run(region, own) { own.stage == .playing && own.city?.name == "Port Town" } && own.city?.budget.taxRate == 3)

        // A connection that breaks is made again the same way.
        own.pipe?.close()
        #expect(run(region, own) { own.stage == .broken } && run(region, own) { own.stage == .playing })

        // The clock waits while it's held, and goes on after.
        try ask(region) { host throws(FormatError) in host.isHeld = true }
        let held = try ask(region) { host throws(FormatError) in host.region.cities.map(\.city.tickCount) }
        Thread.sleep(forTimeInterval: 0.5)
        #expect(try ask(region) { host throws(FormatError) in host.region.cities.map(\.city.tickCount) } == held)
        try ask(region) { host throws(FormatError) in host.isHeld = false }
        func steps() throws -> [Int] { try ask(region) { host throws(FormatError) in host.region.cities.map(\.city.tickCount) } }
        let before = try steps()
        #expect(run(region, own) { own.city.map { $0.tickCount > before[0] + 2 } == true })
        // Only the city the player is in runs.
        let after = try steps()
        #expect(after[0] > before[0] && after[1] == before[1])
        #expect(region.waitUntilClosed(seconds: 20))
    }

    @Test func aRegionThatCannotOpenSaysWhy() throws {
        let first = host()
        #expect(run(first) { first.standing != nil })
        let port = try #require(first.standing?.port)
        func reason(_ region: HostedRegion) -> String? {
            #expect(run(region) { if case .closed = region.stage { true } else { false } })
            if case .closed(let problem) = region.stage { return problem?.message }
            return nil
        }
        #expect(reason(host("region", .asItIs)) == "Another server has the region open.")
        #expect(reason(host("other", port: port)) == "Port \(port) is already in use.")
        #expect(reason(host("nothing", .asItIs))?.hasPrefix("There's no region at") == true)
        #expect(first.waitUntilClosed(seconds: 20))
    }

    @Test func anAddressOthersCanUseComesFirst() {
        let ranks = ["192.168.1.2", "10.0.0.1", "172.20.1.1", "172.32.0.1", "100.64.0.1", "fd00::1", "127.0.0.1", "169.254.1.1", "::1", "fe80::1", "fe80::1%en0"].map(LocalAddresses.rank)
        #expect(ranks == [0, 0, 0, 1, 1, 2, nil, nil, nil, nil, nil])
    }
}
