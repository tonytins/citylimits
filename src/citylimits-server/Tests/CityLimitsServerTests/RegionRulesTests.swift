import CityLimitsCore
import CityLimitsNetwork
import Foundation
import Testing

@testable import CityLimitsServer

/// A region goes on with the rules it has, whatever is installed later.
struct RegionKeepsItsRulesTests {
    private let temporary = try! TemporaryFolder()
    private static let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding/examples").standardized
    private static let modded = SpecFolders.loadMods(examples, onto: .base).definitions

    private var folder: URL { temporary.url.appendingPathComponent("region") }

    private func open(_ definitions: CityDefinitions, at folder: URL? = nil, isAlone: Bool = false) throws(FormatError) -> Region {
        try Region(opening: folder ?? self.folder, definitions: definitions, isAlone: isAlone) { _ in }
    }

    // A region on the example mods, with a hotel zone and a log that goes on past its last save.
    private func hotels() throws -> Region {
        try Region.create(at: folder, year: 1950, land: RegionLand(seed: 2000))
        let region = try open(Self.modded)
        try region.found(.northwest, name: "Port Town")
        try region.found(.southeast, name: "Hill Town")
        for y in stride(from: 5, to: 95, by: 6) where hotelTiles(region) == 0 {
            for x in stride(from: 5, to: 115, by: 6) {
                let command = try CityCommand(line: "build ZoneCommercial \(x) \(y) \(x) \(y) hotel")
                if try region.perform(command, in: "northwest").wasTaken { break }
            }
        }
        #expect(hotelTiles(region) > 0)
        try region.run(steps: 70)
        _ = try region.perform(.setTaxRate(9), in: "southeast")
        return region
    }

    private func hotelTiles(_ region: Region) -> Int {
        let map = region.cities[0].city.map
        return (0..<map.height).reduce(0) { sum, y in sum + (0..<map.width).count { map[$0, y].type > 0 } }
    }

    private func checksums(_ region: Region) -> [UInt64] { region.cities.map { $0.city.checksum() } }

    @Test func aModTakenAwayDoesntChangeTheRegion() throws {
        let region = try hotels()
        // As a server that's killed leaves it, then opened where the mod isn't installed.
        let copy = try temporary.copy(of: region)
        let again = try open(.base, at: copy)
        #expect(checksums(again) == checksums(region) && again.definitions.checksum() == Self.modded.checksum())
        let art = try #require(again.definitions.zoneTypes["hotel"]?.drawings)
        #expect(art.hasPrefix(copy.standardizedFileURL.path + "/art/") && FileManager.default.fileExists(atPath: art))
    }

    @Test func aRegionFromBeforeTakesTheInstalledModsOnceItOpens() throws {
        let region = try hotels()
        let copy = try temporary.copy(of: region)
        let rules = copy.appendingPathComponent("rules.xml")
        for left in [rules, copy.appendingPathComponent("art")] { try FileManager.default.removeItem(at: left) }
        // On other mods its logs don't play again, and those aren't kept as its rules.
        #expect(throws: FormatError.self) { try open(.base, at: copy) }
        #expect(!FileManager.default.fileExists(atPath: rules.path))
        #expect(try checksums(open(Self.modded, at: copy)) == checksums(region))
        #expect(try checksums(open(.base, at: copy)) == checksums(region))
    }

    @Test func rulesThatCantBeReadStopTheRegionOpening() throws {
        let copy = try temporary.copy(of: hotels())
        try Data("<rules version=\"1\">".utf8).write(to: copy.appendingPathComponent("rules.xml"))
        do {
            _ = try open(Self.modded, at: copy)
            Issue.record("It opened.")
        } catch {
            #expect(error.message.contains("rules.xml can't be read"))
        }
    }

    @Test(arguments: [false, true])
    func theHostCanChangeTheRules(isAlone: Bool) throws {
        do {
            let region = try hotels()
            try region.save()
        }
        if isAlone {
            let region = try open(.base, isAlone: true)
            try region.run(steps: 70, in: "northwest")
        }
        try Region.changeRules(of: folder, to: .base, installed: Self.modded) { _ in }
        #expect(try RegionRules.kept(in: folder)?.definitions == .base)
        // Stopped before it opens again, or after one city has, it still opens.
        let first = try open(Self.modded, isAlone: isAlone)
        #expect(first.definitions == .base && first.cities.map(\.city.budget.taxRate) == [7, 9])
        #expect(hotelTiles(first) > 0)
        _ = try first.perform(.setTaxRate(3), in: "northwest")
        let again = try open(Self.modded, at: temporary.copy(of: first), isAlone: isAlone)
        #expect(checksums(again) == checksums(first))
    }

    @Test func theGameChangesTheRulesOnAThreadOfItsOwn() throws {
        do { _ = try hotels() }
        func change(to definitions: CityDefinitions) throws -> RulesChange.Done {
            let change = RulesChange(of: folder, to: definitions)
            let end = ContinuousClock.now + .seconds(60)
            while change.result == nil, .now < end { Thread.sleep(forTimeInterval: 0.01) }
            return try #require(change.result).get()
        }
        func mods() throws -> [String]? { try RegionRules.kept(in: folder)?.definitions.mods.map(\.id) }
        #expect(try change(to: .base).leftOut.isEmpty)
        #expect(try mods() == [])

        // Its cities still say which mods they were saved with, which isn't something left out.
        var damaged = CityDefinitions.base
        var hotel = try #require(Self.modded.zoneTypes["hotel"])
        hotel.drawings = temporary.url.appendingPathComponent("gone.png").path
        try damaged.addZoneType(hotel)
        damaged.mods = Self.modded.mods
        let done = try change(to: damaged)
        #expect(done.leftOut.count == 1 && done.leftOut[0].contains("gone.png"), "\(done.leftOut)")
        #expect(done.warnings.count > 1)
        #expect(try mods() == ["bylaws", "education", "parks-advisor", "relief-fund", "tourism"])

        let region = try open(.base)
        #expect(throws: FormatError.self, "It's open.") { _ = try change(to: .base) }
        #expect(try mods() == ["bylaws", "education", "parks-advisor", "relief-fund", "tourism"] && region.cities.count == 2)
    }

    @Test func theRulesCantChangeDuringADisaster() throws {
        do {
            let region = try hotels()
            var months = 0
            while !region.cities.contains(where: { $0.city.holdsSaving }), months < 1500 {
                try region.run(steps: CityCalendar.stepsPerMonth)
                months += 1
            }
            try #require(months < 1500, "no disaster struck")
        }
        do {
            try Region.changeRules(of: folder, to: .base, installed: .base) { _ in }
            Issue.record("They changed.")
        } catch {
            #expect(error.message.contains("can't change until"), "\(error.message)")
        }
        #expect(try RegionRules.kept(in: folder)?.definitions.mods.map(\.id) == ["bylaws", "education", "parks-advisor", "relief-fund", "tourism"])
        #expect(try open(.base).cities.count == 2)
    }

    @Test func theServerTakesAFolderOfMods() throws {
        func run(_ arguments: [String], mods: CityDefinitions = .base) -> (code: Int32, output: [String], error: [String]) {
            var (output, error): ([String], [String]) = ([], [])
            let runner = ServerRunner(
                version: "test",
                definitions: { folder in folder.map { SpecFolders.loadMods($0, onto: .base) } ?? (mods, ["installed"]) },
                input: { nil }, output: { output.append($0) }, error: { error.append($0) })
            return (runner.run([folder.path] + arguments), output, error)
        }
        func mods() throws -> [String]? { try RegionRules.kept(in: folder)?.definitions.mods.map(\.id) }

        #expect(run(["--new", "--mods", Self.examples.path]).code == 0)
        #expect(try mods() == ["bylaws", "education", "parks-advisor", "relief-fund", "tourism"])
        // What's wrong with the installed mods is nothing to a region with its own rules.
        #expect(run([]).error.isEmpty)
        #expect(try mods() == ["bylaws", "education", "parks-advisor", "relief-fund", "tourism"])
        let missing = run(["--mods", folder.appendingPathComponent("none").path])
        #expect(missing.code == 1 && missing.error.last?.contains("no folder of mods") == true)
        #expect(run(["--mods", temporary.url.path]).code == 0)
        #expect(try mods() == [])
    }
}
