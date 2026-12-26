import CityLimitsCore
import CityLimitsNetwork
import Foundation
import Testing

@testable import CityLimitsServer

struct RegionMoveTests {
    private let temporary = try! TemporaryFolder()
    private var folder: URL { temporary.url.appendingPathComponent("Valley") }
    private let ann = String(repeating: "a", count: 64)
    private let bob = String(repeating: "b", count: 64)

    /// A region as version 1 kept it: each city on land of its own, in a folder named after it.
    private func ownLands(cities: [String] = ["port-town", "hill-town"]) throws -> Identity {
        let identity = try Identity.load(orMakeAt: folder.appendingPathComponent("identity.json"))
        try #"{"format":"citylimits-region","version":1,"year":1950}"#.write(to: folder.appendingPathComponent("region.json"), atomically: true, encoding: .utf8)
        for (index, id) in cities.enumerated() {
            let funds = index == 0 ? 54_321 : 300
            let city = CitySimulation(map: TerrainGenerator.generate(seed: 2000), seed: 2000, funds: funds, startYear: 1950)
            for command: CityCommand in [.rename("\(id) renamed"), .setDisasters([.fire]), .setTaxRate(3 + index), .setFunding(roads: 90, fire: 80, police: 70)] {
                #expect(city.perform(command).wasTaken)
            }
            city.perform(.setOrdinance(city.ordinances.all[0].id, enacted: index == 0))
            let journal = try CityJournal.start(city, in: folder.appendingPathComponent("cities/\(id)"))
            // Something since the last save, which only the log has.
            city.run(steps: 1000)
            city.perform(.setTaxRate(8 + index))
            try journal.add(.setTaxRate(8 + index), at: city.tickCount)
            try journal.mark(city)
        }
        var book = HostBook()
        book.speed = .fast
        book.requiresHybrid = true
        book.players = [.init(fingerprint: ann, name: "Ann", city: "port-town"), .init(fingerprint: bob, name: "Bob", city: nil)]
        book.invitations = [.init(mark: String(repeating: "c", count: 64))]
        try book.keep(in: folder)
        return identity
    }

    private func move() throws -> URL { try Region.moveToNewLand(folder, land: RegionLand(seed: 7), definitions: .base, warn: { _ in }) }
    private func open() throws -> Region { try Region(opening: folder, definitions: .base, warn: { Issue.record("\($0)") }) }
    private func listing(_ folder: URL) throws -> [String: Data] {
        var files: [String: Data] = [:]
        for case let path as String in FileManager.default.enumerator(atPath: folder.path)! {
            if path != "lock", let data = FileManager.default.contents(atPath: folder.appendingPathComponent(path).path) { files[path] = data }
        }
        return files
    }

    @Test func everythingButTheMapsGoesAlong() throws {
        let identity = try ownLands()
        #expect(Region.needsNewLand(folder))
        #expect(throws: FormatError.self) { try open() }
        let before = try listing(folder)

        let old = try move()
        #expect(old.lastPathComponent == "Valley (old land)" && Region.needsNewLand(old))
        #expect(try listing(old) == before)
        #expect(!Region.needsNewLand(folder))
        #expect(Region.folders(in: temporary.url).map(\.lastPathComponent) == ["Valley", "Valley (old land)"])

        let region = try open()
        #expect(region.year == 1950 && region.land.seed == 7)
        #expect(region.step == 50 * CityCalendar.stepsPerYear + 1000)
        // In the order of the old folders' names.
        #expect(region.cities.map(\.id) == ["northwest", "northeast"])
        #expect(region.cities.map(\.city.name) == ["hill-town renamed", "port-town renamed"])
        let (hill, port) = (region.cities[0].city, region.cities[1].city)
        // The poorer one is topped up, and the richer one keeps what it has.
        #expect(hill.treasury.funds == CityDefinitions.base.economy.startingFunds && port.treasury.funds == 54_321)
        #expect(hill.budget.taxRate == 9 && port.budget.taxRate == 8)
        let budget = port.budget
        #expect(budget.roadFunding == 90 && budget.fireFunding == 80 && budget.policeFunding == 70)
        #expect(hill.ordinances.enacted.isEmpty && port.ordinances.enacted == [port.ordinances.all[0].id])
        #expect(port.randomDisasters == [.fire])
        #expect(port.census.cityPopulation == 0)
        let land = region.land.map(of: .northeast)
        #expect(port.map[0, 0] == land[0, 0] && port.map[60, 50] == land[60, 50])

        let host = try RegionHost(region, version: "0.7.1", warn: { Issue.record("\($0)") }, onNotice: { _ in })
        #expect(host.identity.publicIdentity == identity.publicIdentity)
        #expect(host.speed == .fast && host.requiresHybrid)
        #expect(host.players.map(\.name) == ["Ann", "Bob"])
        #expect(host.players[0].city == "northeast" && host.players[1].city == nil)
        try region.run(steps: 100)
    }

    @Test func aMoveThatFailsOrIsCutShortLeavesTheOldRegion() throws {
        _ = try ownLands()
        let log = folder.appendingPathComponent("cities/port-town/1.log")
        let text = try String(contentsOf: log, encoding: .utf8)
        try (text + "999999 checksum 0123456789abcdef\n").write(to: log, atomically: true, encoding: .utf8)
        let before = try listing(folder)
        #expect(throws: FormatError.self) { try move() }
        #expect(try listing(folder) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.url.path) == ["Valley"])

        // What a move that was killed leaves beside it isn't a region to list, or in the way.
        try text.write(to: log, atomically: true, encoding: .utf8)
        try Region.create(at: temporary.url.appendingPathComponent(".Valley.new-land"), land: RegionLand(seed: 1))
        #expect(Region.folders(in: temporary.url).count == 1)
        _ = try move()
        #expect(try open().land.seed == 7)
        #expect(throws: FormatError.self) { try move() }
    }

    @Test func aRegionInUseOrAnotherOldOneIsntTouched() throws {
        _ = try ownLands(cities: [])
        let taken = temporary.url.appendingPathComponent("Valley (old land)")
        try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: true)
        do {
            let lock = try FolderLock(folder.appendingPathComponent("lock"))
            #expect(throws: FormatError("Another server has the region open.")) { try move() }
            withExtendedLifetime(lock) {}
        }
        #expect(try move().lastPathComponent == "Valley (old land 2)")
        #expect(try open().cities.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: taken.path).isEmpty)
    }

    @Test func theServerMovesARegionOnlyWhenTold() throws {
        _ = try ownLands()
        func run(_ arguments: [String]) -> (code: Int32, error: [String], output: [String]) {
            var (error, output): ([String], [String]) = ([], [])
            let code = ServerRunner(version: "test", definitions: { _ in (.base, []) }, input: { nil }, output: { output.append($0) }, error: { error.append($0) }).run(arguments)
            return (code, error, output)
        }
        let refused = run([folder.path])
        #expect(refused.code == 1 && refused.error.last?.contains("--new-land") == true && Region.needsNewLand(folder))
        let moved = run([folder.path, "--new-land", "--seed", "7"])
        #expect(moved.code == 0 && moved.error.count == 1 && moved.error[0].contains("Valley (old land)"))
        #expect(run([folder.path]).code == 0)
        #expect(run([folder.path, "--new-land"]).code == 1)
    }
}
