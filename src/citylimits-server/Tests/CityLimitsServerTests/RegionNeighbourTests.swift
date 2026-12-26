import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsServer

/// What the cities of a region hear of the ones beside them.
struct RegionNeighbourTests {
    private static let month = CityCalendar.stepsPerMonth
    private let temporary = try! TemporaryFolder()

    private func open(_ folder: URL, isAlone: Bool = false) throws -> Region {
        try Region(opening: folder, definitions: .base, isAlone: isAlone, warn: { Issue.record("\($0)") })
    }

    private func found(_ quarters: [RegionLand.Quarter], isAlone: Bool = false) throws -> Region {
        let folder = temporary.url.appendingPathComponent("Valley")
        try Region.create(at: folder, land: RegionLand(seed: 2000))
        let region = try open(folder)
        for quarter in quarters { try region.found(quarter, name: "The \(quarter.rawValue)") }
        return isAlone ? try open(temporary.copy(of: region), isAlone: true) : region
    }

    private func names(_ region: Region, _ id: String) throws -> [Side: String] { try region.city(id).city.neighbours.nextDoor.mapValues(\.name) }

    @Test func citiesHearOfTheOnesBesideThemOnceAMonth() throws {
        let region = try found([.northwest, .northeast, .southeast])
        var heard: [String] = []
        region.onTold = { id, step, command in heard.append("\(id) \(step) \(command.line)") }
        try region.run(steps: 1)
        #expect(try names(region, "northwest") == [.east: "The northeast"])
        #expect(try names(region, "northeast") == [.west: "The northwest", .south: "The southeast"])
        #expect(try names(region, "southeast") == [.north: "The northeast"])
        #expect(heard.count == 4 && heard.first == "northwest 0 nextdoor east 0 none The northeast")

        // A change waits for the month, and nothing is said where there's none.
        _ = try region.perform(.rename("Porto"), in: "northwest")
        try region.run(steps: Self.month - 1)
        #expect(heard.count == 4)
        try region.run(steps: 1)
        #expect(heard.count == 5 && heard.last == "northeast \(Self.month) nextdoor west 0 none Porto")
        try region.run(steps: 3 * Self.month)
        #expect(heard.count == 5)
    }

    /// Stopped at a month's end with only some of them told, they all come out as if it hadn't been.
    @Test func aRegionStoppedPartwayThroughTheTellingGoesOnTheSame() throws {
        let region = try found([.northwest, .northeast, .southwest, .southeast])
        try region.run(steps: Self.month)
        _ = try region.perform(.rename("Porto"), in: "northwest")
        var stopped: [URL] = []
        region.onTold = { [temporary] _, _, _ in stopped.append(try! temporary.copy(of: region)) }
        try region.run(steps: 10)
        try region.run(steps: 13 * Self.month)
        #expect(stopped.count == 2)
        for folder in stopped {
            let reopened = try open(folder)
            #expect(reopened.step == Self.month)
            try reopened.run(steps: 10)
            try reopened.run(steps: 13 * Self.month)
            #expect(reopened.cities.map { $0.city.checksum() } == region.cities.map { $0.city.checksum() })
        }
    }

    @Test func aWaitingCityHearsWhenItsOpenedAgain() throws {
        let region = try found([.northwest, .northeast], isAlone: true)
        _ = try region.perform(.rename("Porto"), in: "northwest")
        try region.run(steps: Self.month, in: "northwest")
        #expect(try names(region, "northwest") == [.east: "The northeast"] && names(region, "northeast") == [.west: "The northwest"])
        let reopened = try open(temporary.copy(of: region), isAlone: true)
        #expect(try names(reopened, "northeast") == [.west: "Porto"])
        #expect(try reopened.city("northeast").city.tickCount == 0)
    }

    // MARK: Money

    private func funds(_ region: Region) -> [Int] { region.cities.map(\.city.treasury.funds) }

    @Test func moneySentArrivesAtOnceAndRunsOnTheSameFromTheLog() throws {
        let region = try found([.northwest, .northeast])
        #expect(try region.perform(.sendMoney(.east, total: 5000), in: "northwest") == .refused(.noCityThere))
        try region.run(steps: 10)
        let before = funds(region)
        #expect(try region.perform(.sendMoney(.east, total: 5000), in: "northwest").wasTaken)
        #expect(funds(region) == [before[0] - 5000, before[1] + 5000])
        #expect(try region.perform(.sendMoney(.west, total: 700), in: "northeast").wasTaken)
        #expect(funds(region) == [before[0] - 4300, before[1] + 4300])
        #expect(!(try region.perform(.sendMoney(.east, total: 5000), in: "northwest").wasTaken))
        try region.run(steps: 13 * Self.month)
        let reopened = try open(temporary.copy(of: region))
        // It comes back as of the last month's mark.
        #expect(reopened.step == 13 * Self.month)
        try reopened.run(steps: region.step - reopened.step)
        #expect(reopened.cities.map { $0.city.checksum() } == region.cities.map { $0.city.checksum() })
    }

    /// Stopped after the money is down as sent and before it arrives, it arrives once on opening.
    @Test(arguments: [false, true])
    func aRegionStoppedBeforeTheMoneyArrivesPaysItOnce(isAlone: Bool) throws {
        let region = try found([.northwest, .northeast], isAlone: isAlone)
        for id in isAlone ? ["northwest", "northeast"] : ["northwest"] {
            if isAlone { try region.run(steps: 10, in: id) } else { try region.run(steps: 10) }
        }
        let before = funds(region)
        _ = try region.perform(.sendMoney(.east, total: 5000), in: "northwest")
        let folder = try temporary.copy(of: region)
        // The receiver's log without its last line is what a server killed in between leaves.
        let cityFolder = folder.appendingPathComponent("cities/northeast")
        let name = try #require(FileManager.default.contentsOfDirectory(atPath: cityFolder.path).first { $0.hasSuffix(".log") })
        let log = cityFolder.appendingPathComponent(name)
        let text = try String(contentsOf: log, encoding: .utf8)
        let start = try #require(text.range(of: "\n", options: .backwards, range: text.startIndex..<text.index(before: text.endIndex))).upperBound
        #expect(text[start...].hasSuffix("receive west 5000\n"))
        try String(text[..<start]).write(to: log, atomically: true, encoding: .utf8)
        for _ in 0..<2 {
            let reopened = try open(folder, isAlone: isAlone)
            #expect(funds(reopened) == [before[0] - 5000, before[1] + 5000])
        }
    }

    @Test func moneyReachesACityThatWaitsAtItsOwnDate() throws {
        let region = try found([.northwest, .northeast], isAlone: true)
        try region.run(steps: 3 * Self.month, in: "northwest")
        let waiting = try region.city("northeast").city
        let before = waiting.treasury.funds
        _ = try region.perform(.sendMoney(.east, total: 5000), in: "northwest")
        #expect(waiting.treasury.funds == before + 5000 && waiting.tickCount == 0)
    }
}
