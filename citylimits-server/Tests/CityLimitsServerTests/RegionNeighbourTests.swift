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
        try Region.create(at: folder, seed: 2000)
        let region = try open(folder, isAlone: isAlone)
        for quarter in quarters { try region.found(quarter, name: "The \(quarter.rawValue)") }
        return region
    }

    private func names(_ region: Region, _ id: String) throws -> [Side: String] { try region.city(id).city.neighbours.nextDoor.mapValues(\.name) }

    @Test func citiesHearOfTheOnesBesideThemOnceAMonth() throws {
        let region = try found([.northwest, .northeast, .southeast])
        var heard: [String] = []
        region.onNextDoor = { id, step, command in heard.append("\(id) \(step) \(command.line)") }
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
        region.onNextDoor = { [temporary] _, _, _ in stopped.append(try! temporary.copy(of: region)) }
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
        try region.run(steps: Self.month, in: "northwest")
        #expect(try names(region, "northwest") == [.east: "The northeast"] && names(region, "northeast").isEmpty)
        let reopened = try open(temporary.copy(of: region), isAlone: true)
        #expect(try names(reopened, "northeast") == [.west: "The northwest"])
        #expect(try reopened.city("northeast").city.tickCount == 0)
    }
}
