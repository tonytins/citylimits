import CityLimitsCore
import CityLimitsNetwork
import Foundation
import Testing

@testable import CityLimitsServer

/// A region from when one could be played alone, where each city waits at a date of its own, and what
/// it takes for its cities to share a clock again.
struct RegionDatesTests {
    private let temporary = try! TemporaryFolder()
    private var folder: URL { temporary.url.appendingPathComponent("Valley") }
    private static let year = CityCalendar.stepsPerYear

    private func open(_ folder: URL, isAlone: Bool) throws(FormatError) -> Region {
        try Region(opening: folder, definitions: .base, isAlone: isAlone, warn: { Issue.record("\($0)") })
    }
    private func together() throws -> URL { try Region.bringTogether(folder, definitions: .base, warn: { Issue.record("\($0)") }) }
    private func steps(_ region: Region) -> [Int] { region.cities.map(\.city.tickCount) }

    // One could found cities then as well, all in the region's first January.
    private func found(_ northwest: String, _ southeast: String) throws {
        try Region.create(at: folder, land: RegionLand(seed: 2000))
        let region = try open(folder, isAlone: false)
        try region.found(.northwest, name: northwest)
        try region.found(.southeast, name: southeast)
    }

    // Port Town three years and a bit in, and Hill Town two months.
    private func apart() throws {
        try found("Port Town", "Hill Town")
        let region = try open(folder, isAlone: true)
        try region.run(steps: 3 * Self.year + 5, in: "northwest")
        _ = try region.perform(.setTaxRate(4), in: "southeast")
        try region.run(steps: 128, in: "southeast")
        try region.save()
    }

    @Test func onlyOneCityRunsAndTheOthersWait() throws {
        try apart()
        let region = try open(folder, isAlone: true)
        #expect(steps(region) == [3 * Self.year + 5, 128] && region.cities.map(\.city.foundedYear) == [1900, 1900])
        // The one behind goes on from where it was, and its commands are written at its own date.
        try region.run(steps: 70, in: "southeast")
        #expect(try region.perform(.setTaxRate(9), in: "southeast").wasTaken)
        let reopened = try open(temporary.copy(of: region), isAlone: true)
        #expect(steps(reopened) == [3 * Self.year + 5, 198])
        #expect(reopened.cities.map { $0.city.checksum() } == region.cities.map { $0.city.checksum() })
        #expect(throws: FormatError.self) { try region.run(steps: 1) }
    }

    @Test func aSharedClockWaitsUntilTheCitiesAreBroughtTogether() throws {
        try apart()
        #expect(Region.datesApart(folder) == 128...(3 * Self.year + 5))
        #expect(throws: FormatError.self) { try open(folder, isAlone: false) }
        let before = try open(folder, isAlone: true).cities.map { ($0.city.id, $0.city.checksum()) }
        _ = try Identity.load(orMakeAt: folder.appendingPathComponent(RegionHost.identityName))

        let copy = try together()
        #expect(copy.lastPathComponent == "Valley (offline)" && Region.datesApart(folder) == nil)
        let region = try open(folder, isAlone: false)
        #expect(steps(region) == [3 * Self.year + 5, 3 * Self.year + 5] && region.cities[1].city.budget.taxRate == 4)
        #expect(region.cities[0].city.checksum() == before[0].1 && region.cities.map(\.city.id) == before.map(\.0))

        // The copy is as it was, and nothing takes it for the region it came from.
        #expect(Region.datesApart(copy) != nil && !FileManager.default.fileExists(atPath: copy.appendingPathComponent(RegionHost.identityName).path))
        let kept = try open(copy, isAlone: true)
        #expect(kept.cities.map { $0.city.checksum() } == before.map(\.1))
        #expect(kept.id != region.id && Set((kept.cities + region.cities).map(\.city.id)).count == 4)
        // Its ids are its own for good.
        #expect(throws: FormatError.self) { try together() }
    }

    @Test func citiesAtOneDateNeedNothing() throws {
        try found("Town", "Town")
        do {
            let region = try open(folder, isAlone: true)
            for id in ["northwest", "southeast"] { try region.run(steps: 100, in: id) }
            try region.save()
        }
        #expect(Region.datesApart(folder) == nil)
        let region = try open(folder, isAlone: false)
        try region.run(steps: 10)
        #expect(steps(region) == [110, 110])
    }

    /// Anything left hidden by a copy that was cut short is made again, and a name that's taken isn't used.
    @Test func aCopyCutShortIsMadeAgain() throws {
        try apart()
        for name in [".Valley.offline", "Valley (offline)"] {
            try FileManager.default.createDirectory(at: temporary.url.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        #expect(try together().lastPathComponent == "Valley (offline 2)")
        #expect(Region.folders(in: temporary.url).map(\.lastPathComponent) == ["Valley", "Valley (offline 2)"])
    }

    @Test func aRegionKeepsItsIDAndAnOlderOneIsGivenOne() throws {
        try Region.create(at: folder, land: RegionLand(seed: 2000))
        let id = try open(folder, isAlone: false).id
        #expect(try open(folder, isAlone: false).id == id)
        let file = folder.appendingPathComponent(Region.fileName)
        try Data(#"{"format":"citylimits-region","version":2,"year":1950,"seed":7}"#.utf8).write(to: file)
        let given = try open(folder, isAlone: false)
        #expect(given.id != id && given.year == 1950 && given.land.seed == 7)
        let kept = given.id
        #expect(try Region.Basics(of: folder).id == kept)
        try Data(#"{"format":"citylimits-region","version":2,"id":"mine","year":1950,"seed":7}"#.utf8).write(to: file)
        #expect(throws: FormatError.self) { try open(folder, isAlone: false) }
    }

    @Test func theServerBringsCitiesTogetherOnlyWhenTold() throws {
        try apart()
        func run(_ arguments: [String]) -> (code: Int32, error: [String]) {
            var error: [String] = []
            let code = ServerRunner(version: "test", definitions: { _ in (.base, []) }, input: { nil }, output: { _ in }, error: { error.append($0) }).run(arguments)
            return (code, error)
        }
        let refused = run([folder.path])
        #expect(refused.code == 1 && refused.error.last?.contains("--catch-up") == true && Region.datesApart(folder) != nil)
        let caughtUp = run([folder.path, "--catch-up"])
        #expect(caughtUp.code == 0 && caughtUp.error.count == 1 && caughtUp.error[0].contains("Valley (offline)"))
        #expect(run([folder.path]).code == 0)
        #expect(run([folder.path, "--catch-up"]).code == 1 && run([folder.path, "--catch-up", "--new"]).code == 2)
    }
}
