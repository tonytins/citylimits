@testable import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork
@testable import CityLimitsServer

/// A host and the players connected to it, with the lines between them passed by hand.
private final class Table {
    final class Guest {
        let client: RegionClient
        let id: Int
        var toHost: [String] = []
        var toClient: [String] = []
        var isOpen = true
        var answers: [Int: String] = [:]
        var news: [RegionClient.News] = []
        /// Changes a line the host sent on its way.
        var onTheWay: (String) -> String = { $0 }

        init(_ identity: Identity, _ invite: Invite, id: Int, name: String, isAgent: Bool, version: String, art: ArtCache, knowsCode: Bool, visiting: RegionLand.Quarter?) throws {
            self.id = id
            var send: (String) -> Void = { _ in }
            client = try RegionClient(
                identity, hostFingerprint: invite.fingerprint, hostExchange: invite.exchange, code: knowsCode ? invite.code : nil, name: name, isAgent: isAgent, version: version,
                art: art, visiting: visiting, send: { send($0) })
            send = { [unowned self] in toHost.append($0) }
            client.onNews = { [unowned self] in news.append($0) }
            client.onAnswer = { [unowned self] number, answer in
                answers[number] = switch answer {
                case .city(.refused(let reason)): "\(reason)"
                case .city(.built(let result)) where !result.changed: "\(result.reason)"
                case .city: "taken"
                case .refused(let reason): reason
                }
            }
        }
    }

    let region: Region
    let host: RegionHost
    /// Where the players keep what they fetch.
    let art: ArtCache
    var notices: [RegionHost.Notice] = []
    var guests: [Guest] = []
    private var lastID = 0

    init(_ folder: URL, isNew: Bool = true, size: RegionLand.Size = .four, definitions: CityDefinitions = .base) throws {
        if isNew { try Region.create(at: folder, year: 1950, land: RegionLand(seed: 2000, size: size)) }
        region = try Region(opening: folder, definitions: definitions, warn: { _ in })
        var notice: (RegionHost.Notice) -> Void = { _ in }
        art = ArtCache(folder: folder.deletingLastPathComponent().appendingPathComponent("fetched"))
        host = try RegionHost(region, version: "0.7.1+abc", warn: { Issue.record("\($0)") }, onNotice: { notice($0) })
        notice = { [unowned self] in notices.append($0) }
    }

    func invite(as role: RegionRole = .mayor) throws -> Invite { try host.invite(address: "localhost", port: 1, as: role) }

    @discardableResult
    func connect(
        _ identity: Identity, _ invite: Invite, name: String = "Ann", isAgent: Bool = false, version: String = "0.7.1+other", knowsCode: Bool = true,
        visiting: RegionLand.Quarter? = nil
    ) throws -> Guest {
        lastID += 1
        let guest = try Guest(identity, invite, id: lastID, name: name, isAgent: isAgent, version: version, art: art, knowsCode: knowsCode, visiting: visiting)
        guests.append(guest)
        host.connect(guest.id, address: "there", send: { guest.toClient.append($0) }, close: { guest.isOpen = false })
        guest.client.start()
        settle()
        return guest
    }

    /// Passes lines until nobody has any more to say.
    func settle() {
        var isQuiet = false
        while !isQuiet {
            isQuiet = true
            for guest in guests where guest.isOpen || !guest.toClient.isEmpty {
                let (toHost, toClient) = (guest.toHost, guest.toClient)
                (guest.toHost, guest.toClient) = ([], [])
                for line in toHost where guest.isOpen { host.receive(line, from: guest.id) }
                for line in toClient { guest.client.receive(guest.onTheWay(line)) }
                if !toHost.isEmpty || !toClient.isEmpty { isQuiet = false }
            }
        }
        for guest in guests { while guest.client.run(steps: 1000) > 0 {} }
    }

    /// Who joined last under a name.
    func visitor(_ name: String) -> RegionHost.Visitor? {
        for case .joined(let visitor) in notices.reversed() where visitor.name == name { return visitor }
        return nil
    }

    func drop(_ guest: Guest) {
        guest.isOpen = false
        guest.client.connectionClosed()
        host.disconnect(guest.id)
    }

    /// Lets time pass for everyone, a quarter of a second at a time.
    func wait(_ seconds: Double) throws {
        for _ in 0..<Int(seconds * 4) {
            try host.advance(0.25)
            for guest in guests where guest.isOpen { guest.client.wait(seconds: 0.25) }
            settle()
        }
    }

    /// A player who's trusted and has founded a city.
    @discardableResult
    func settled(_ identity: Identity, name: String = "Ann", city: String = "Port Town", in quarter: RegionLand.Quarter = .northwest) throws -> Guest {
        let guest = try connect(identity, invite(), name: name)
        try host.trust(identity.publicIdentity.fingerprint)
        settle()
        guest.client.found(quarter, name: city)
        settle()
        return guest
    }

    /// Someone who's trusted to watch.
    @discardableResult
    func watching(_ identity: Identity, name: String, as role: RegionRole) throws -> Guest {
        let guest = try connect(identity, invite(as: role), name: name, isAgent: role == .agent)
        try host.trust(identity.publicIdentity.fingerprint)
        settle()
        return guest
    }

    func isAlike(_ guest: Guest) throws -> Bool {
        guard guest.client.stage == .playing, let id = guest.client.visiting?.rawValue ?? guest.client.cityID, let copy = guest.client.city else { return false }
        let city = try region.city(id).city
        return copy.tickCount == city.tickCount && copy.checksum() == city.checksum() && copy.randomDisasters == city.randomDisasters
    }
}

struct RegionHostTests {
    private let temporary = try! TemporaryFolder()
    private let ann = try! Identity.make()
    private let bob = try! Identity.make()

    private func table(_ name: String = "region") throws -> Table { try Table(temporary.url.appendingPathComponent(name)) }
    private func fingerprint(_ identity: Identity) -> String { identity.publicIdentity.fingerprint }
    private func command(_ line: String) throws -> CityCommand { try CityCommand(line: line) }

    @Test func aNewcomerIsTrustedFoundsACityAndPlaysIt() throws {
        let table = try table()
        let guest = try table.connect(ann, table.invite())
        #expect(guest.client.stage == .waitingForTrust)
        #expect(table.host.players.map(\.state) == [.waiting])
        // Nothing runs, and nothing is given away, while they wait.
        guest.client.found(.northwest, name: "Early")
        try table.wait(1)
        #expect(table.region.cities.isEmpty && !guest.isOpen && guest.client.stage == .ended(.refused(.garbled)))

        let again = try table.connect(ann, table.invite())
        try table.host.trust(fingerprint(ann))
        table.settle()
        #expect(again.client.stage == .withoutCity)
        #expect(throws: FormatError.self) { try table.host.trust(fingerprint(ann)) }
        let founding = again.client.found(.northwest, name: "Port Town")
        table.settle()
        #expect(again.answers[founding] == "taken" && again.client.cityID == "northwest")
        #expect(try table.isAlike(again))

        let road = again.client.request(try command("build Road 40 40 60 40"))
        let tax = again.client.request(try command("tax 99"))
        table.settle()
        #expect(again.answers[tax] == "taxRateOutOfRange")
        try table.host.set(speed: .superFast)
        try table.wait(60)
        #expect(again.answers[road] != nil && again.client.speed == .superFast)
        // Over two years, through saves and checksums.
        #expect(table.region.step > (1953 - CityCalendar.startYear) * CityCalendar.stepsPerYear)
        #expect(try table.isAlike(again))
        #expect(table.notices.last.map { if case .founded(_, "northwest", "Port Town") = $0 { true } else { false } } == true)
    }

    @Test func everyoneKnowsTheLandAndWhoseQuartersAreTaken() throws {
        let table = try table()
        let guest = try table.settled(ann)
        #expect(guest.client.land?.ground == RegionLand(seed: 2000) && guest.client.land?.name == "region" && guest.client.settled == [.northwest: "Port Town"])
        let other = try table.connect(bob, table.invite(), name: "Bob")
        // Who's still waiting is told nothing.
        #expect(other.client.land == nil && other.client.settled.isEmpty)
        try table.host.trust(fingerprint(bob))
        table.settle()
        #expect(other.client.land?.ground == RegionLand(seed: 2000) && other.client.settled == [.northwest: "Port Town"])

        let taken = other.client.found(.northwest, name: "Hill Town")
        table.settle()
        #expect(other.answers[taken] == "Someone already has that quarter." && other.client.stage == .withoutCity)
        other.client.found(.southeast, name: "Hill Town")
        guest.client.request(.rename("Porto"))
        table.settle()
        for one in [guest, other] { #expect(one.client.settled == [.northwest: "Porto", .southeast: "Hill Town"]) }
        // Each has their own part of the one land.
        let land = RegionLand(seed: 2000).map
        #expect(other.client.city?.map[0, 0] == land[120, 100] && guest.client.city?.map[119, 99] == land[119, 99])
    }

    @Test func shapedLandGoesToThePlayersAsItIs() throws {
        let folder = temporary.url.appendingPathComponent("shaped")
        let draft = LandDraft(seed: 2000, settings: TerrainSettings(sea: [.south]), region: .four)
        draft.paint(.trees, from: (10, 10), to: (100, 20), size: 7)
        let land = RegionLand(seed: 2000, map: draft.map)
        try Region.create(at: folder, year: 1950, land: land)
        let table = try Table(folder, isNew: false)
        let guest = try table.settled(ann)
        #expect(guest.client.land?.ground == land && guest.client.land?.name == "shaped")
        let mine = land.map(of: .northwest)
        #expect((0..<100).allSatisfy { y in (0..<120).allSatisfy { x in guest.client.city?.map[x, y] == mine[x, y] } })
    }

    @Test func aPlayerSeesEveryCityFromAbove() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        #expect(guest.client.sights.isEmpty)
        // Nothing but the ground is under this, wherever it is on the land.
        let map = try table.region.city("southeast").city.map
        let place = try #require((0..<map.height).flatMap { y in (0..<map.width).map { ($0, y) } }.first { map[$0.0, $0.1] == .grass })
        other.client.request(try command("build Road \(place.0) \(place.1) \(place.0) \(place.1)"))
        table.settle()
        let looking = guest.client.look()
        table.settle()
        #expect(guest.answers[looking] == "taken" && guest.client.sights.count == 2)
        let sight = try #require(guest.client.sights[.southeast])
        #expect(sight.mayor == .init(name: "Bob", isHere: true) && sight.people == 0 && sight.picture == CityPicture(of: map) && sight.picture[place.0, place.1].use == .road)
        #expect(guest.client.sights[.northwest]?.mayor?.name == "Ann")
        table.drop(other)
        guest.client.look()
        table.settle()
        #expect(guest.client.sights[.southeast]?.mayor == .init(name: "Bob", isHere: false))
        // One whose mayor is gone stays, with nobody's name on it.
        try table.host.remove(fingerprint(bob))
        guest.client.look()
        table.settle()
        #expect(guest.client.sights[.southeast]?.mayor == nil && guest.client.settled[.southeast] == "Hill Town")
        // Asking over and over is held back, as for anything else.
        let last = (0..<8).map { _ in guest.client.look() }.last!
        table.settle()
        #expect(guest.answers[last] == "tooFast")
        #expect(try table.isAlike(guest))
    }

    @Test func aPlayerVisitsACityAndGoesHome() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        try table.host.set(speed: .fast)
        // Nowhere to go, and nowhere else.
        guest.client.visit(.northeast)
        guest.client.visit(.northwest)
        #expect(guest.client.visiting == nil)
        guest.client.visit(.southeast)
        table.settle()
        #expect(guest.client.visiting == .southeast && guest.client.city?.name == "Hill Town" && guest.client.cityID == "northwest")
        // What its mayor does there shows, and the visitor's own city has no disasters meanwhile.
        #expect(try table.region.city("northwest").city.randomDisasters.isEmpty && !table.region.city("southeast").city.randomDisasters.isEmpty)
        other.client.request(try command("tax 4"))
        try table.wait(30)
        #expect(try table.isAlike(guest) && table.isAlike(other) && guest.client.city?.budget.taxRate == 4)

        guest.client.endVisit()
        table.settle()
        #expect(guest.client.visiting == nil && guest.client.city?.name == "Port Town")
        #expect(try table.isAlike(guest) && !table.region.city("northwest").city.randomDisasters.isEmpty)
        // Going from one to another before either has come.
        guest.client.visit(.southeast)
        guest.client.endVisit()
        guest.client.visit(.southeast)
        guest.client.endVisit()
        let tax = guest.client.request(try command("tax 6"))
        table.settle()
        try table.wait(5)
        #expect(guest.answers[tax] == "taken" && guest.client.city?.budget.taxRate == 6)
        #expect(try table.isAlike(guest))

        // A connection that broke on a visit comes back to it.
        guest.client.visit(.southeast)
        table.settle()
        table.drop(guest)
        let back = try table.connect(ann, table.invite(), knowsCode: false, visiting: guest.client.visiting)
        #expect(back.client.city?.name == "Hill Town")
        #expect(try table.isAlike(back))
    }

    @Test func aPlayerWithNoCityVisitsFoundsAndIsElected() throws {
        let table = try table()
        let mayor = try table.settled(ann)
        let guest = try table.connect(bob, table.invite(), name: "Bob")
        try table.host.trust(fingerprint(bob))
        table.settle()
        guest.client.visit(.northwest)
        // Before it has come, and after.
        guest.client.endVisit()
        table.settle()
        #expect(guest.client.stage == .withoutCity && guest.client.city == nil)
        guest.client.visit(.northwest)
        table.settle()
        #expect(try table.isAlike(guest) && guest.client.cityID == nil)
        // The mayor of the city on a visit is elected to it.
        table.drop(mayor)
        try table.host.elect(fingerprint(bob), mayorOf: "northwest")
        table.settle()
        #expect(guest.client.visiting == nil && guest.client.cityID == "northwest")
        #expect(try table.isAlike(guest) && table.region.city("northwest").city.randomDisasters == table.host.disasters)

        let back = try table.connect(ann, table.invite(), knowsCode: false, visiting: .northwest)
        #expect(back.client.visiting == .northwest)
        let founding = back.client.found(.southwest, name: "New Port")
        table.settle()
        #expect(back.answers[founding] == "taken" && back.client.visiting == nil && back.client.city?.name == "New Port")
        #expect(try table.isAlike(back))
    }

    @Test func aPlayerComesBackToTheCityAsItIsNow() throws {
        let table = try table()
        let first = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        try table.host.set(speed: .fast)
        first.client.request(try command("tax 9"))
        try table.wait(20)
        table.drop(first)
        // Ann's city goes on while Bob plays, with no disasters to come back to.
        let left = table.region.step
        #expect(try table.region.city("northwest").city.randomDisasters.isEmpty)
        #expect(try !table.region.city("southeast").city.randomDisasters.isEmpty)
        try table.wait(20)
        #expect(table.region.step > left)

        // With no code, as the host knows them now.
        let back = try table.connect(ann, table.invite(), name: "Annie", knowsCode: false)
        #expect(try table.isAlike(back) && back.client.city?.budget.taxRate == 9)
        #expect(table.host.players.first { $0.city == "northwest" }?.name == "Annie")
        try table.wait(10)
        #expect(try table.isAlike(back) && table.isAlike(other))
    }

    @Test func theClockStopsWithTheLastToLeaveAndTheRegionIsKept() throws {
        let folder = temporary.url.appendingPathComponent("region")
        var step = 0
        var checksum: UInt64 = 0
        do {
            let table = try Table(folder)
            try table.wait(5)
            let guest = try table.settled(ann)
            try table.wait(5)
            guest.client.leave()
            table.settle()
            step = table.region.step
            try table.wait(5)
            #expect(table.region.step == step)
            checksum = try table.region.city("northwest").city.checksum()
            table.guests = []
        }
        // A host who starts again is the same host, who trusts the same players.
        let table = try Table(folder, isNew: false)
        #expect(table.region.step == step)
        let back = try table.connect(ann, table.invite(), knowsCode: false)
        #expect(back.client.city?.checksum() == checksum)
        #expect(try table.isAlike(back))
        // Paused, it stops for those who are here too.
        try table.host.set(speed: .paused)
        try table.wait(40)
        #expect(table.region.step == step && back.client.stage == .playing)
    }

    @Test func onlyAnInviteThatWasntUsedLetsAStrangerAsk() throws {
        let table = try table()
        let invite = try table.invite()
        #expect(try table.connect(ann, invite, knowsCode: false).client.stage == .ended(.refused(.invite)))
        let asking = try table.connect(ann, invite)
        #expect(asking.client.stage == .waitingForTrust)
        // Whoever uses it first is the only one it works for.
        #expect(try table.connect(bob, invite).client.stage == .ended(.refused(.invite)))
        table.drop(asking)
        #expect(try table.connect(ann, invite).client.stage == .waitingForTrust)
        try table.host.remove(fingerprint(ann))
        table.settle()
        #expect(table.guests.last?.client.stage == .ended(.refused(.denied)))
        #expect(try table.connect(ann, invite).client.stage == .ended(.refused(.invite)))
        #expect(throws: FormatError.self) { try table.host.remove(fingerprint(ann)) }
        // Neither the code nor a way to use it is in what the host keeps.
        let kept = try String(contentsOf: table.region.folder.appendingPathComponent("host.json"), encoding: .utf8)
        #expect(!kept.contains(try table.invite().code))
    }

    @Test func aPlayerPlacesAModsBuildingButNotOneThatIsntForSale() throws {
        let file = SpecFile("vault.xml", #"<definitions version="1"><building id="seed-vault" on="hospital" name="Seed vault" price="1500" money="-60"/></definitions>"#)
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: CityDefinitions.base.applying([file]))
        let guest = try table.connect(ann, table.invite())
        try table.host.trust(fingerprint(ann))
        table.settle()
        #expect(guest.client.definitions?.building("seed-vault")?.price == 1500)
        guest.client.found(.northwest, name: "Port Town")
        table.settle()
        let map = try #require(guest.client.city?.map)
        let place = try #require((3..<90).flatMap { y in (3..<110).map { ($0, y) } }.first { x, y in
            (y - 1...y + 1).allSatisfy { y in (x - 1...x + 1).allSatisfy { map[$0, y] == .grass } }
        })
        let at = "\(place.0) \(place.1) \(place.0) \(place.1)"
        let warehouse = guest.client.request(try command("build Building \(at) tpaw-warehouse"))
        try table.wait(30)
        #expect(guest.answers[warehouse] != nil && guest.answers[warehouse] != "taken" && map[place.0, place.1] == .grass)
        let vault = guest.client.request(try command("build Building \(at) seed-vault"))
        try table.wait(30)
        #expect(guest.answers[vault] == "taken" && guest.client.city?.map[place.0, place.1].type == 1)
        #expect(guest.client.city?.estimateBudget().dealCost == 60)
        #expect(try table.isAlike(guest))
    }

    /// Placing it is the agreement and bulldozing it backs out, so both ends come to the same deal.
    @Test func aPlayerTakesADealAndBacksOut() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let city = try table.region.city("northwest").city
        for each in [city, try #require(guest.client.city)] { each.census.cityPopulation = 4000 }
        let map = city.map
        let place = try #require((3..<90).flatMap { y in (3..<110).map { ($0, y) } }.first { x, y in
            (y - 1...y + 1).allSatisfy { y in (x - 1...x + 1).allSatisfy { map[$0, y] == .grass } }
        })
        let at = "\(place.0) \(place.1) \(place.0) \(place.1)", funds = city.treasury.funds
        let placed = guest.client.request(try command("build Building \(at) tpaw-warehouse"))
        let again = guest.client.request(try command("build Building \(place.0 + 5) \(place.1) \(place.0 + 5) \(place.1) tpaw-warehouse"))
        table.settle()
        #expect(guest.answers[placed] == "taken" && guest.answers[again] != "taken" && city.treasury.funds == funds)
        #expect(city.map[place.0, place.1].type > 0 && guest.client.city?.map[place.0, place.1].type == city.map[place.0, place.1].type)
        let left = guest.client.request(try command("build Bulldoze \(at)"))
        table.settle()
        #expect(guest.answers[left] == "taken" && city.treasury.funds == funds - 501 && guest.client.city?.treasury.funds == funds - 501)
        #expect(city.ordinances.turnedDown == ["deal-tpaw-warehouse"] && guest.client.city?.ordinances.turnedDown == city.ordinances.turnedDown)
    }

    @Test func aPlayerGetsTheRulesAndTheirArtFromTheHost() throws {
        let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding/examples").standardized
        let modded = SpecFolders.loadMods(examples, onto: .base).definitions
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: modded)
        let guest = try table.connect(ann, table.invite())
        // Nothing before they're let in.
        #expect(guest.client.stage == .waitingForTrust && guest.client.definitions == nil)
        try table.host.trust(fingerprint(ann))
        table.settle()
        #expect(guest.client.stage == .withoutCity)
        let hotel = try #require(guest.client.definitions?.zoneTypes["hotel"])
        #expect(hotel.artFiles.count == 3 && guest.client.definitions?.checksum() == modded.checksum())
        for path in hotel.artFiles { #expect(path.hasPrefix(table.art.folder.path) && FileManager.default.fileExists(atPath: path)) }

        guest.client.found(.northwest, name: "Port Town")
        table.settle()
        let map = try #require(guest.client.city?.map)
        let place = try #require((3..<90).flatMap { y in (3..<110).map { ($0, y) } }.first { x, y in
            (y - 1...y + 1).allSatisfy { y in (x - 1...x + 1).allSatisfy { map[$0, y] == .grass } }
        })
        let building = guest.client.request(try command("build ZoneCommercial \(place.0) \(place.1) \(place.0) \(place.1) hotel"))
        try table.wait(30)
        #expect(guest.answers[building] == "taken" && guest.client.city?.map[place.0, place.1].type == 1)
        #expect(try table.isAlike(guest))

        // Each time they come back they get what's missing here, and their city.
        table.drop(guest)
        try FileManager.default.removeItem(at: table.art.folder)
        let cut = try table.connect(ann, table.invite())
        #expect(cut.client.stage == .playing)
        table.drop(cut)
        let names = Set(hotel.artFiles.map { URL(fileURLWithPath: $0).lastPathComponent })
        let last = try #require(names.sorted().last)
        try FileManager.default.removeItem(at: table.art.folder.appendingPathComponent(last))
        // One the host has lost is done without, and the rest goes on.
        let kept = table.region.folder.appendingPathComponent("art/\(last)")
        let data = try Data(contentsOf: kept)
        try FileManager.default.removeItem(at: kept)
        let without = try table.connect(ann, table.invite())
        #expect(without.client.stage == .playing && table.art.read(last) == nil)
        table.drop(without)
        try data.write(to: kept)
        #expect(try table.connect(ann, table.invite()).client.stage == .playing && table.art.read(last) == data)
        #expect(try table.isAlike(#require(table.guests.last)))
    }

    @Test func aFileGoesOnceAndOnlyFromTheRules() throws {
        let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding/examples").standardized
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: SpecFolders.loadMods(examples, onto: .base).definitions)
        let invite = try table.invite()
        // A player written by hand, to ask for what a real one wouldn't.
        var handshake = try PlayerHandshake(ann, hostFingerprint: invite.fingerprint, hostExchange: invite.exchange)
        var heard: [String] = []
        var isOpen = true
        table.host.connect(99, address: "there", send: { heard.append($0) }, close: { isOpen = false })
        table.host.receive(handshake.hello, from: 99)
        table.host.receive(try handshake.prove(heard[0]), from: 99)
        var lines = try handshake.finish(heard[1])
        func say(_ line: PlayerLine) throws -> [HostLine] {
            heard = []
            table.host.receive(try lines.seal(line.line), from: 99)
            return try heard.map { try HostLine(line: lines.open($0)) }
        }
        #expect(try say(.join(version: "0.7.1", isAgent: false, code: invite.code, name: "Ann")) == [.wait])
        heard = []
        try table.host.trust(fingerprint(ann))
        let first = try heard.map { try HostLine(line: lines.open($0)) }
        #expect(first.first == .rules(table.region.rules.utf8.count))

        let name = try #require(FileManager.default.contentsOfDirectory(atPath: table.region.folder.appendingPathComponent("art").path).first)
        let sent = try say(.fetch(name))
        guard case .art(name, let size)? = sent.first else { return #expect(Bool(false), "\(sent.first as Any)") }
        #expect(sent.dropFirst().reduce(0) { if case .data(let data) = $1 { $0 + data.count } else { $0 } } == size)
        #expect(try say(.fetch(name)) == [.noArt(name)])
        // One that's in the folder and not in the rules isn't the region's to give.
        let other = String(repeating: "0a", count: 32) + ".png"
        try Data("secret".utf8).write(to: table.region.folder.appendingPathComponent("art/\(other)"))
        #expect(try say(.fetch(other)) == [.noArt(other)])

        // Nobody who's still waiting gets any.
        let waiting = try table.connect(bob, table.invite(), name: "Bob")
        #expect(waiting.client.stage == .waitingForTrust && isOpen)
    }

    @Test func aStrangerLearnsNothingAndOthersLearnWhy() throws {
        let table = try table()
        #expect(try table.connect(ann, table.invite(), version: "0.6.1", knowsCode: false).client.stage == .ended(.refused(.invite)))
        #expect(try table.connect(ann, table.invite(), version: "0.6.1").client.stage == .ended(.refused(.version("0.7.1"))))
        #expect(try table.connect(ann, table.invite(), name: " ").client.stage == .ended(.refused(.name)))
        #expect(table.notices.isEmpty && table.host.players.isEmpty)
    }

    @Test func onlyTheHostCheatsAndEveryoneHearsOfIt() throws {
        let table = try table()
        let first = try table.settled(ann)
        let guest = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        let tried = try ["funds 5", "rating 100", "disaster Fire"].map { guest.client.request(try command($0)) }
        table.settle()
        for number in tried { #expect(guest.answers[number] == "hostOnly") }
        #expect(!first.news.contains { if case .cheated = $0 { true } else { false } })

        #expect(try table.host.perform(.setFunds(5), in: "northwest") == .done)
        // A refused one is nobody's news.
        #expect(try table.host.perform(.setRating(101), in: "northwest") == .refused(.ratingOutOfRange))
        try table.wait(1)
        #expect(first.client.city?.treasury.funds == 5)
        for player in [first, guest] { #expect(player.news.filter { if case .cheated = $0 { true } else { false } } == [.cheated(.northwest, .setFunds(5))]) }
        #expect(try table.isAlike(first))
    }

    @Test func aPlayerChangesOnlyTheirOwnCity() throws {
        let table = try table()
        _ = try table.settled(ann)
        let guest = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        let before = try table.region.city("northwest").city.checksum()
        // Asking for a second city, or for what only a host sets.
        let second = guest.client.found(.northeast, name: "Another")
        let calm = guest.client.request(.setDisasters([]))
        let named = guest.client.request(.setMayor("Bobby"))
        let tax = guest.client.request(try command("tax 3"))
        table.settle()
        #expect(guest.answers[second] == "You already have a city here." && guest.answers[calm] == "hostOnly" && guest.answers[named] == "hostOnly" && guest.answers[tax] == "taken")
        #expect(table.region.cities.count == 2)
        #expect(try table.region.city("northwest").city.checksum() == before)
        #expect(try table.region.city("southeast").city.budget.taxRate == 3)

        // A player's game never orders anything while it visits, so this is said by hand.
        var said: [String] = []
        table.host.connect(50, address: "there", send: { said.append($0) }, close: {})
        var handshake = try PlayerHandshake(bob, hostFingerprint: table.host.identity.publicIdentity.fingerprint, hostExchange: KeyExchange.hasHybrid ? .hybrid : .classical)
        table.host.receive(handshake.hello, from: 50)
        table.host.receive(try handshake.prove(said[0]), from: 50)
        var lines = try handshake.finish(said[1])
        table.host.receive(try lines.seal("join 0.7.1 person - Bob"), from: 50)
        for line in ["do 1 tax 5", "open 2 nowhere", "open 3 northwest", "do 4 tax 5"] { table.host.receive(try lines.seal(line), from: 50) }
        let heard = try said.dropFirst(2).map { line in try HostLine(line: lines.open(line)) }.filter {
            switch $0 {
            case .city, .data: false
            default: true
            }
        }
        #expect(try table.region.city("northwest").city.checksum() == before && table.region.city("southeast").city.budget.taxRate == 3)
        #expect(heard == [.rules(table.region.rules.utf8.count), .speed(.normal), .land(seed: 2000, bytes: RegionLand.Size.four.textBytes, name: "region"), .settled(.northwest, name: "Port Town"), .settled(.southeast, name: "Hill Town"), .welcome(.mayor, city: "southeast"), .refused(1, reason: "notOpen"), .refused(2, reason: "noCity"), .took(3), .refused(4, reason: "notOpen")])
    }

    @Test func aChangedLineEndsTheConnectionAndNothingElse() throws {
        let table = try table()
        let guest = try table.settled(ann)
        // To the host.
        guest.client.request(try command("tax 3"))
        var line = guest.toHost.removeFirst()
        line.replaceSubrange(line.index(line.startIndex, offsetBy: 12)...line.index(line.startIndex, offsetBy: 12), with: line.dropFirst(12).first == "A" ? "B" : "A")
        guest.toHost = [line]
        table.settle()
        #expect(!guest.isOpen && guest.client.stage == .ended(.refused(.garbled)))
        #expect(try table.region.city("northwest").city.budget.taxRate != 3)
        // To the player, who can only give up and come back.
        let back = try table.connect(ann, table.invite(), knowsCode: false)
        back.onTheWay = { String($0.dropLast(4)) + "AAAA" }
        try table.wait(1)
        guard case .ended(.failed) = back.client.stage else {
            Issue.record("\(back.client.stage)")
            return
        }
    }

    @Test func aCopyThatDriftsIsSentAgain() throws {
        let table = try table()
        let guest = try table.settled(ann)
        try table.host.set(speed: .fast)
        // Nothing but a fault would do this.
        _ = guest.client.city?.perform(.setTaxRate(1))
        #expect(try !table.isAlike(guest))
        try table.wait(5)
        #expect(try table.isAlike(guest))
    }

    /// The log since the last save carries a disaster no save holds.
    @Test func aPlayerComesBackDuringADisaster() throws {
        let table = try table()
        let guest = try table.settled(ann, in: .southwest)
        let city = try table.region.city("southwest").city
        var months = 0
        while !city.holdsSaving, months < 1500 {
            try table.region.run(steps: CityCalendar.stepsPerMonth)
            months += 1
        }
        try #require(city.holdsSaving, "no disaster struck")
        table.drop(guest)
        let back = try table.connect(ann, table.invite(), knowsCode: false)
        #expect(try table.isAlike(back))
        try table.wait(5)
        #expect(try table.isAlike(back))
    }

    @Test func whoeverGoesQuietIsLetGo() throws {
        let table = try table()
        // Connected, and never finishing the handshake.
        var isClosed = false
        table.host.connect(99, address: "there", send: { _ in }, close: { isClosed = true })
        let guest = try table.settled(ann)
        // Saying nothing for a minute is fine when both are still there.
        try table.host.set(speed: .paused)
        try table.wait(60)
        #expect(isClosed && guest.client.stage == .playing)
        for _ in 0..<130 { try table.host.advance(0.25) }
        #expect(!guest.isOpen && table.host.players.map(\.state) == [.away])
        // The player notices the same of the host.
        guest.client.wait(seconds: 31)
        #expect(guest.client.stage == .ended(.lost))
    }

    @Test func aNewerConnectionTakesTheOldOnesPlace() throws {
        let table = try table()
        let old = try table.settled(ann)
        let new = try table.connect(ann, table.invite(), knowsCode: false)
        #expect(old.client.stage == .ended(.refused(.replaced)) && !old.isOpen)
        #expect(try table.isAlike(new))
        #expect(try !table.region.city("northwest").city.randomDisasters.isEmpty)
        table.host.disconnect(old.id)
        try table.wait(1)
        #expect(try table.isAlike(new))
    }

    @Test func aRemovedPlayerIsAStrangerAndTheirCityStays() throws {
        let table = try table()
        let guest = try table.settled(ann)
        try table.host.remove(fingerprint(ann))
        table.settle()
        #expect(guest.client.stage == .ended(.refused(.removed)))
        #expect(try table.region.city("northwest").city.randomDisasters.isEmpty)
        #expect(try table.connect(ann, table.invite(), knowsCode: false).client.stage == .ended(.refused(.invite)))
        // Trusted again they're new, and the city isn't theirs.
        let back = try table.connect(ann, table.invite())
        try table.host.trust(fingerprint(ann))
        table.settle()
        #expect(back.client.stage == .withoutCity)
        back.client.found(.northeast, name: "Port Town")
        table.settle()
        #expect(back.client.cityID == "northeast")
    }

    @Test func aCityWhoseMayorIsGoneElectsAnother() throws {
        let table = try table()
        let (first, second) = (try table.settled(ann), try table.connect(bob, table.invite(), name: "Bob the Second"))
        try table.host.trust(fingerprint(bob))
        table.settle()
        func elect(_ who: Identity, _ city: String = "northwest") throws { try table.host.elect(fingerprint(who), mayorOf: city) }
        // Not while the mayor's here, and nobody has two cities.
        #expect(throws: FormatError("Ann is here, and is Port Town's mayor.")) { try elect(bob) }
        #expect(throws: FormatError("Ann already has a city.")) { try elect(ann) }
        #expect(throws: FormatError.self) { try elect(bob, "nowhere") }
        #expect(throws: FormatError.self) { try elect(.make()) }
        #expect(second.client.stage == .withoutCity && second.news.isEmpty)

        table.drop(first)
        #expect(try table.region.city("northwest").city.randomDisasters.isEmpty)
        try elect(bob)
        table.settle()
        #expect(second.news == [.elected("Bob the Second", city: "Port Town")])
        #expect(second.client.stage == .playing && second.client.cityID == "northwest")
        #expect(try table.region.city("northwest").city.randomDisasters == table.host.disasters)
        let number = second.client.request(.setTaxRate(3))
        try table.wait(1)
        #expect(second.answers[number] == "taken")
        #expect(try table.isAlike(second))
        // The one before is still trusted, and may found another.
        let back = try table.connect(ann, table.invite(), knowsCode: false)
        #expect(back.client.stage == .withoutCity)
        back.client.found(.northeast, name: "New Port")
        table.settle()
        #expect(back.client.cityID == "northeast")
    }

    @Test func aTrustedPlayerWithANewInviteKeepsTheirCity() throws {
        let table = try table()
        table.drop(try table.settled(ann))
        let back = try table.connect(ann, table.host.invite(address: "elsewhere", port: 2))
        #expect(back.client.cityID == "northwest" && back.client.stage == .playing)
        #expect(table.host.players.map(\.state) == [.here])
    }

    @Test func aPlayersCopyHearsWhoIsNextDoorAsTheHostsDoes() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .northeast)
        try table.wait(40)
        #expect(guest.client.city?.neighbours.nextDoor[.east]?.name == "Hill Town" && other.client.city?.neighbours.nextDoor[.west]?.name == "Port Town")
        #expect(try table.isAlike(guest) && table.isAlike(other))
        // A player can't say who's beside them.
        let forged = guest.client.request(.setNextDoor(.north, CityNextDoor(name: "Atlantis", people: 1, joined: [])))
        table.settle()
        #expect(guest.answers[forged] == "hostOnly" && guest.client.city?.neighbours.nextDoor[.north] == nil)
        // One who joins now gets it with the city.
        table.drop(guest)
        let back = try table.connect(ann, table.invite())
        #expect(try table.isAlike(back) && back.client.city?.neighbours.nextDoor[.east]?.name == "Hill Town")
    }

    @Test func moneyGoesFromOnePlayerToAnother() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .northeast)
        try table.wait(40)
        let before = try #require(other.client.city?.treasury.funds)
        let sent = guest.client.request(.sendMoney(.east, total: 5000))
        // Asked twice before it's answered, it's still sent once.
        let again = guest.client.request(.sendMoney(.east, total: 5000))
        let forged = guest.client.request(.receiveMoney(.east, total: 9000))
        table.settle()
        #expect(guest.answers[sent] == "taken" && guest.answers[again] == "badAmount" && guest.answers[forged] == "hostOnly")
        #expect(guest.client.city?.neighbours.money[.east] == MoneyCrossed(sent: 5000))
        #expect(other.client.city?.treasury.funds == before + 5000)
        #expect(try table.isAlike(guest) && table.isAlike(other))
    }

    @Test func playersAgreeOnPowerAndTheirCopiesWithThem() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .northeast)
        func build(_ action: BuildAction, _ x1: Int, _ x2: Int) -> CityCommand {
            var stroke = BuildStroke(action, x1, 30)
            stroke.drag(to: x2, 30)
            return .build(stroke)
        }
        let built = [guest.client.request(build(.powerLine, 110, 119)), guest.client.request(build(.coalPowerPlant, 107, 107))]
        _ = other.client.request(build(.powerLine, 0, 9))
        try table.wait(40)
        #expect(built.allSatisfy { guest.answers[$0] == "taken" })
        let terms = PowerTerms(.citySells, power: 300, money: 180, years: 1)
        let offer = guest.client.request(.power(.east, .offer(terms)))
        table.settle()
        #expect(guest.answers[offer] == "taken" && other.client.city?.neighbours.power[.west]?.asked == terms.mirrored)
        let forged = other.client.request(.power(.west, .agreed(1, terms.mirrored)))
        let early = other.client.request(.power(.west, .accept(PowerTerms(.cityBuys, power: 300, money: 0, years: 1))))
        let accepted = other.client.request(.power(.west, .accept(terms.mirrored)))
        table.settle()
        #expect(other.answers[forged] == "hostOnly" && other.answers[early] == "offerChanged" && other.answers[accepted] == "taken")
        try table.wait(60)
        #expect((other.client.city?.neighbours.power[.west]?.contract?.delivered ?? 0) == 300)
        #expect(try table.isAlike(guest) && table.isAlike(other))
    }

    /// A mayor turns a petition down, and only the host's clock takes the refusal back.
    @Test func residentsTurnedDownStayQuietForAYearOfTheMayorsTime() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let city = try table.region.city("northwest").city
        let declined = guest.client.request(.declinePetition("salesTax"))
        let early = guest.client.request(.allowPetition("salesTax"))
        table.settle()
        #expect(guest.answers[declined] == "taken" && guest.answers[early] == "hostOnly")
        #expect(city.ordinances.turnedDown == ["salesTax"] && guest.client.city?.ordinances.turnedDown == ["salesTax"])
        try table.host.set(speed: .superFast)
        try table.wait(185)
        #expect(city.ordinances.turnedDown == ["salesTax"])
        try table.wait(10)
        table.settle()
        #expect(city.ordinances.turnedDown.isEmpty && guest.client.city?.ordinances.turnedDown.isEmpty == true)
        #expect(try table.isAlike(guest))
    }

    /// Both ends work out a mod's public service the same, and agree on the city it's in.
    @Test func aMayorFundsAPublicServiceInARegion() throws {
        let file = SpecFile("schools.xml", #"""
            <definitions version="1"><publicService id="education" name="Education"/>
              <building id="school" on="hospital" name="School" price="500" money="-900"><provides service="education"/></building></definitions>
            """#)
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: CityDefinitions.base.applying([file]))
        let guest = try table.settled(ann)
        let land = try #require(guest.client.city)
        let spot = try #require((2..<land.map.width - 2).lazy.flatMap { x in (2..<land.map.height - 2).lazy.map { (x, $0) } }.first { x, y in
            let plan = BuildPlan()
            land.builder.plan(BuildStroke(.building, x, y, type: "school"), into: plan)
            return plan.willChange
        })
        let built = guest.client.request(.build(BuildStroke(.building, spot.0, spot.1, type: "school")))
        let funded = guest.client.request(.setPublicServiceFunding("education", 40))
        let unknown = guest.client.request(.setPublicServiceFunding("magic", 40))
        table.settle()
        #expect(guest.answers[built] == "taken" && guest.answers[funded] == "taken" && guest.answers[unknown] == "noService")
        try table.wait(20)
        for city in [try table.region.city("northwest").city, try #require(guest.client.city)] {
            #expect(city.budget.estimated?.publicServices == [.init(service: "education", request: 900, funded: 360)])
        }
        #expect(try table.isAlike(guest))
    }

    /// What one city earns stays locked next door, on the host's computer and on both mayors', and after they
    /// come back. A reward is one to a city, not one to a region.
    @Test func eachCityInARegionEarnsItsOwn() throws {
        let file = SpecFile("tower.xml", #"""
            <definitions version="1"><building id="tower" on="hospital" name="Clock tower"><unlock when="taxRate" above="9" reward="true"/></building></definitions>
            """#)
        var definitions = try CityDefinitions.base.applying([file])
        definitions.mods = [AppliedMod(id: "town", name: "Town", script: "function on_unlocked(it) city.headline(it.name .. ' Earned') end")]
        let folder = temporary.url.appendingPathComponent("region")
        let table = try Table(folder, definitions: definitions)
        let first = try table.settled(ann)
        let guest = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        // Two places a tower would fit, one well apart from the other.
        func towers(_ player: Table.Guest) throws -> [CityCommand] {
            let map = try #require(player.client.city?.map)
            func isOpen(_ x: Int, _ y: Int) -> Bool {
                for dy in -1...1 { for dx in -1...1 where map[x + dx, y + dy] != .grass { return false } }
                return true
            }
            var places: [CityCommand] = []
            for x in stride(from: 2, to: map.width - 2, by: 4) {
                for y in stride(from: 2, to: map.height - 2, by: 4) where places.count < 2 && isOpen(x, y) {
                    places.append(.build(BuildStroke(.building, x, y, type: "tower")))
                }
            }
            try #require(places.count == 2)
            return places
        }
        func ask(_ player: Table.Guest, _ command: CityCommand) -> String? {
            let number = player.client.request(command)
            table.settle()
            return player.answers[number]
        }
        #expect(ask(first, .setTaxRate(12)) == "taken")
        try table.host.set(speed: .superFast)
        let month = table.region.step / CityCalendar.stepsPerMonth
        while table.region.step / CityCalendar.stepsPerMonth < month + 2 { try table.wait(1) }

        for player in [first, guest] { #expect(try table.isAlike(player)) }
        let cities = try ["northwest", "southeast"].map { try table.region.city($0).city }
        #expect(cities.map { $0.isUnlocked("tower") } == [true, false])
        #expect(first.client.city?.isUnlocked("tower") == true && guest.client.city?.isUnlocked("tower") == false)
        for player in [first, guest] {
            let heard = player.news.filter { if case .headline = $0 { true } else { false } }
            #expect(heard.allSatisfy { $0 == .headline(.northwest, mod: "town", "Clock tower Earned") } && heard.count <= 1, "\(heard)")
        }
        #expect(first.news.contains(.headline(.northwest, mod: "town", "Clock tower Earned")))

        let funds = cities[0].treasury.funds, (mine, theirs) = (try towers(first), try towers(guest))
        #expect(ask(first, mine[0]) == "taken" && ask(first, mine[1]) == "oneToACity" && ask(guest, theirs[0]) == "locked")
        #expect(cities[0].stands("tower") && !cities[1].stands("tower") && cities[0].treasury.funds >= funds)

        // The other city earns one too, with the first one's standing.
        #expect(ask(guest, .setTaxRate(12)) == "taken")
        let next = table.region.step / CityCalendar.stepsPerMonth
        while table.region.step / CityCalendar.stepsPerMonth < next + 2 { try table.wait(1) }
        #expect(ask(guest, theirs[0]) == "taken" && cities[1].stands("tower"))
        for player in [first, guest] { #expect(try table.isAlike(player)) }

        // A region that stops and opens again has it all, and so do those who come back.
        let checksums = cities.map { $0.checksum() }
        let again = try Region(opening: temporary.copy(of: table.region), definitions: .base) { Issue.record("\($0)") }
        if again.step < table.region.step { try again.run(steps: table.region.step - again.step) }
        #expect(again.cities.map { $0.city.checksum() } == checksums && again.cities.allSatisfy { $0.city.isUnlocked("tower") })
        table.drop(first)
        let back = try table.connect(ann, table.invite())
        table.settle()
        #expect(try table.isAlike(back) && back.client.city?.isUnlocked("tower") == true)
    }

    /// A mayor's own game has the levels from the region's rules, and picks one by a command as any other.
    @Test func aMayorPicksAnOrdinancesLevelInARegion() throws {
        let file = SpecFile("lanes.xml", #"""
            <definitions version="1"><ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
              <levels base="Painted"><level id="protected" name="Protected" money="-5"><effects><effect on="traffic" amount="-20"/></effects></level></levels>
            </ordinance></definitions>
            """#)
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: CityDefinitions.base.applying([file]))
        let guest = try table.settled(ann)
        let picked = guest.client.request(.setOrdinanceLevel("bikeLanes", "protected"))
        let unknown = guest.client.request(.setOrdinanceLevel("bikeLanes", "gold"))
        let enacted = guest.client.request(.setOrdinance("bikeLanes", enacted: true))
        table.settle()
        #expect(guest.answers[picked] == "taken" && guest.answers[unknown] == "ordinanceUnchanged" && guest.answers[enacted] == "taken")
        try table.wait(20)
        for city in [try table.region.city("northwest").city, try #require(guest.client.city)] {
            #expect(city.ordinances.level(of: "bikeLanes")?.id == "protected" && city.traffic.tripPercent == 80)
        }
        #expect(try table.isAlike(guest))
    }

    /// The host keeps the mayor's time: two minutes to answer however fast the city runs, and none
    /// of it gone while the region is paused or the mayor is away.
    @Test func anOfferWaitsOnItsMayorAndNotOnTheCitysCalendar() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let city = try table.region.city("northwest").city
        let offer = Offer(side: .north, kind: .citySells, power: 300, money: 120, years: 10, expiresStep: city.tickCount + 192)
        city.neighbours.offer = offer
        guest.client.city?.neighbours.offer = offer
        let withdrawn = guest.client.request(.withdrawOffer)
        table.settle()
        #expect(guest.answers[withdrawn] == "hostOnly")

        try table.host.set(speed: .superFast)
        try table.wait(15)
        #expect(city.tickCount > offer.expiresStep && city.neighbours.offer == offer)
        try table.host.set(speed: .paused)
        try table.wait(130)
        #expect(city.neighbours.offer == offer)
        try table.host.set(speed: .normal)
        try table.wait(100)
        #expect(city.neighbours.offer == offer)

        // Someone else keeps the clock running while the mayor is away.
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        table.drop(guest)
        try table.wait(20)
        #expect(other.isOpen && city.neighbours.offer == offer)
        let back = try table.connect(ann, table.invite())
        #expect(back.client.city?.neighbours.offer == offer)
        try table.wait(8)
        #expect(city.neighbours.offer == nil && back.client.city?.neighbours.offer == nil)
        #expect(try table.isAlike(back))
    }

    @Test func aCityCanElectSomeoneWhoIsAwayOrReplaceOneWhoWasRemoved() throws {
        let table = try table()
        try table.settled(ann)
        let guest = try table.connect(bob, table.invite(), name: "Bob")
        try table.host.trust(fingerprint(bob))
        table.settle()
        table.drop(guest)
        try table.host.remove(fingerprint(ann))
        try table.host.elect(fingerprint(bob), mayorOf: "northwest")
        #expect(try table.region.city("northwest").city.randomDisasters.isEmpty)
        let back = try table.connect(bob, table.invite(), name: "Bob", knowsCode: false)
        #expect(back.client.stage == .playing && back.client.cityID == "northwest")
        // It's kept in the region's folder.
        #expect(try HostBook.open(in: table.region.folder, of: .four).players.map(\.city) == ["northwest"])
    }

    @Test func whatIsSaidReachesEveryoneInTheRegionAndNobodyElse() throws {
        let table = try table()
        let (mayor, newcomer) = (try table.settled(ann, name: "Ann Lee"), try table.connect(bob, table.invite(), name: "Bob"))
        let first = mayor.client.chat(" Bonjour, à tous  les maires ")
        table.settle()
        #expect(mayor.news == [.said(by: "Ann Lee", .mayor, "Bonjour, à tous  les maires")] && mayor.answers[first] == "taken")
        #expect(newcomer.news.isEmpty && newcomer.client.stage == .waitingForTrust)
        #expect(table.notices.last == .said(try #require(table.visitor("Ann Lee")), "Bonjour, à tous  les maires"))
        try table.host.trust(fingerprint(bob))
        table.settle()
        // With no city yet, they still talk and hear.
        let second = newcomer.client.chat("hello")
        try table.host.announce("Back in five")
        table.settle()
        #expect(newcomer.answers[second] == "taken")
        #expect(newcomer.news == [.announced("Back in five"), .said(by: "Bob", .mayor, "hello")] || newcomer.news == [.said(by: "Bob", .mayor, "hello"), .announced("Back in five")])
        #expect(mayor.news.count == 3)
    }

    @Test func whatCannotBeSaidIsNotPassedOn() throws {
        let table = try table()
        let guest = try table.settled(ann)
        for text in [" ", "a\u{7}b", "a\u{2028}b", String(repeating: "x", count: 201), "e" + String(repeating: "\u{301}", count: 500)] {
            let number = guest.client.chat(text)
            table.settle()
            #expect(guest.answers[number] == "unsayable", "\(text.prefix(5))")
            #expect(throws: FormatError.self) { try table.host.announce(text) }
            try table.wait(1)
        }
        let numbers = (0..<20).map { guest.client.chat("\($0)") }
        table.settle()
        let passed = numbers.filter { guest.answers[$0] == "taken" }.count
        #expect((1...6).contains(passed) && guest.news.count == passed && guest.client.stage == .playing)
    }

    @Test func aFloodOfRequestsIsCutToAPace() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let numbers = (0..<200).map { guest.client.request(.setTaxRate($0 % 2)) }
        table.settle()
        let refused = numbers.filter { guest.answers[$0] == "tooFast" }.count
        #expect((140..<200).contains(refused) && guest.client.stage == .playing)
        try table.wait(1)
        let later = guest.client.request(.setTaxRate(5))
        table.settle()
        #expect(guest.answers[later] == "taken")
        #expect(try table.isAlike(guest))
    }

    @Test func theHostChoosesDisastersAndTheKeyExchange() throws {
        let table = try table()
        let guest = try table.settled(ann)
        try table.host.set(disasters: [.fire])
        table.settle()
        #expect(guest.client.city?.randomDisasters == [.fire])
        #expect(try table.isAlike(guest))
        try #require(KeyExchange.hasHybrid)
        let old = Identity(classical: bob.classical, hybrid: nil)
        let invite = try table.invite()
        #expect(try table.connect(old, invite).client.stage == .waitingForTrust)
        try table.host.set(requiresHybrid: true)
        table.settle()
        #expect(table.guests.last?.client.stage == .ended(.refused(.hybrid)) && guest.client.stage == .playing)
        #expect(try table.connect(old, invite).client.stage == .ended(.refused(.hybrid)))
    }

    @Test func aDecisionThatCannotBeKeptIsNotMade() throws {
        let table = try table()
        let guest = try table.settled(ann)
        // Its folder gone, what's decided can't be kept, and isn't done.
        try FileManager.default.removeItem(at: table.region.folder)
        try Data().write(to: table.region.folder)
        #expect(throws: FormatError.self) { try table.host.remove(fingerprint(ann)) }
        #expect(guest.isOpen && table.host.players.count == 1)
    }

    @Test func whatAHostKeepsIsCheckedAsItsRead() throws {
        var book = HostBook()
        book.players = [.init(fingerprint: String(repeating: "a", count: 64), name: "Ann", city: "northwest"), .init(fingerprint: String(repeating: "b", count: 64), name: "Bob")]
        book.invitations = [.init(mark: String(repeating: "c", count: 64)), .init(mark: String(repeating: "d", count: 64), fingerprint: String(repeating: "e", count: 64))]
        book.players += [.init(fingerprint: String(repeating: "1", count: 64), name: "Cy", role: .spectator), .init(fingerprint: String(repeating: "2", count: 64), name: "Bot", role: .agent)]
        book.invitations += [.init(mark: String(repeating: "3", count: 64), role: .agent, fingerprint: String(repeating: "4", count: 64)), .init(mark: String(repeating: "5", count: 64), role: .spectator)]
        (book.speed, book.disasters, book.requiresHybrid, book.agents) = (.fast, [.flood], true, .chat)
        #expect(try HostBook(text: book.text, size: .four) == book)
        for (from, to) in [
            ("\"version\": 1", "\"version\": 2"), ("citylimits-host", "other"), ("\"fast\"", "\"warp\""), ("Flood", "Rain"), ("\"requiresHybrid\": true", "\"requiresHybrid\": 1"),
            ("\"chat\"", "\"play\""), ("aaaa\"", "\""), (String(repeating: "1", count: 64), String(repeating: "a", count: 64)), ("3333\"", "zzzz\""), (String(repeating: "b", count: 64), String(repeating: "a", count: 64)), ("cccc\"", "zzzz\""),
        ] {
            let changed = book.text.replacingOccurrences(of: from, with: to)
            #expect(changed != book.text)
            #expect(throws: FormatError.self, "\(from)") { try HostBook(text: changed, size: .four) }
        }
        // One kept before there were spectators says nothing of them.
        let old = #"{"format":"citylimits-host","version":1,"speed":"fast","disasters":"none","requiresHybrid":false,"players":[],"invites":[]}"#
        #expect(try HostBook(text: old, size: .four).agents == .off)
    }

    @Test func aBookHasRoomForAMayorOfEachCity() throws {
        var book = HostBook()
        book.players = "123456789".map { .init(fingerprint: String(repeating: $0, count: 64), name: "Mayor \($0)") }
        #expect(try HostBook(text: book.text, size: .nine) == book)
        #expect(throws: FormatError.self) { try HostBook(text: book.text, size: .four) }
        book.players.append(.init(fingerprint: String(repeating: "a", count: 64), name: "One more"))
        #expect(throws: FormatError.self) { try HostBook(text: book.text, size: .nine) }
    }

    @Test func aRegionOfNineHasNineMayors() throws {
        let table = try Table(temporary.url.appendingPathComponent("nine"), size: .nine)
        for quarter in table.region.land.size.quarters { try table.settled(.make(), name: "Mayor \(quarter.number)", city: "The \(quarter.rawValue)", in: quarter) }
        #expect(table.region.cities.map(\.quarter) == RegionLand.Quarter.allCases)
        #expect(throws: FormatError.self) { try table.settled(.make(), name: "One more", in: .middle) }
        let guest = try #require(table.guests.first)
        guest.client.look()
        table.settle()
        #expect(guest.client.land?.ground == table.region.land && guest.client.settled.count == 9 && guest.client.sights.count == 9)
        #expect(guest.client.sights[.middle]?.mayor?.name == "Mayor 4")
        try table.wait(2)
        #expect(try table.isAlike(guest))
    }

    @Test func aSecondLookSendsOnlyWhatChanged() throws {
        let table = try table()
        let guest = try table.settled(ann)
        let other = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        var bytes = 0
        guest.onTheWay = {
            bytes += $0.utf8.count
            return $0
        }
        func look() -> Int {
            bytes = 0
            guest.client.look()
            table.settle()
            return bytes
        }
        #expect(look() > 2 * CityPicture.bytes)
        #expect(look() < 1000)
        let map = try table.region.city("southeast").city.map
        for x in 0..<map.width { other.client.request(try command("build Road \(x) 50 \(x) 50")) }
        try table.wait(10)
        #expect(look() < 3000)
        #expect(guest.client.sights[.southeast]?.picture == CityPicture(of: map))
        // One who comes back has nothing to go by, and gets the whole again.
        table.drop(guest)
        let again = try table.connect(ann, table.invite())
        again.client.look()
        table.settle()
        #expect(again.client.sights.count == 2 && again.client.sights[.southeast]?.picture == CityPicture(of: map))
    }

    @Test func aCityCantBeFoundedOffTheLand() throws {
        let table = try table()
        let guest = try table.connect(ann, table.invite())
        try table.host.trust(fingerprint(ann))
        table.settle()
        let founding = guest.client.found(.north, name: "Northton")
        table.settle()
        #expect(guest.answers[founding]?.contains("no north") == true && table.region.cities.isEmpty)
        // It isn't left as theirs, so they can still have another.
        let again = guest.client.found(.southeast, name: "Hill Town")
        table.settle()
        #expect(guest.answers[again] == "taken" && guest.client.cityID == "southeast")
    }

    // MARK: Spectators and agents

    @Test func aSpectatorSeesEverythingAndChangesNothing() throws {
        let table = try table()
        let mayor = try table.settled(ann, name: "Ann")
        let spectator = try table.watching(bob, name: "Bob", as: .spectator)
        #expect(spectator.client.role == .spectator && mayor.client.role == .mayor && spectator.client.stage == .withoutCity)
        #expect(mayor.news == [.watching("Bob", .spectator)] && spectator.news.isEmpty)
        spectator.client.visit(.northwest)
        spectator.client.look()
        table.settle()
        #expect(try table.isAlike(spectator) && spectator.client.sights[.northwest]?.mayor?.name == "Ann")
        let before = try table.region.city("northwest").city.checksum()
        let (tax, founding) = (spectator.client.request(.setTaxRate(3)), spectator.client.found(.southeast, name: "Bobton"))
        table.settle()
        #expect(spectator.answers[tax] == "spectator" && spectator.answers[founding]?.contains("no city") == true)
        #expect(try table.region.cities.count == 1 && table.region.city("northwest").city.checksum() == before)
        #expect(throws: FormatError.self) { try table.host.elect(fingerprint(bob), mayorOf: "northwest") }
        // A spectator talks as a mayor does, and is told apart.
        let line = spectator.client.chat("Nice harbour")
        table.settle()
        #expect(spectator.answers[line] == "taken" && mayor.news.last == .said(by: "Bob", .spectator, "Nice harbour"))
    }

    @Test func theClockIsTheMayorsAlone() throws {
        let table = try table()
        let mayor = try table.settled(ann)
        let spectator = try table.watching(bob, name: "Bob", as: .spectator)
        try table.wait(2)
        let saved = try table.region.city("northwest").savedStep
        mayor.client.leave()
        table.settle()
        let step = table.region.step
        #expect(try step > saved && table.region.city("northwest").savedStep == step)
        try table.wait(5)
        #expect(table.region.step == step && spectator.isOpen)
        // They can still look around, and see it go on once a mayor's back.
        spectator.client.visit(.northwest)
        table.settle()
        #expect(try table.isAlike(spectator))
        try table.connect(ann, table.invite())
        try table.wait(2)
        #expect(try table.region.step > step && table.isAlike(spectator))
    }

    @Test func spectatorsTakeNoMayorsPlace() throws {
        let table = try table()
        for index in 0..<8 { try table.watching(.make(), name: "Spectator \(index)", as: .spectator) }
        #expect(throws: FormatError.self) { try table.watching(.make(), name: "One more", as: .spectator) }
        for (index, quarter) in table.region.land.size.quarters.enumerated() { try table.settled(.make(), name: "Mayor \(index)", in: quarter) }
        #expect(table.region.cities.count == 4)
        #expect(table.host.players.count { $0.state == .here } == 12)
        // The last in hears who's watching already.
        #expect(table.guests.last?.news.count == 8)
        #expect(try HostBook.open(in: table.region.folder, of: .four).players.count == 12)
    }

    @Test func aSpectatorBecomesAMayorWithANewInvite() throws {
        let table = try table()
        table.drop(try table.watching(bob, name: "Bob", as: .spectator))
        let turnedAway = try table.connect(bob, table.invite(), name: "Bob")
        #expect(turnedAway.client.stage == .waitingForTrust)
        #expect(table.host.players.map(\.state) == [.waiting] && table.host.players.map(\.role) == [.mayor])
        try table.host.remove(fingerprint(bob))
        table.settle()
        // Still a spectator.
        #expect(turnedAway.client.stage == .ended(.refused(.denied)) && table.host.players.map(\.role) == [.spectator])
        try table.connect(bob, table.invite(), name: "Bob")
        try table.host.trust(fingerprint(bob))
        table.settle()
        let mayor = try #require(table.guests.last)
        mayor.client.found(.northwest, name: "Bobton")
        table.settle()
        #expect(mayor.client.role == .mayor && mayor.client.stage == .playing && table.host.players.count == 1)
        // It doesn't go the other way by itself.
        table.drop(mayor)
        #expect(try table.connect(bob, table.invite(as: .spectator), name: "Bob").client.role == .mayor)
    }

    @Test func agentsComeOnlyWhenTheHostHasThem() throws {
        let table = try table()
        let mayor = try table.settled(ann)
        #expect(table.host.agents == .off)
        #expect(throws: FormatError.self) { try table.invite(as: .agent) }
        try table.host.set(agents: .watch)
        let invite = try table.invite(as: .agent)
        // A person can't come in as an agent, or an agent as a person, and neither uses the invite up.
        #expect(try table.connect(bob, invite, name: "Bot").client.stage == .ended(.refused(.role)))
        #expect(try table.connect(bob, table.invite(), name: "Bot", isAgent: true).client.stage == .ended(.refused(.role)))
        #expect(try table.connect(bob, table.invite(as: .spectator), name: "Bot", isAgent: true).client.stage == .ended(.refused(.role)))
        let agent = try table.connect(bob, invite, name: "Bot", isAgent: true)
        #expect(table.host.players.last?.role == .agent)
        try table.host.trust(fingerprint(bob))
        table.settle()
        #expect(agent.client.role == .agent && mayor.news == [.watching("Bot", .agent)])
        #expect(try table.connect(bob, invite, name: "Bot").client.stage == .ended(.refused(.role)))

        try table.host.set(agents: .off)
        table.settle()
        #expect(agent.client.stage == .ended(.refused(.agents)) && mayor.client.stage == .playing)
        #expect(try table.connect(bob, invite, name: "Bot", isAgent: true, knowsCode: false).client.stage == .ended(.refused(.agents)))
        try table.host.set(agents: .watch)
        #expect(try table.connect(bob, invite, name: "Bot", isAgent: true, knowsCode: false).client.role == .agent)
    }

    @Test func anAgentTalksOnlyWhenItMayAndSlowly() throws {
        let table = try table()
        let mayor = try table.settled(ann)
        try table.host.set(agents: .watch)
        let agent = try table.watching(bob, name: "Bot", as: .agent)
        func say(_ text: String) -> String? {
            let number = agent.client.chat(text)
            table.settle()
            return agent.answers[number]
        }
        try table.wait(10)
        #expect(say("hello") == "agentsOnlyWatch")
        try table.host.set(agents: .chat)
        #expect(say("hello") == "taken" && say("hello again") == "tooFast")
        #expect(mayor.news.last == .said(by: "Bot", .agent, "hello"))
        try table.wait(9)
        #expect(say("now?") == "tooFast")
        try table.wait(1)
        #expect(say("now") == "taken")
        // Coming back doesn't make the wait any shorter.
        table.drop(agent)
        let again = try table.connect(bob, table.invite(), name: "Bot", isAgent: true)
        let number = again.client.chat("back")
        table.settle()
        #expect(again.answers[number] == "tooFast")
    }

    // Rules with mods that are a script and nothing else.
    private static func modded(_ scripts: [(String, String)]) -> CityDefinitions {
        var definitions = CityDefinitions.base
        definitions.mods = scripts.map { AppliedMod(id: $0.0, name: $0.0.capitalized, script: $0.1) }
        return definitions
    }

    private static let grants = """
        memory = memory or { months = 0 }
        function on_month(now)
          memory.months = memory.months + 1
          city.order("tax " .. memory.months % 10)
          city.order("funds " .. 1000 + memory.months)
          city.order("rename Month " .. memory.months)
          city.order("run 3")
        end
        """

    @Test func scriptsRunOnceAtTheHostAndEveryoneHearsOfTheirCheats() throws {
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: Self.modded([("grants", Self.grants), ("broken", "nothing.here = 1")]))
        let first = try table.settled(ann)
        let guest = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        #expect(first.client.definitions?.mods.map(\.script) == [nil, nil], "players have no scripts")
        try table.host.set(speed: .superFast)
        try table.wait(20)
        let months = table.region.step / CityCalendar.stepsPerMonth - (1950 - CityCalendar.startYear) * 12
        #expect(months > 14)
        for player in [first, guest] {
            #expect(try table.isAlike(player))
            let city = try #require(player.client.city)
            #expect(city.scriptMemories.isEmpty && city.treasury.funds > 1000 && city.name.hasPrefix("Month "))
            let cheats = player.news.filter { if case .scriptCheated = $0 { true } else { false } }
            #expect(cheats.count == 2 && cheats.contains(.scriptCheated(.northwest, mod: "grants", .setFunds(1001))), "\(cheats)")
            #expect(player.client.settled[.northwest]?.hasPrefix("Month ") == true)
        }
        // Someone who comes later hears of them, and opens a city its scripts have been at.
        let late = try table.watching(try Identity.make(), name: "Cat", as: .spectator)
        #expect(late.news.count(where: { if case .scriptCheated = $0 { true } else { false } }) == 2)
        late.client.visit(.northwest)
        table.settle()
        try table.wait(1)
        #expect(try table.isAlike(late))
        // The host hears of what was stopped and refused, in each city.
        #expect(table.notices.contains(.scriptSaid("Grants's script ordered 'run 3', which was refused: notHere", city: "southeast")))
        let stopped = table.notices.filter { if case .scriptStopped("Broken", _, _) = $0 { true } else { false } }
        #expect(stopped.count == 2)
    }

    @Test func aScriptAnswersWhatAPlayerDidBeforeTheClockMoves() throws {
        let source = "function on_ordinance(it) memory = it.id if it.what == 'enacted' then city.order('tax 3') end end"
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: Self.modded([("thrift", source)]))
        let guest = try table.settled(ann)
        try table.host.set(speed: .paused)
        guest.client.request(try command("ordinance smokeDetectors on"))
        table.settle()
        #expect(guest.client.city?.budget.taxRate == 3)
        #expect(try table.isAlike(guest))
        // And what it remembers is there if the server is killed now.
        let copy = try temporary.copy(of: table.region)
        #expect(try Region(opening: copy, definitions: .base) { _ in }.city("northwest").city.scriptMemories == ["thrift": #"{"string":"smokeDetectors"}"#])
    }

    private static let office = """
        memory = memory or 0
        local function show()
          city.window { title = "Office " .. memory, buttons = { { id = "invite", text = "Invite" }, { id = "close", text = "Close" }, { id = "never", text = "Never", enabled = false } } }
        end
        function on_open() show() city.ask("q", { title = "Q", buttons = { { id = "ok", text = "OK" } } }) end
        function on_press(it)
          if it.id == "close" then return city.window(nil) end
          memory = memory + 1
          show()
          city.headline("Crew " .. memory .. " Arrives")
          city.order("tax " .. memory)
        end
        function on_month() for i = 1, 40 do city.headline("Line " .. i) end end
        """

    /// The mayor has their mods' windows and presses their buttons, and whoever is looking hears the headlines.
    @Test func scriptsSpeakUpToWhoeverIsThere() throws {
        let table = try Table(temporary.url.appendingPathComponent("region"), definitions: Self.modded([("office", Self.office)]))
        let mayor = try table.settled(ann), guest = try table.settled(bob, name: "Bob", city: "Hill Town", in: .southeast)
        // A script is first told of its city once the clock moves.
        try table.host.set(speed: .normal)
        try table.wait(1)
        try table.host.set(speed: .paused)
        try table.wait(1)
        #expect(mayor.client.modWindows.mapValues(\.title) == ["office": "Office 0"] && guest.client.modWindows.count == 1)
        #expect(try table.region.city("northwest").city.modQuestions.isEmpty, "nobody may be there to answer")

        guest.client.visit(.northwest)
        table.settle()
        #expect(guest.client.modWindows.isEmpty, "it's another mayor's")
        let refused = guest.client.press("invite", of: "office"), pressed = mayor.client.press("invite", of: "office"), never = mayor.client.press("never", of: "office"), other = mayor.client.press("invite", of: "other")
        table.settle()
        #expect(guest.answers[refused] == "notOpen" && mayor.answers[never] == "noButton" && mayor.answers[other] == "noButton", "\(guest.answers) \(mayor.answers)")
        #expect(mayor.answers[pressed] == "taken" && mayor.client.modWindows["office"]?.title == "Office 1" && mayor.client.city?.budget.taxRate == 1)
        for player in [mayor, guest] { #expect(player.news.contains(.headline(.northwest, mod: "office", "Crew 1 Arrives"))) }

        // A visit's end brings the player's own back, and a window that's closed goes.
        guest.client.endVisit()
        table.settle()
        #expect(guest.client.modWindows["office"]?.title == "Office 0")
        mayor.client.press("close", of: "office")
        table.settle()
        #expect(mayor.client.modWindows.isEmpty)
        // A script that never stops talking is cut short.
        try table.host.set(speed: .superFast)
        try table.wait(4)
        let lines = mayor.news.filter { if case .headline(_, _, let text) = $0 { text.hasPrefix("Line") } else { false } }
        #expect(!lines.isEmpty && lines.count.isMultiple(of: NewsQueue.capacity) && lines.last == .headline(.northwest, mod: "office", "Line 40"), "\(lines.count)")
        #expect(try table.isAlike(mayor))
    }
}
