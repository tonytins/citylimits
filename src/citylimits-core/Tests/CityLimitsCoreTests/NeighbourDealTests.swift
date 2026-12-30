import CityLimitsContent
import CityLimitsText
import Foundation
import Testing

@testable import CityLimitsCore

/// Deals for power with the made-up neighbours, in the cities the game comes with: Bridgeport has plenty of power to
/// sell to all four, and Gingerbread Village little, and a line to the east alone.
struct NeighbourDealTests {
    private static func city(_ name: String) throws -> CitySimulation {
        let city = try CityFiles.read(GameContent.bundled.cities.appendingPathComponent("\(name).ctyx")).city
        city.randomDisasters = []
        return city
    }

    @Test func aSmallCityNobodyAsksCanStartADeal() throws {
        let village = try Self.city("Gingerbread Village")
        var offers = 0
        village.onEvent = { if case .neighbour(let news) = $0, news.kind == .offer { offers += 1 } }
        #expect(village.sparePower(on: .east) == 62 && village.mostPower(.citySells, on: .east) == 50)
        #expect(village.perform(.makeDeal(.east, .citySells, power: 100)) == .refused(.notEnoughPower))
        #expect(village.perform(.makeDeal(.east, .citySells, power: 50)) == .done)
        let deal = try #require(village.neighbours.deal(with: .east))
        #expect(deal.money == 20 && deal.endStep == village.tickCount + 10 * CityCalendar.stepsPerYear)
        #expect(village.perform(.makeDeal(.east, .cityBuys, power: 300)) == .refused(.dealStanding))
        village.run(steps: CityCalendar.stepsPerYear)
        #expect(offers == 0 && village.power.capacity == 350 && !village.power.isBrownedOut)
    }

    @Test func eachReasonNotToDealIsGiven() throws {
        let village = try Self.city("Gingerbread Village")
        #expect(village.perform(.makeDeal(.north, .cityBuys, power: 100)) == .refused(.linesDontMeet))
        for bad in [0, -50, 75, 350, Int.max, Int.min] { #expect(village.perform(.makeDeal(.east, .cityBuys, power: bad)) == .refused(.badAmount)) }
        #expect(village.perform(.makeDeal(.east, .cityBuys, power: 300)) == .done)
        #expect(village.neighbours.deal(with: .east)?.money == 180)
        #expect(village.perform(.breakDeal(.east)) == .done && village.perform(.makeDeal(.east, .cityBuys, power: 300)) == .refused(.holdsGrudge))
        village.perform(.setNextDoor(.east, CityNextDoor(name: "Hill Town", people: 5, joined: [.power])))
        #expect(village.perform(.makeDeal(.east, .cityBuys, power: 300)) == .refused(.realCityThere))
        let empty = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7)
        #expect(empty.perform(.makeDeal(.east, .cityBuys, power: 300)) == .refused(.tooFewPeople))
    }

    /// The village's line to the east is real, and one tile on the edge of the map isn't.
    @Test func aLooseLineMakesNoDeal() throws {
        let village = try Self.city("Gingerbread Village")
        let spot = (0..<village.map.width).first { village.perform(.build(BuildStroke(.powerLine, $0, 0))).wasTaken }
        #expect(spot != nil && village.neighbours.connections(to: .north).contains(.power))
        #expect(village.perform(.makeDeal(.north, .citySells, power: 50)) == .refused(.lineLeadsNowhere))
        #expect(village.perform(.makeDeal(.north, .cityBuys, power: 50)) == .refused(.lineLeadsNowhere))
        #expect(GameText.english.words(onDealWith: .north, .citySells, power: 50, in: village, mayor: "Mayor Ann").contains("isn't joined to a power plant in Gingerbread Village"))
        #expect(village.neighbours.hasLiveLine(to: .east))
    }

    /// Deals made while the city stands still count at once, before the power is next traced.
    @Test func noMoreIsSoldThanTheCityHas() throws {
        let city = try Self.city("Bridgeport")
        #expect(city.sparePower(on: .north) == 899)
        #expect(city.perform(.makeDeal(.north, .citySells, power: 500)) == .done && city.mostPower(.citySells, on: .east) == 350)
        #expect(city.perform(.makeDeal(.east, .citySells, power: 350)) == .done && city.mostPower(.citySells, on: .south) == 0)
        #expect(city.perform(.makeDeal(.south, .cityBuys, power: 200)) == .done && city.mostPower(.citySells, on: .west) == 200)
        city.run(steps: CityCalendar.stepsPerYear)
        #expect(!city.power.isBrownedOut)
    }

    @Test func theMayorCanAnswerAnOfferWithOthersTerms() throws {
        let city = try Self.city("Bridgeport")
        for _ in 0..<CityCalendar.stepsPerYear where city.neighbours.offer == nil { city.tick() }
        let offer = try #require(city.neighbours.offer)
        #expect(offer.power == 400 && offer.money == 160)
        #expect(city.perform(.makeDeal(offer.side, .citySells, power: 250)) == .done)
        #expect(city.neighbours.offer == nil && city.neighbours.deal(with: offer.side)?.money == 100)
    }

    /// What was offered for the spare power there was isn't sold once it's gone.
    @Test func anOfferForPowerThatsGoneIsRefused() throws {
        let city = try Self.city("Bridgeport")
        for _ in 0..<CityCalendar.stepsPerYear where city.neighbours.offer == nil { city.tick() }
        let offer = try #require(city.neighbours.offer)
        for side in Side.allCases where side != offer.side && city.mostPower(.citySells, on: side) > 0 {
            city.perform(.makeDeal(side, .citySells, power: city.mostPower(.citySells, on: side)))
        }
        #expect(city.perform(.acceptOffer) == .refused(.notEnoughPower) && city.neighbours.offer == offer)
    }

    @Test func aNeighbourAsksOnceToGoOnInTheLastYear() throws {
        let village = try Self.city("Gingerbread Village")
        var heard: [NeighbourNewsKind] = []
        village.onEvent = { if case .neighbour(let news) = $0 { heard.append(news.kind) } }
        #expect(village.perform(.makeDeal(.east, .cityBuys, power: 100)) == .done)
        let end = try #require(village.neighbours.deal(with: .east)?.endStep)
        village.run(steps: 8 * CityCalendar.stepsPerYear)
        #expect(heard == [.accepted])
        village.run(steps: CityCalendar.stepsPerYear + 100)
        #expect(heard == [.accepted, .renewal] && village.neighbours.asksToRenew(.east))
        // Saved while it's asked, it's the same city.
        let opened = try CityFiles.read(bytes: CityFiles.bytes(village), definitions: .base).city
        #expect(opened.neighbours.renewalsAsked == [.east] && opened.checksum() == village.checksum())
        // Turned down, it isn't asked again, and the deal runs out.
        #expect(opened.perform(.declineOffer) == .done)
        opened.run(steps: CityCalendar.stepsPerYear)
        #expect(opened.neighbours.deal(with: .east) == nil && opened.neighbours.offer == nil && opened.neighbours.renewalsAsked.isEmpty)
        // Taken, on other terms, it goes on from the end of the last one.
        #expect(village.perform(.makeDeal(.east, .cityBuys, power: 200)) == .done)
        #expect(village.neighbours.deals.map(\.endStep) == [end + 10 * CityCalendar.stepsPerYear] && village.neighbours.deals[0].money == 120)
        #expect(village.neighbours.renewalsAsked.isEmpty)
    }

    @Test func neighboursTakeTurnsToAsk() throws {
        let city = try Self.city("Bridgeport")
        var asked: Set<Side> = []
        for _ in 0..<(3 * CityCalendar.stepsPerYear) {
            city.tick()
            if let offer = city.neighbours.offer {
                asked.insert(offer.side)
                city.perform(.declineOffer)
            }
        }
        #expect(asked == Set(Side.allCases))
    }

    @Test func theMayorsDealsReplay() throws {
        let played = try Self.city("Bridgeport")
        var log = CommandLog(of: played)
        played.onCommand = { log.record($0, at: played.tickCount) }
        #expect(played.perform(.makeDeal(.west, .citySells, power: 300)) == .done)
        played.run(steps: 500)
        log.recordChecksum(of: played)
        try CommandLog(text: log.text()).replay(on: try Self.city("Bridgeport"))
    }

    /// The advisor is never wrong, so each opinion is held to the city's own figures.
    @Test func theAdvisorGoesByTheCitysFigures() throws {
        let (village, city) = (try Self.city("Gingerbread Village"), try Self.city("Bridgeport"))
        #expect(village.dealAdvice(on: .east, .citySells, power: 50) == .leavesLittle(12))
        #expect(village.dealAdvice(on: .east, .cityBuys, power: 50) == .notNeeded(spare: 62))
        #expect(village.dealAdvice(on: .east, .cityBuys, power: 100) == .roomToGrow(spare: 62))
        #expect(city.dealAdvice(on: .north, .citySells, power: 400) == .earnsItsKeep(left: 499))
        #expect(city.dealAdvice(on: .north, .cityBuys, power: 300) == .notNeeded(spare: 899))
        village.perform(.setTaxRate(0))
        guard case .runsAtALoss(let loss) = village.dealAdvice(on: .east, .cityBuys, power: 100) else { Issue.record("it should run at a loss"); return }
        #expect(loss == 60 - village.estimateBudget().cashFlow)
    }

    /// Whatever they answer has its words, with every name and figure filled in.
    @Test func aNeighbourAlwaysHasAnAnswer() throws {
        let village = try Self.city("Gingerbread Village")
        let text = GameText.english
        for side in Side.allCases {
            for kind in [DealKind.cityBuys, .citySells] {
                let words = text.words(onDealWith: side, kind, power: 50, in: village, mayor: "Mayor Ann")
                #expect(!words.isEmpty && !words.contains("%s"))
                #expect(!text.opinion(onDealWith: side, kind, power: 50, in: village).contains("%s"))
            }
        }
        #expect(text.words(onDealWith: .north, .cityBuys, power: 50, in: village, mayor: "Mayor Ann").contains("north edge of Gingerbread Village"))
    }
}
