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
