@testable import CityLimitsCore
import CityLimitsText
import Testing

struct RegionDeskTests {
    private static let headlines = RegionHeadlines(
        founded: ["founded {city}"], renamed: ["{other} is {city}"], milestone: ["{city} has {count}"], largest: ["{city} passes {other}"])
    private var desk = RegionDesk(headlines: headlines)
    private var random = SeededGenerator(seed: 5)

    // Everything new it has to say, with nothing but news to tell.
    private mutating func told(_ cities: [RegionLand.Quarter: CityCoverage], shown: RegionLand.Quarter? = nil) -> [String] {
        var told: [String] = []
        while told.count < 10, let item = desk.next(covering: cities, shown: shown, random: &random) { told.append(item.text) }
        return told
    }

    @Test mutating func whatWasThereIsNoNewsAndWhatComesAfterIs() {
        #expect(told([.northwest: CityCoverage(name: "Ash", people: 9000)]).isEmpty)
        #expect(told([.northwest: CityCoverage(name: "Ash", people: 9000), .northeast: CityCoverage(name: "Birch")]) == ["founded Birch"])
        #expect(told([.northwest: CityCoverage(name: "Ash", people: 9000), .northeast: CityCoverage(name: "Beech")]) == ["Birch is Beech"])
        // A city that isn't heard of for a while, as when the connection breaks, isn't founded again.
        #expect(told([:]).isEmpty)
        #expect(told([.northwest: CityCoverage(name: "Ash"), .northeast: CityCoverage(name: "Beech")]).isEmpty)
    }

    @Test mutating func aCityIsNewsWhenItGrowsButNotTwice() {
        func ash(_ people: Int?) -> [RegionLand.Quarter: CityCoverage] { [.northwest: CityCoverage(name: "Ash", people: people)] }
        #expect(told(ash(nil)).isEmpty)
        #expect(told(ash(700)).isEmpty)
        #expect(told(ash(2100)) == ["Ash has 2,000"])
        #expect(told(ash(1500)).isEmpty)
        #expect(told(ash(2100)).isEmpty)
        // The one on the screen has papers of its own.
        #expect(told(ash(5100), shown: .northwest).isEmpty)
        #expect(told(ash(5100)).isEmpty)
    }

    @Test mutating func theLargestCityKeepsItsTitleUntilItsClearlyPassed() {
        func region(_ ash: Int, _ birch: Int?) -> [RegionLand.Quarter: CityCoverage] {
            [.northwest: CityCoverage(name: "Ash", people: ash), .southeast: CityCoverage(name: "Birch", people: birch)]
        }
        #expect(told(region(1100, nil)).isEmpty)
        #expect(told(region(1100, 1050)).isEmpty)
        #expect(told(region(1100, 1110)).isEmpty)
        #expect(told(region(1100, 1200)) == ["Birch passes Ash"])
        #expect(told(region(1210, 1200)).isEmpty)
    }

    @Test func chatterIsOnlyOfCitiesThereAre() throws {
        var random = SeededGenerator(seed: 5)
        func chatter(_ cities: [RegionLand.Quarter: CityCoverage]) -> Set<String> {
            var desk = RegionDesk(headlines: RegionHeadlines(flavour: ["flavour"], rivals: ["{city} and {other}"], mayorAway: ["{city} alone"]))
            let told = (0..<RegionDesk.chatterEvery * 60).map { _ in desk.next(covering: cities, shown: nil, random: &random)?.text }
            #expect(told.compactMap(\.self).count == 60)
            #expect(told[0] == nil)
            return Set(told.compactMap(\.self))
        }
        #expect(chatter([.northwest: CityCoverage(name: "Ash")]) == ["flavour"])
        let both: [RegionLand.Quarter: CityCoverage] = [.northwest: CityCoverage(name: "Ash"), .northeast: CityCoverage(name: "Birch", isMayorAway: true)]
        #expect(chatter(both) == ["flavour", "Ash and Birch", "Birch and Ash", "Birch alone"])
    }

    @Test func theGamesOwnLinesAreFilledIn() {
        var desk = RegionDesk(headlines: GameText.english.ticker().regionHeadlines)
        var random = SeededGenerator(seed: 5)
        var cities: [RegionLand.Quarter: CityCoverage] = [.northwest: CityCoverage(name: "Ash", people: 100, isMayorAway: true)]
        var told: [String] = []
        for step in 0..<400 {
            if step == 5 { cities[.northeast] = CityCoverage(name: "Birch", people: 10) }
            if step == 10 { cities[.northwest]?.name = "Aspen" }
            if step == 20 { cities[.northwest]?.people = 600 }
            if step == 30 { cities[.northeast]?.people = 1200 }
            if let item = desk.next(covering: cities, shown: nil, random: &random) { told.append(item.text) }
        }
        #expect(told.allSatisfy { $0.hasPrefix("FNN") && !$0.contains("{") })
        #expect(told.contains { $0.contains("1,000") })
    }

    @Test func aDeskWithNoLinesHasNoNews() {
        var desk = RegionDesk(headlines: RegionHeadlines())
        var random = SeededGenerator(seed: 5)
        for _ in 0..<50 { #expect(desk.next(covering: [.northwest: CityCoverage(name: "Ash")], shown: nil, random: &random) == nil) }
    }
}
