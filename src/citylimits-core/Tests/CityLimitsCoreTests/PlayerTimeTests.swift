import Testing

@testable import CityLimitsCore

struct PlayerTimeTests {
    private static func offer(_ side: Side = .east, step: Int = 0) -> Offer {
        Offer(side: side, kind: .citySells, power: 300, money: 120, years: 10, expiresStep: step)
    }

    /// Plays on, a sixtieth of a second at a time, and gives what came of the offer and when.
    private func play(_ time: inout PlayerTime, seconds: Double, offer: Offer?) -> [(at: Double, news: PlayerTime.OfferNews)] {
        let start = time.seconds
        var heard: [(at: Double, news: PlayerTime.OfferNews)] = []
        for _ in 0..<Int((seconds * 60).rounded()) {
            if let news = time.advance(1.0 / 60, offer: offer) { heard.append((time.seconds - start, news)) }
        }
        return heard
    }

    @Test func anOfferIsToldOfAtOnceAndWithdrawnAfterTwoMinutes() {
        var time = PlayerTime()
        let offer = Self.offer()
        #expect(play(&time, seconds: 119, offer: offer).map(\.news) == [.tell(offer)])
        #expect(play(&time, seconds: 2, offer: offer).first?.news == .withdraw)
    }

    /// At the fastest speed a neighbour can offer again within two seconds of an answer.
    @Test func theNextOfferRestsAndStillGetsItsTwoMinutes() throws {
        var time = PlayerTime()
        _ = play(&time, seconds: 10, offer: Self.offer())
        _ = play(&time, seconds: 1, offer: nil)
        let next = Self.offer(.west, step: 9)
        let heard = play(&time, seconds: 200, offer: next)
        let told = try #require(heard.first), withdrawn = try #require(heard.first { $0.news == .withdraw })
        #expect(told.news == .tell(next) && abs(told.at - 59) < 0.1)
        #expect(abs(withdrawn.at - told.at - PlayerTime.offerSeconds) < 0.1)
    }

    @Test func oneOfferInPlaceOfAnotherIsANewOne() {
        var time = PlayerTime()
        _ = play(&time, seconds: 100, offer: Self.offer(step: 1))
        let heard = play(&time, seconds: 100, offer: Self.offer(step: 2))
        #expect(heard.map(\.news) == [.tell(Self.offer(step: 2))])
    }

    @Test(arguments: [3600, .infinity, .nan, -5])
    func aStallDoesNotUseUpThePlayersTime(elapsed: Double) {
        var time = PlayerTime()
        _ = time.advance(0.1, offer: Self.offer())
        let news = time.advance(elapsed, offer: Self.offer())
        #expect(news == nil)
        #expect((0...1.1).contains(time.seconds))
    }

    @Test func residentsAreHeardAskingForTheSameThingEveryTwoMinutes() {
        var time = PlayerTime()
        var heard = ["curfew", "curfew", "recycling"].map { time.hearsPetition(for: $0) }
        for seconds in [119.0, 2] {
            _ = play(&time, seconds: seconds, offer: nil)
            heard.append(time.hearsPetition(for: "curfew"))
        }
        #expect(heard == [true, false, true, false, true])
    }

    private func over(_ time: inout PlayerTime, _ city: CitySimulation) -> [String] { time.refusalsOver(in: city.ordinances) }
    private func hears(_ time: inout PlayerTime, _ id: String) -> Bool { time.hearsPetition(for: id) }

    /// A year at normal speed, however fast the city runs.
    @Test func aRefusalIsOverAfterAYearOfPlay() {
        let city = SimulationParityTests.scriptedTown()
        var time = PlayerTime()
        #expect(city.perform(.declinePetition("smokeDetectors")) == .done)
        #expect(city.perform(.declinePetition("smokeDetectors")) == .refused(.noPetition))
        #expect(over(&time, city).isEmpty)
        _ = play(&time, seconds: 100, offer: nil)
        #expect(city.perform(.declinePetition("salesTax")) == .done && over(&time, city).isEmpty)
        _ = play(&time, seconds: 91, offer: nil)
        #expect(over(&time, city).isEmpty)
        _ = play(&time, seconds: 2, offer: nil)
        #expect(over(&time, city) == ["smokeDetectors"])
        #expect(city.perform(.allowPetition("smokeDetectors")) == .done && city.ordinances.turnedDown == ["salesTax"])
        #expect(over(&time, city).isEmpty)
        // Turned down again, it's another whole year.
        #expect(city.perform(.declinePetition("smokeDetectors")) == .done && over(&time, city).isEmpty)
    }

    /// Nothing burns in the town, and its taxes stay at 9%.
    @Test func aPetitionWaitsWhileItsWantedAndTwoMinutesAtLeast() throws {
        let mod = SpecFile("taxes.xml", #"<definitions version="1"><ordinance id="incomeTax"><petition when="taxRate" above="8"/></ordinance></definitions>"#)
        let map = TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256))
        let city = CitySimulation(map: map, seed: 1, definitions: try CityDefinitions.base.applying([mod]))
        city.perform(.setTaxRate(9))
        var time = PlayerTime()
        #expect(time.openPetitions(in: city).isEmpty)
        #expect(hears(&time, "smokeDetectors"))
        _ = play(&time, seconds: 1, offer: nil)
        #expect(hears(&time, "incomeTax"))
        #expect(time.openPetitions(in: city).map(\.id) == ["incomeTax", "smokeDetectors"])
        _ = play(&time, seconds: 130, offer: nil)
        #expect(time.openPetitions(in: city).map(\.id) == ["incomeTax"])

        city.perform(.declinePetition("incomeTax"))
        #expect(over(&time, city).isEmpty && time.openPetitions(in: city).isEmpty)
        // Asked for again once it's over, and not there before it's heard.
        city.perform(.allowPetition("incomeTax"))
        #expect(time.openPetitions(in: city).isEmpty && hears(&time, "incomeTax"))
        city.perform(.setOrdinance("incomeTax", enacted: true))
        #expect(time.openPetitions(in: city).isEmpty)
    }

    @Test func aTaxCutWaitsWhileTaxesAreHighAndRestsOnceItsAnswered() {
        let city = CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1)
        city.perform(.setTaxRate(12))
        var time = PlayerTime()
        #expect(time.openPetitions(in: city).isEmpty && hears(&time, "taxCut"))
        _ = play(&time, seconds: 130, offer: nil)
        // The mayor may cut taxes some other way first, and then it asks for a little less.
        city.perform(.setTaxRate(11))
        guard case .taxCut(let cut)? = time.openPetitions(in: city).first else { Issue.record("no petition"); return }
        #expect(cut.from == 11 && cut.to == 9)
        #expect(city.perform(.cutTax(to: 9)) == .done && time.openPetitions(in: city).isEmpty && over(&time, city).isEmpty)
        _ = play(&time, seconds: 193, offer: nil)
        #expect(over(&time, city) == ["taxCut"] && city.perform(.allowPetition("taxCut")) == .done)
        #expect(hears(&time, "taxCut") && time.openPetitions(in: city).count == 1)
        city.perform(.setTaxRate(7))
        #expect(time.openPetitions(in: city).isEmpty)
    }

    /// Four seconds to a count, so a year of warnings is as long as it was at normal speed.
    @Test func countsGoByAsTheyDoAtNormalSpeed() {
        var time = PlayerTime()
        _ = play(&time, seconds: 193, offer: nil)
        #expect(time.counts == CityCalendar.countsPerYear)
    }

    @Test func anOfferOutlastsTheCitysCalendarUntilItIsWithdrawn() {
        let city = SimulationParityTests.scriptedTown()
        let offer = Self.offer(step: city.tickCount + 192)
        city.neighbours.offer = offer
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        #expect(city.neighbours.offer == offer)
        var told: [NeighbourNewsKind] = []
        city.onEvent = { if case .neighbour(let news) = $0 { told.append(news.kind) } }
        #expect(city.perform(.withdrawOffer) == .done && city.neighbours.offer == nil && told == [.lapsed])
        #expect(!city.neighbours.holdsGrudge(.east, at: city.tickCount))
    }
}
