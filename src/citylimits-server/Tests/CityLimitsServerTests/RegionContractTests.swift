import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsServer

/// Power contracts between the cities of a region. The northwest has the plants, and the northeast
/// buys over lines that meet at the border.
struct RegionContractTests {
    private static let month = CityCalendar.stepsPerMonth
    private static let row = 30
    private static let bought = PowerTerms(.cityBuys, power: 300, money: 190, years: 2)
    private let temporary = try! TemporaryFolder()

    private func open(_ folder: URL, isAlone: Bool = false) throws -> Region {
        try Region(opening: folder, definitions: .base, isAlone: isAlone, warn: { Issue.record("\($0)") })
    }

    private func build(_ action: BuildAction, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) -> CityCommand {
        var stroke = BuildStroke(action, x1, y1)
        stroke.drag(to: x2, y2)
        return .build(stroke)
    }

    private func region() throws -> Region {
        let folder = temporary.url.appendingPathComponent("Valley")
        try Region.create(at: folder, land: RegionLand(seed: 2000))
        let region = try open(folder)
        try region.found(.northwest, name: "Port Town")
        try region.found(.northeast, name: "Hill Town")
        for (id, line) in [("northwest", build(.powerLine, 110, Self.row, 119, Self.row)), ("northeast", build(.powerLine, 0, Self.row, 9, Self.row))] {
            #expect(try region.perform(.setDisasters([]), in: id).wasTaken && region.perform(line, in: id).wasTaken)
            #expect(try region.city(id).city.neighbours.connections(to: id == "northwest" ? .east : .west) == .power)
        }
        #expect(try region.perform(build(.coalPowerPlant, 107, Self.row, 107, Self.row), in: "northwest").wasTaken)
        try region.run(steps: Self.month / 2)
        return region
    }

    private func agreed() throws -> Region {
        let region = try region()
        #expect(try region.perform(.power(.west, .offer(Self.bought)), in: "northeast").wasTaken)
        #expect(try region.perform(.power(.east, .accept(Self.bought.mirrored)), in: "northwest").wasTaken)
        return region
    }

    private func seller(_ region: Region) throws -> CitySimulation { try region.city("northwest").city }
    private func buyer(_ region: Region) throws -> CitySimulation { try region.city("northeast").city }
    private func sold(_ region: Region) throws -> PowerContract? { try seller(region).neighbours.power[.east]?.contract }
    private func bought(_ region: Region) throws -> PowerContract? { try buyer(region).neighbours.power[.west]?.contract }

    /// The lines still meet at the border, but the seller's is cut off from its plant.
    @Test func aSellersLooseLineSendsNothing() throws {
        let region = try agreed()
        try region.run(steps: 2 * Self.month)
        #expect(try bought(region)?.delivered == 300)
        #expect(try region.perform(build(.bulldoze, 114, Self.row, 114, Self.row), in: "northwest").wasTaken)
        try region.run(steps: 2 * Self.month)
        #expect(try bought(region)?.delivered == 0 && sold(region)?.delivered == 0)
    }

    @Test func anOfferCrossesTheBorderAndBack() throws {
        let region = try region()
        #expect(try region.perform(.power(.west, .offer(Self.bought)), in: "northeast").wasTaken)
        #expect(try seller(region).neighbours.power[.east]?.asked == Self.bought.mirrored)
        _ = try region.perform(.power(.west, .withdraw), in: "northeast")
        #expect(try seller(region).neighbours.power.isEmpty && buyer(region).neighbours.power.isEmpty)
        _ = try region.perform(.power(.west, .offer(Self.bought)), in: "northeast")
        _ = try region.perform(.power(.east, .decline), in: "northwest")
        #expect(try seller(region).neighbours.power.isEmpty && buyer(region).neighbours.power.isEmpty)
    }

    @Test func aContractIsPaidEachMonthForWhatArrived() throws {
        let region = try agreed()
        #expect(try sold(region)?.number == 1 && bought(region)?.number == 1 && bought(region)?.delivered == 0)
        try region.run(steps: Self.month)
        #expect(try bought(region)?.delivered == 300 && sold(region)?.delivered == 300)
        try region.run(steps: 11 * Self.month)
        #expect(try bought(region)?.paid == 190 && sold(region)?.paid == 190 && bought(region)?.months == 12)
        // The plant goes, and with it the power and the bills.
        _ = try region.perform(build(.bulldoze, 107, Self.row, 107, Self.row), in: "northwest")
        try region.run(steps: Self.month)
        #expect(try bought(region)?.delivered == 0 && sold(region)?.delivered == 0 && bought(region)?.paid == 190)
        try region.run(steps: 12 * Self.month)
        #expect(try bought(region) == nil && sold(region) == nil)
    }

    @Test func linesThatNoLongerMeetBringNothing() throws {
        let region = try agreed()
        try region.run(steps: Self.month)
        _ = try region.perform(build(.bulldoze, 0, Self.row, 0, Self.row), in: "northeast")
        try region.run(steps: Self.month)
        #expect(try bought(region)?.delivered == 0 && sold(region)?.delivered == 0)
    }

    @Test func breakingOnePaysTheOtherCity() throws {
        let region = try agreed()
        try region.run(steps: Self.month)
        let (from, to) = (try seller(region).treasury.funds, try buyer(region).treasury.funds)
        #expect(try region.perform(.breakDeal(.east), in: "northwest").wasTaken)
        #expect(try sold(region) == nil && bought(region) == nil)
        #expect(try seller(region).treasury.funds == from - 190 && buyer(region).treasury.funds == to + 190)
    }

    /// Stopped after any line of either log, from the offer to the break, both cities come out with the
    /// same contract, and no money is lost or made.
    @Test func aRegionStoppedAnywhereAgreesWithItself() throws {
        let region = try region()
        var stopped: [URL] = []
        region.onTold = { [temporary] _, _, _ in stopped.append(try! temporary.copy(of: region)) }
        func perform(_ command: CityCommand, _ id: String) throws {
            #expect(try region.perform(command, in: id, taken: { stopped.append(try! temporary.copy(of: region)) }).wasTaken)
        }
        try perform(.power(.west, .offer(Self.bought)), "northeast")
        try perform(.power(.east, .accept(Self.bought.mirrored)), "northwest")
        try region.run(steps: 2 * Self.month)
        try perform(.breakDeal(.east), "northwest")
        #expect(stopped.count >= 10)
        for folder in stopped {
            let reopened = try open(folder)
            let (seller, buyer) = (try seller(reopened).neighbours, try buyer(reopened).neighbours)
            let (here, there) = (seller.power[.east] ?? PowerDealings(), buyer.power[.west] ?? PowerDealings())
            #expect(here.asked == there.offered?.mirrored && here.agreed == there.agreed && here.broken == there.broken)
            #expect(here.contract?.terms == there.contract?.terms.mirrored && here.contract?.delivered == there.contract?.delivered && here.contract?.paid == there.contract?.paid)
            #expect(seller.money[.east]?.sent == buyer.money[.west]?.received)
        }
    }

    @Test func aRegionRunsOnTheSameFromItsLogs() throws {
        let region = try agreed()
        try region.run(steps: 5 * Self.month)
        let reopened = try open(temporary.copy(of: region))
        for each in [region, reopened] { try each.run(steps: 10 * Self.month - each.step) }
        #expect(reopened.cities.map { $0.city.checksum() } == region.cities.map { $0.city.checksum() })
    }

    @Test func aMonthIsPaidOnceByCitiesAtTheirOwnDates() throws {
        let region = try open(temporary.copy(of: agreed()), isAlone: true)
        // The buyer waits, and pays for the months the seller plays.
        let waiting = try buyer(region).tickCount
        try region.run(steps: 6 * Self.month, in: "northwest")
        #expect(try buyer(region).tickCount == waiting && bought(region)?.months == 6)
        #expect(try bought(region)?.paid == 95 && sold(region)?.paid == 95)
        // Then it plays the same ones, with the power and no second bill.
        try region.run(steps: 6 * Self.month, in: "northeast")
        #expect(try bought(region)?.paid == 95 && bought(region)?.delivered == 300)
        try region.run(steps: Self.month, in: "northeast")
        #expect(try bought(region)?.months == 7 && sold(region)?.paid == bought(region)?.paid)
    }
}
