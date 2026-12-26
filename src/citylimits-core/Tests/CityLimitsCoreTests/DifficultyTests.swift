import Testing

@testable import CityLimitsCore

struct DifficultyTests {
    @Test func aHarderCityStartsWithLessMoney() {
        #expect(Difficulty.allCases.map { $0.funds(from: CityDefinitions.base.economy.startingFunds) } == [25_000, 12_500, 6_250])
    }

    @Test func itIsAShareOfWhatAModStartsACityWith() {
        #expect(Difficulty.allCases.map { $0.funds(from: 50_000) } == [50_000, 25_000, 12_500])
        #expect(Difficulty.allCases.map { $0.funds(from: 0) } == [0, 0, 0])
        #expect(Difficulty.hard.funds(from: SpecFormat.maxPrice) <= SpecFormat.maxPrice)
    }
}
