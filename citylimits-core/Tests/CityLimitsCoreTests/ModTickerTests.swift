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
            #expect(loaded.definitions == .base && loaded.ticker.isEmpty)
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
}
