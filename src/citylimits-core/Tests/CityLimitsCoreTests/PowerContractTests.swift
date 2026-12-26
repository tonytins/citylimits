import CityLimitsFiles
import Testing

@testable import CityLimitsCore

struct PowerContractTests {
    private static let terms = PowerTerms(.cityBuys, power: 300, money: 190, years: 2)
    private static let month = CityCalendar.stepsPerMonth

    private static func city(joined: Connections = .power) -> CitySimulation {
        let city = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7)
        city.treasury.restore(20_000)
        city.perform(.setNextDoor(.east, CityNextDoor(name: "Hill Town", people: 5, joined: joined)))
        return city
    }

    private static func buyer() -> CitySimulation {
        let city = city()
        city.perform(.power(.east, .asked(terms)))
        city.perform(.power(.east, .accept(terms)))
        return city
    }

    private static func contract(_ city: CitySimulation) -> PowerContract? { city.neighbours.power[.east]?.contract }

    @Test func anOfferStandsUntilItsAnsweredOrWithdrawn() {
        let city = Self.city()
        #expect(city.perform(.power(.east, .withdraw)) == .refused(.noOffer))
        #expect(city.perform(.power(.east, .offer(Self.terms))).wasTaken)
        city.run(steps: 13 * Self.month)
        #expect(city.neighbours.power[.east]?.offered == Self.terms)
        #expect(city.perform(.power(.east, .withdraw)).wasTaken && city.neighbours.power.isEmpty)
        city.perform(.power(.east, .offer(Self.terms)))
        #expect(city.perform(.power(.east, .declined)).wasTaken && city.neighbours.power.isEmpty)
    }

    @Test func onlyTheOfferThatWasSeenIsAccepted() {
        let city = Self.city()
        #expect(city.perform(.power(.east, .accept(Self.terms))) == .refused(.noOffer))
        city.perform(.power(.east, .asked(Self.terms)))
        #expect(city.perform(.power(.east, .accept(PowerTerms(.cityBuys, power: 300, money: 1, years: 2)))) == .refused(.offerChanged))
        #expect(city.perform(.power(.east, .accept(Self.terms))).wasTaken)
        #expect(Self.contract(city)?.number == 1 && Self.contract(city)?.startStep == Self.month && city.neighbours.power[.east]?.asked == nil)
        #expect(city.perform(.power(.east, .offer(Self.terms))) == .refused(.dealStanding))
    }

    @Test func aContractNeedsACityThereAndLinesThatMeet() {
        let city = Self.city(joined: [.road, .rail])
        #expect(city.perform(.power(.east, .offer(Self.terms))) == .refused(.linesDontMeet))
        #expect(city.perform(.power(.west, .offer(Self.terms))) == .refused(.noCityThere))
        for bad in [PowerTerms(.cityBuys, power: 0, money: 1, years: 1), PowerTerms(.cityBuys, power: 1, money: -1, years: 1), PowerTerms(.cityBuys, power: 1, money: 1, years: 101)] {
            #expect(city.perform(.power(.east, .offer(bad))) == .refused(.badTerms))
        }
    }

    @Test func aMonthIsBilledOnceAndAYearAddsUp() {
        let city = Self.buyer()
        for month in 0..<12 {
            #expect(city.perform(.power(.east, .bill(month: month, tiles: 300))).wasTaken)
            #expect(city.perform(.power(.east, .bill(month: month, tiles: 300))) == .refused(.badTerms))
        }
        #expect(city.treasury.funds == 20_000 - 190 && Self.contract(city)?.paid == 190)
        // Half the power is half the price.
        for month in 12..<24 { city.perform(.power(.east, .bill(month: month, tiles: 150))) }
        #expect(city.treasury.funds == 20_000 - 190 - 95)
        #expect(city.perform(.power(.east, .bill(month: 24, tiles: 150))) == .refused(.badTerms))
    }

    @Test func aBuyerWhoCantPayGetsNoneAndOwesNothing() {
        let city = Self.buyer()
        city.perform(.power(.east, .bill(month: 0, tiles: 300)))
        #expect(city.neighbours.powerTraded() == 300)
        city.treasury.restore(3)
        #expect(city.perform(.power(.east, .bill(month: 1, tiles: 300))).wasTaken)
        #expect(city.neighbours.powerTraded() == 0 && city.treasury.funds == 3)
    }

    // What the city says of its contracts while `body` runs.
    private static func news(from city: CitySimulation, _ body: () -> Void) -> [ContractNews.Kind] {
        var heard: [ContractNews.Kind] = []
        city.onEvent = { if case .contract(let news) = $0 { heard.append(news.kind) } }
        defer { city.onEvent = nil }
        body()
        return heard
    }

    @Test func theNewsTellsWhatTheOtherCityDid() {
        let city = Self.city()
        let heard = Self.news(from: city) {
            city.perform(.power(.east, .asked(Self.terms)))
            city.perform(.power(.east, .asked(nil)))
            city.perform(.power(.east, .asked(Self.terms)))
            city.perform(.power(.east, .decline))
            city.perform(.power(.east, .offer(Self.terms)))
            city.perform(.power(.east, .withdraw))
            city.perform(.power(.east, .offer(Self.terms)))
            city.perform(.power(.east, .declined))
            city.perform(.power(.east, .agreed(1, Self.terms)))
            city.perform(.power(.east, .broken(1)))
            city.perform(.power(.east, .agreed(2, Self.terms)))
            city.perform(.breakDeal(.east))
            city.perform(.power(.east, .agreed(3, Self.terms)))
            city.run(steps: 26 * Self.month)
        }
        #expect(heard == [
            .asked, .withdrawn, .asked, .declined(byOther: false), .declined(byOther: true), .signed, .broken(byOther: true),
            .signed, .broken(byOther: false), .signed, .ended,
        ])
    }

    @Test func theNewsTellsOfPowerOnlyWhenItChanges() {
        let buyer = Self.buyer()
        let heard = Self.news(from: buyer) {
            for (month, tiles) in [300, 300, 100, 100, 300].enumerated() { buyer.perform(.power(.east, .bill(month: month, tiles: tiles))) }
            buyer.treasury.restore(0)
            for month in 5..<7 { buyer.perform(.power(.east, .bill(month: month, tiles: 300))) }
        }
        #expect(heard == [.short(tiles: 100), .whole, .unpaid])

        let seller = Self.city()
        let told = Self.news(from: seller) {
            seller.perform(.power(.east, .agreed(1, Self.terms.mirrored)))
            for (tiles, paid) in [(300, 15), (300, 31), (0, 31), (300, 47)] { seller.perform(.power(.east, .supply(tiles: tiles, paid: paid))) }
        }
        #expect(told == [.signed, .short(tiles: 0), .whole])
    }

    @Test func aYearsMoneyIsForThePowerThatArrives() {
        let city = Self.buyer()
        #expect(city.neighbours.contractMoney() == (0, 0))
        city.perform(.power(.east, .bill(month: 0, tiles: 150)))
        #expect(city.neighbours.contractMoney() == (0, 95))
    }

    @Test func boughtPowerLightsACityWithNoPlant() {
        let city = TestCity(size: 24)
        city.builder.apply(BuildStroke(.zoneResidential, 18, 10))
        var line = BuildStroke(.powerLine, 20, 10)
        line.drag(to: 23, 10)
        city.builder.apply(line)
        let neighbours = CityNeighbours(map: city.map, seed: 1)
        var dealings = PowerDealings()
        dealings.contract = PowerContract(number: 1, terms: Self.terms, startStep: 0)
        neighbours.power[.east] = dealings
        let grid = PowerGrid()
        func trace() { grid.trace(city.map, definitions: .base, traded: neighbours.powerTraded(), entries: neighbours.powerEntries()) }
        trace()
        #expect(grid.poweredTileCount == 0)
        neighbours.power[.east]?.contract?.delivered = 300
        trace()
        #expect(grid.hasPower(18, 10) && grid.hasPower(23, 10) && !grid.isBrownedOut)
        neighbours.power[.east]?.contract?.delivered = 2
        trace()
        #expect(!grid.hasPower(18, 10) && grid.isBrownedOut)
    }

    @Test func breakingOneSendsAYearsMoneyAndNeedsIt() {
        let city = Self.buyer()
        city.treasury.restore(189)
        #expect(city.perform(.breakDeal(.east)) == .refused(.notEnoughMoney) && Self.contract(city) != nil)
        city.treasury.restore(200)
        #expect(city.perform(.breakDeal(.east)).wasTaken && Self.contract(city) == nil)
        #expect(city.treasury.funds == 10 && city.neighbours.money[.east]?.sent == 190)
        #expect(city.perform(.breakDeal(.east)) == .refused(.noDeal))
        // The next one is another.
        city.perform(.power(.east, .asked(Self.terms)))
        city.perform(.power(.east, .accept(Self.terms)))
        #expect(Self.contract(city)?.number == 2)
        #expect(city.perform(.power(.east, .broken(1))) == .refused(.noDeal))
        #expect(city.perform(.power(.east, .broken(2))).wasTaken && Self.contract(city) == nil)
    }

    @Test func aContractEndsWhenItsYearsAreUp() {
        let city = Self.buyer()
        city.run(steps: Self.month + 2 * CityCalendar.stepsPerYear - 1)
        #expect(Self.contract(city) != nil)
        city.run(steps: CityCalendar.stepsPerCount)
        #expect(Self.contract(city) == nil)
    }

    @Test func aSaveKeepsItAllUntilTheCityLeavesItsRegion() throws {
        let city = Self.buyer()
        city.perform(.power(.east, .bill(month: 0, tiles: 250)))
        city.perform(.power(.south, .asked(Self.terms)))
        let opened = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: .base).city
        #expect(opened.neighbours.power == city.neighbours.power && opened.neighbours.power.count == 2)
        #expect(opened.checksum() == city.checksum())
        opened.neighbours.leaveRegion()
        #expect(try CityFiles.read(bytes: CityFiles.bytes(opened), definitions: .base).city.neighbours.power.isEmpty)
    }

    @Test(arguments: [
        #"{"side":"up","offered":null,"asked":null,"agreed":0,"broken":0,"contract":null}"#,
        #"{"side":"east","offered":null,"asked":null,"agreed":0,"broken":1,"contract":null}"#,
        #"{"side":"east","offered":{"kind":"cityBuys","power":0,"money":1,"years":1},"asked":null,"agreed":0,"broken":0,"contract":null}"#,
        #"{"side":"east","offered":{"kind":"gift","power":1,"money":1,"years":1},"asked":null,"agreed":0,"broken":0,"contract":null}"#,
        #"{"side":"east","offered":null,"asked":null,"agreed":1,"broken":1,"contract":{"number":1,"terms":{"kind":"cityBuys","power":1,"money":1,"years":1},"startStep":0,"months":0,"delivered":0,"paid":0}}"#,
        #"{"side":"east","offered":null,"asked":null,"agreed":1,"broken":0,"contract":{"number":1,"terms":{"kind":"cityBuys","power":1,"money":1,"years":1},"startStep":0,"months":0,"delivered":2,"paid":0}}"#,
    ])
    func badContractsAreRefused(side: String) throws {
        let wrong = #expect(throws: FormatError.self) {
            try Fixtures.open(SimulationParityTests.scriptedTown(), withNeighbours: "contracts", as: JSON.parse("[\(side)]"))
        }
        #expect(wrong?.message.hasPrefix("neighbours.contracts[") == true)
    }
}
