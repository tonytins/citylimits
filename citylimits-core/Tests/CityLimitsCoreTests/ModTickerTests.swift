import Foundation
import Testing

@testable import CityLimitsCore

struct ModTickerTests {
    private static func mod(_ id: String, in folder: URL, _ files: [String: String]) throws {
        let manifest = ["mod.xml": #"<mod version="1" id="\#(id)" name="Mod"/>"#]
        for (path, text) in files.merging(manifest, uniquingKeysWith: { given, _ in given }) {
            let file = folder.appendingPathComponent("\(id)/\(path)")
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
    }

    private static func load(_ folder: URL) -> (definitions: CityDefinitions, ticker: ModTicker, mods: [InstalledMod], problems: [String]) {
        SpecFolders.installedMods(folder, onto: .base, off: [])
    }

    @Test func aModsLinesAreForTheTickerAndLeaveNoMarkOnACity() throws {
        try Fixtures.withTemporaryFolder { folder in
            try Self.mod("a-lines", in: folder, [
                "english.dir/_21_headlines.cst": "1.flavour ^Lighthouse\n Lost^\n2.flavour ^Lighthouse Found^\n3.winter ^Snow^\n4.loading ^Not the ticker's^",
                "english.dir/_23_stories.cst": "1.lighthouse ^One^\n2.accordions ^More^\n3.lighthouse ^Two^",
                "english.dir/_24_fnn.cst": "1.rivals ^{city} Or {other}?^",
                "english.dir/_19_messages.cst": "1.highTaxes ^Ouch^\n2.somedayMessage ^Later^",
                "ticker.xml": #"<definitions version="1"><ticker><silence headlines="tip nonsense floodSigns" stories="tigerpaw"/></ticker></definitions>"#,
            ])
            try Self.mod("b-more", in: folder, [
                "english.dir/_23_stories.cst": "1.lighthouse ^Three^",
                "english.dir/_19_messages.cst": "1.highTaxes ^Ow^",
                "rules.xml": #"<definitions version="1"><economy startingFunds="1"/><ticker><silence fnn="all"/></ticker></definitions>"#,
            ])
            let loaded = Self.load(folder), ticker = loaded.ticker
            #expect(loaded.mods.allSatisfy { $0.state == .on } && loaded.problems.isEmpty)
            // Only the one that changed something besides is a city's to keep.
            #expect(loaded.definitions.mods.map(\.id) == ["b-more"])
            #expect(ticker.headlines == ["flavour": ["Lighthouse Lost", "Lighthouse Found"], "winter": ["Snow"]])
            #expect(ticker.stories == ["lighthouse": ["One", "Two", "Three"], "accordions": ["More"]] && ticker.storyNames == ["lighthouse", "accordions"])
            #expect(ticker.fnn == ["rivals": ["{city} Or {other}?"]] && ticker.messages == [.highTaxes: "Ow"])
            #expect(ticker.silentHeadlines.names == ["tip"] && ticker.silentStories.covers("tigerpaw") && !ticker.silentStories.covers("ishard"))
            #expect(ticker.silentFNN.covers("rivals"))
        }
    }

    @Test func aMistakeInTheTickersPartSkipsTheModWhole() throws {
        try Fixtures.withTemporaryFolder { folder in
            let rules = #"<definitions version="1"><economy startingFunds="1"/></definitions>"#
            try Self.mod("a-long", in: folder, ["rules.xml": rules, "english.dir/_21_headlines.cst": "1.flavour ^\(String(repeating: "z", count: 121))^"])
            try Self.mod("b-open", in: folder, ["rules.xml": rules, "english.dir/_23_stories.cst": "1.tale ^Once"])
            try Self.mod("c-plain", in: folder, ["rules.xml": rules, "english.dir/_24_fnn.cst": "1 ^Breaking^"])
            try Self.mod("d-twice", in: folder, ["rules.xml": rules, "english.dir/_19_messages.cst": "1.highTaxes ^A^\n2.highTaxes ^B^"])
            try Self.mod("e-silence", in: folder, ["rules.xml": rules, "t.xml": #"<definitions version="1"><ticker><silence/></ticker></definitions>"#])
            let loaded = Self.load(folder)
            #expect(loaded.definitions == .base && loaded.ticker == ModTicker())
            #expect(SpecFolders.skipped(loaded.mods) == [
                "The mod 'a-long' was skipped: english.dir/_21_headlines.cst: flavour: needs 1 to 120 characters, not 121.",
                "The mod 'b-open' was skipped: english.dir/_23_stories.cst: line 1: the text has no closing ^.",
                "The mod 'c-plain' was skipped: english.dir/_24_fnn.cst: '1' needs to be a number, a period, and the name of its set.",
                "The mod 'd-twice' was skipped: english.dir/_19_messages.cst: highTaxes: is given twice.",
                "The mod 'e-silence' was skipped: t.xml: line 1, <silence>: needs headlines, stories, or fnn.",
            ])
        }
    }

    // It passes with nothing said, and the ticker goes on to the next line.
    @Test func aSilencedMilestoneLeavesTheTurnToAnotherLine() {
        let city = SimulationParityTests.scriptedTown()
        city.census.cityPopulation = 0
        var random = SeededGenerator(seed: 1)
        var silent = NewsDesk(city: city, headlines: Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: [:]))
        var telling = NewsDesk(city: city, headlines: Headlines(flavour: ["flavour"], populationMilestone: ["{count}"], newYear: [], reactive: [:]))
        city.census.cityPopulation = 600
        #expect(silent.next(for: city, mayor: "Mayor", random: &random)?.text == "flavour")
        #expect(telling.next(for: city, mayor: "Mayor", random: &random)?.text == "500")
    }

    private static func news(_ entries: String) -> [String: String] {
        ["t.xml": "<definitions version=\"1\"><ticker>\n\(entries)\n</ticker></definitions>"]
    }

    @Test func aModsNewsHasATriggerAndItsLinesInEitherPlace() throws {
        try Fixtures.withTemporaryFolder { folder in
            let table = ["english.dir/_21_headlines.cst": "1.coldSnap ^Brr^\n2.unheard ^Ignored^"]
            try Self.mod("a-news", in: folder, Self.news("""
                <news id="coldSnap" when="month" is="12 1 2" rest="30"><and when="population" above="0"/><headline>Pipes Freeze</headline></news>
                <news id="boom" when="funds" above="50000"><headline>Rich</headline></news>
                """).merging(table) { $1 })
            try Self.mod("b-more", in: folder, Self.news(#"<news id="boom" when="funds" above="90000"><headline>Richer</headline></news>"#))
            let ticker = Self.load(folder).ticker
            #expect(ticker.triggers == NewsTrigger.games + [
                NewsTrigger(id: "coldSnap", conditions: [.init(condition: .month, limit: .among([12, 1, 2])), .init(condition: .population, limit: .above(0))], rest: 30),
                NewsTrigger(id: "boom", conditions: [.init(condition: .funds, limit: .above(90_000))]),
            ])
            #expect(ticker.headlines == ["coldSnap": ["Pipes Freeze", "Brr"], "boom": ["Rich", "Richer"]])
        }
    }

    @Test(arguments: [
        (#"<news when="funds" above="1"/>"#, "<news> id: is required."),
        (#"<news id="a-b" when="funds" above="1"/>"#, "<news> id: 'a-b' needs 1 to 64 letters and digits, starting with a letter."),
        (#"<news id="fireSigns" when="month" is="1"/>"#, "<news> id: 'fireSigns' is a set only the game can tell when to use, so news of your own needs another id."),
        (#"<news id="flavour" when="month" is="1"/>"#, "<news> id: 'flavour' is a set only the game can tell when to use, so news of your own needs another id."),
        (#"<pace stories="0"/>"#, "<pace> stories: needs a number from 1 to 1000, not 0."),
        (#"<pace flavour="101"/>"#, "<pace> flavour: needs a number from 0 to 100, not 101."),
        (#"<news id="a" when="funds"/>"#, "<news>: funds needs one of above, below, or is."),
        (#"<news id="a" when="month" is="13"/>"#, "<news> is: needs a number from 1 to 12, not 13."),
        (#"<news id="a" when="month" is=""/>"#, "<news> is: needs 1 to 12 numbers, not 0."),
        (#"<news id="a" when="month" is="1" above="2"/>"#, "<news>: month needs one of above, below, or is."),
        (#"<news id="a" when="funds" above="1"><and when="weather" above="1"/></news>"#, "<and> when: 'weather' is not one of"),
        (#"<news id="a" when="funds" above="1" rest="0"/>"#, "<news> rest: needs a number from 1 to 1000, not 0."),
        (#"<news id="a" when="funds" above="1"/><news id="a" when="funds" above="1"/>"#, "<news> id: 'a' is defined twice."),
        ("<news id=\"a\" when=\"funds\" above=\"1\">\(String(repeating: "<and when=\"funds\" above=\"1\"/>", count: 8))</news>", "<news>: has 9 conditions; the most is 8."),
    ])
    func aMistakeInNewsSkipsTheMod(entry: String, problem: String) throws {
        try Fixtures.withTemporaryFolder { folder in
            try Self.mod("a", in: folder, Self.news(entry))
            let loaded = Self.load(folder)
            let said = SpecFolders.skipped(loaded.mods).first ?? ""
            #expect(said.hasPrefix("The mod 'a' was skipped: t.xml: line 2, \(problem)"), "\(said)")
            #expect(loaded.ticker == ModTicker())
        }
    }

    @Test func aModChangesWhenTheGamesNewsIsToldAndHowOften() throws {
        try Fixtures.withTemporaryFolder { folder in
            try Self.mod("a", in: folder, Self.news(#"<pace stories="2" flavour="0"/><news id="heavyTraffic" when="traffic" above="40"/>"#))
            try Self.mod("b", in: folder, Self.news(#"<pace stories="3" fnn="9"/>"#))
            let loaded = Self.load(folder)
            var pace = TickerPace()
            (pace.stories, pace.flavour, pace.fnn) = (3, 0, 9)
            #expect(loaded.ticker.pace == pace && loaded.definitions.mods == [])
            // In the place it had, with the rest as they were.
            #expect(loaded.ticker.triggers.map(\.id) == NewsTrigger.games.map(\.id))
            #expect(loaded.ticker.triggers.filter { !NewsTrigger.games.contains($0) }
                == [NewsTrigger(id: "heavyTraffic", conditions: [.init(condition: .traffic, limit: .above(40))])])
        }
    }

    @Test func thePaceSharesTheHeadlinesOut() {
        let city = SimulationParityTests.scriptedTown()
        city.census.cityPopulation = 100
        func told(flavour: Int) -> Int {
            var pace = TickerPace()
            pace.flavour = flavour
            let news = CityNewsLines(trigger: NewsTrigger(id: "a", conditions: [], rest: 1), lines: ["news"])
            var desk = NewsDesk(
                city: city, headlines: Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: [:], news: [news], pace: pace))
            var random = SeededGenerator(seed: 3)
            return (0..<100).count { _ in desk.next(for: city, mayor: "Mayor", random: &random)?.text == "news" }
        }
        #expect(told(flavour: 100) == 0 && told(flavour: 0) > told(flavour: 50) && told(flavour: 50) > 10)
    }

    // common/ holds what the game goes by, and reads back as it, so a change to one there counts.
    @Test func theGamesOwnTriggersAndPaceAreInCommon() throws {
        try Fixtures.withTemporaryFolder { folder in
            try SpecFolders.refreshBase(folder, build: "1")
            let file = folder.appendingPathComponent("ticker.xml")
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.contains(#"<news id="highTaxes" when="taxRate" above="11" rest="12"/>"#))
            let loaded = SpecFolders.loadBase(folder)
            #expect(loaded.ticker == ModTicker() && loaded.definitions == .base && loaded.problem == nil)

            var emptied = ModTicker()
            (emptied.triggers, emptied.pace.stories) = ([], 1)
            try emptied.apply(SpecFile("ticker.xml", text), folder: "common")
            #expect(emptied == ModTicker())

            try text.replacingOccurrences(of: #"stories="6""#, with: #"stories="4""#).write(to: file, atomically: true, encoding: .utf8)
            #expect(SpecFolders.loadBase(folder).ticker.pace.stories == 4)
        }
    }

    // As each was before it was data, but for heavy traffic, which one packed road was enough for.
    @Test func theGamesTriggersHoldWhenTheyDidInCode() throws {
        let before: [HeadlineOccasion: (CitySimulation) -> Bool] = [
            .highTaxes: { $0.budget.taxRate >= 12 },
            .lowTaxes: { $0.budget.taxRate <= 4 && $0.census.cityPopulation > 0 },
            .housingShortage: { $0.demand.residential > CityDemand.residentialLimit / 2 && $0.census.cityPopulation > 0 },
            .emptyHomes: { $0.demand.residential < -CityDemand.residentialLimit / 2 },
            .shopsWanted: { $0.demand.commercial > CityDemand.businessLimit / 2 && $0.census.cityPopulation > 0 },
            .jobsWanted: { $0.demand.industrial > CityDemand.businessLimit / 2 && $0.census.cityPopulation > 0 },
            .inTheRed: { $0.treasury.funds < 0 },
            .fundsLow: { (0..<1_000).contains($0.treasury.funds) },
            .fullTreasury: { $0.treasury.funds > 100_000 },
            .heavyTraffic: { $0.traffic.average > 60 },
            .unpowered: { $0.power.unpoweredBuildings > 0 && $0.census.cityPopulation > 0 },
            .nuclearPower: { $0.power.nuclearPlants > 0 },
            .fireStation: { $0.services.fireStations > 0 },
            .policeStation: { $0.services.policeStations > 0 },
            .emptyCity: { $0.census.cityPopulation == 0 },
            .likedMayor: { $0.rating.value > 25 && $0.census.cityPopulation > 0 },
            .dislikedMayor: { $0.rating.value < -25 && $0.census.cityPopulation > 0 },
            .winter: { [12, 1, 2].contains($0.date.month) },
            .summer: { [6, 7, 8].contains($0.date.month) },
        ]
        #expect(Set(before.keys.map(\.rawValue)) == Set(NewsTrigger.games.map(\.id)))
        #expect(HeadlineOccasion.found == Set(HeadlineOccasion.allCases).subtracting(before.keys))

        var seen: [HeadlineOccasion: Set<Bool>] = [:]
        func compare(_ city: CitySimulation) {
            for (occasion, held) in before {
                let (now, then) = (occasion.holds(in: city), held(city))
                #expect(now == then, "\(occasion)")
                seen[occasion, default: []].insert(then)
            }
        }
        let city = CitySimulation(map: TileMap(width: 40, height: 40, terrain: Array(repeating: .grass, count: 1600)), seed: 1, funds: 100_000)
        city.perform(.setDisasters([]))
        // The city's own count of its buildings starts from nothing every 16 steps, so it's read at the end of one.
        // The triggers count the map, which is the same all the way through.
        city.run(steps: CityCalendar.stepsPerCount - 1)
        compare(city)
        for (building, x) in [(BuildAction.nuclearPowerPlant, 5), (.fireStation, 15), (.policeStation, 25)] { city.perform(.build(BuildStroke(building, x, 5))) }
        for _ in 0..<12 {
            city.run(steps: CityCalendar.stepsPerMonth)
            compare(city)
        }
        for (population, taxRate, funds, demand, traffic) in [
            (0, 4, -1, 2000, 60), (0, 5, 0, 1001, 61), (1, 4, 999, 1000, 0), (1, 11, 1_000, 750, 60), (9, 12, 100_000, 751, 61),
            (9, 20, 100_001, 1001, 200), (9, 7, 5, -1000, 0), (9, 7, 5, -1001, 0),
        ] {
            city.census.cityPopulation = population
            city.budget.taxRate = taxRate
            city.treasury.restore(funds)
            (city.demand.residential, city.demand.commercial, city.demand.industrial) = (demand, demand, demand)
            city.traffic.average = traffic
            // In turn on each side of where the mayor is liked and disliked.
            for rating in [0, 25, 26, -25, -26] {
                city.rating.value = rating
                compare(city)
            }
        }
        for (occasion, answers) in seen { #expect(answers.count == 2, "\(occasion)") }
    }

    // Every condition has to hold, and one that was news rests.
    @Test func newsIsToldOnlyWhileItsConditionsHold() {
        let city = SimulationParityTests.scriptedTown()
        city.census.cityPopulation = 100
        let month = city.date.month
        func told(_ conditions: [NewsTrigger.Condition], rest: Int = 1) -> Int {
            let news = CityNewsLines(trigger: NewsTrigger(id: "a", conditions: conditions, rest: rest), lines: ["news"])
            var desk = NewsDesk(city: city, headlines: Headlines(flavour: ["flavour"], populationMilestone: [], newYear: [], reactive: [:], news: [news]))
            var random = SeededGenerator(seed: 3)
            return (0..<60).count { _ in desk.next(for: city, mayor: "Mayor", random: &random)?.text == "news" }
        }
        let now = NewsTrigger.Condition(condition: .month, limit: .among([month]))
        #expect(told([now]) > 15)
        #expect(told([now, .init(condition: .population, limit: .below(100))]) == 0)
        #expect(told([now, .init(condition: .population, limit: .below(101))]) > 15)
        #expect(told([now], rest: 1000) == 1)
    }

    // Counted on the map, and the same however far along the city's own count is.
    @Test func theCityIsCountedByItsBuildings() {
        let city = CitySimulation(map: TileMap(width: 40, height: 40, terrain: Array(repeating: .grass, count: 1600)), seed: 1, funds: 100_000)
        for (building, x, y) in [(BuildAction.coalPowerPlant, 5, 5), (.nuclearPowerPlant, 12, 5), (.fireStation, 20, 20), (.policeStation, 30, 20), (.policeStation, 30, 30)] {
            city.perform(.build(BuildStroke(building, x, y)))
        }
        for _ in 0..<20 {
            #expect(city.standing(on: .powerPlants) == 2 && city.standing(on: .nuclearPlants) == 1)
            #expect(city.standing(on: .fireStations) == 1 && city.standing(on: .policeStations) == 2)
            #expect(city.standing(on: .unpowered) == 3 && city.figure(for: .brownout) == 3)
            #expect(city.standing(on: .funds) == city.treasury.funds && city.standing(on: .month) == city.date.month)
            city.tick()
        }
    }

    // A petition and a topic can wait for any of a few numbers too, and a region's rules carry it.
    @Test func anyConditionCanBeOneOfAFewNumbers() throws {
        let changed = try CityDefinitions.base.applying([SpecFile("a.xml", #"""
            <definitions version="1">
              <ordinance id="salesTax"><petition when="month" is="6 7"/></ordinance>
              <topic id="traffic" when="nuclearPlants" is="1"/>
            </definitions>
            """#)])
        #expect(changed.ordinance("salesTax")?.petition?.limit == .among([6, 7]))
        #expect(changed.advisorTopics.first { $0.id == "traffic" }?.condition == .nuclearPlants)
        #expect(try CityDefinitions(rules: changed.rules { _ in nil }, art: URL(fileURLWithPath: "/")) == changed)
    }
}
