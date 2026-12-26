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
            let told = (0..<TickerPace().fnn * 60).map { _ in desk.next(covering: cities, shown: nil, random: &random)?.text }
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

    // A city played alone whose neighbours never change, with as many people as it's given.
    private static func city() -> CitySimulation {
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12_000)), seed: 1)
        city.perform(.rename("Ash"))
        return city
    }

    @Test mutating func aCityAloneIsNewsWhenItPassesANeighbourAndOnlyOnce() throws {
        desk = RegionDesk(headlines: RegionHeadlines(founded: ["founded"], largest: ["largest"], passed: ["{city} passes {other}"]))
        let city = Self.city()
        // The first neighbour a growing city can pass, and how many people that takes.
        let marks = city.neighbours.all.filter { $0.share < 100 }.map { (name: $0.name, people: $0.start * 100 / (100 - $0.share) + 2) }
        let first = try #require(marks.min { $0.people < $1.people })
        #expect(first.people > 2000)

        func told(_ people: Int, _ desk: inout RegionDesk) -> [String] {
            city.census.cityPopulation = people
            var random = SeededGenerator(seed: 5)
            var told: [String] = []
            while told.count < 10, let item = desk.next(aroundAlone: city, random: &random) { told.append(item.text) }
            return told
        }
        #expect(told(0, &desk).isEmpty)
        #expect(told(first.people - 100, &desk).isEmpty)
        #expect(told(first.people, &desk) == ["Ash passes \(first.name)"])
        #expect(told(100, &desk).isEmpty)
        #expect(told(first.people, &desk).isEmpty)
        // One that was behind already when the city is opened isn't news.
        var opened = RegionDesk(headlines: RegionHeadlines(passed: ["{city} passes {other}"]))
        #expect(told(first.people, &opened).isEmpty)
        // A neighbour that grows as fast as the city is never passed, whatever the city's size.
        #expect(told(10_000_000, &desk).count == marks.count - 1)
    }

    @Test mutating func aCityAloneHearsOfItsNeighboursMilestonesAndNotItsOwn() {
        let city = Self.city()
        var told: [String] = []
        for people in stride(from: 0, through: 60_000, by: 500) {
            city.census.cityPopulation = people
            if let item = desk.next(aroundAlone: city, random: &random) { told.append(item.text) }
        }
        #expect(!told.isEmpty)
        #expect(told.allSatisfy { line in city.neighbours.all.contains { line.hasPrefix("\($0.name) has ") } })
        #expect(Set(told).count == told.count)
    }

    @Test func fnnFillsItsTurnInACityAlone() {
        var desk = RegionDesk(headlines: GameText.english.ticker().regionHeadlines)
        var random = SeededGenerator(seed: 5)
        let city = Self.city()
        let told = (0..<TickerPace().fnn * 60).compactMap { _ in desk.next(aroundAlone: city, random: &random)?.text }
        #expect(told.count == 60)
        #expect(told.allSatisfy { $0.hasPrefix("FNN") && !$0.contains("{") })
        #expect(told.contains { $0.contains("Ash") })
        // Nobody's mayor is away: a neighbour's isn't known.
        let away = GameText.english.lines(RegionNewsText.mayorAway).compactMap { $0.split(separator: "{").first }
        #expect(!told.contains { line in away.contains { line.hasPrefix($0) } })
    }

    @Test func aDeskWithNoLinesHasNoNews() {
        var desk = RegionDesk(headlines: RegionHeadlines())
        var random = SeededGenerator(seed: 5)
        for _ in 0..<50 { #expect(desk.next(covering: [.northwest: CityCoverage(name: "Ash")], shown: nil, random: &random) == nil) }
    }
}
