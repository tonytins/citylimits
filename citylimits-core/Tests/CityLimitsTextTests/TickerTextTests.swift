import Testing

@testable import CityLimitsCore
@testable import CityLimitsText

struct TickerTextTests {
    // The core names the sets a mod can add to, and the tables hold them.
    @Test func theCoreKnowsEverySetOfTheTickers() {
        let ofTheLoadingScreen: Set = [HeadlineText.loading.rawValue, HeadlineText.tow.rawValue]
        #expect(Headlines.setNames == Set(HeadlineText.allCases.map(\.rawValue) + HeadlineOccasion.allCases.map(\.rawValue)).subtracting(ofTheLoadingScreen))
        #expect(RegionHeadlines.setNames == Set(RegionNewsText.allCases.map(\.rawValue)))
    }

    @Test func aModsLinesJoinTheGames() {
        let own = GameText.english.ticker()
        var mods = ModTicker()
        mods.headlines = ["flavour": ["Lighthouse Lost"], "winter": ["Snow"]]
        mods.stories = ["accordions": ["More"], "lighthouse": ["One", "Two"]]
        mods.storyNames = ["accordions", "lighthouse"]
        mods.fnn = ["founded": ["New!"]]
        mods.messages = [.highTaxes: "Ouch"]
        let ticker = GameText.english.ticker(with: mods)
        #expect(own.headlines.flavour.count > 50 && own.headlines.stories.count == StoryText.allCases.count && own.problems.isEmpty)
        #expect(ticker.headlines.flavour == own.headlines.flavour + ["Lighthouse Lost"])
        #expect(ticker.headlines.news.first { $0.trigger.id == "winter" }?.lines == GameText.english.lines(HeadlineOccasion.winter) + ["Snow"])
        #expect(ticker.headlines.stories[3] == GameText.english.lines(StoryText.accordions) + ["More"])
        #expect(ticker.headlines.stories.last == ["One", "Two"] && ticker.headlines.stories.count == StoryText.allCases.count + 1)
        #expect(ticker.regionHeadlines.founded == own.regionHeadlines.founded + ["New!"])
        #expect(ticker.string(.highTaxes) == "Ouch" && ticker.string(.blackouts) == GameText.english.string(CityMessage.blackouts))
    }

    @Test func everySetOfTheGamesHasAWayToBeTold() {
        let headlines = GameText.english.ticker().headlines
        let told = headlines.reactive.keys.map(\.rawValue) + headlines.news.map(\.trigger.id)
        #expect(told.sorted() == HeadlineOccasion.allCases.map(\.rawValue).sorted())
        #expect(headlines.reactive.values.allSatisfy { !$0.isEmpty } && headlines.news.allSatisfy { !$0.lines.isEmpty })
    }

    @Test func aModsNewsKeepsItsLinesWhateverIsSilenced() {
        var mods = ModTicker()
        mods.triggers += [NewsTrigger(id: "coldSnap", conditions: []), NewsTrigger(id: "mute", conditions: [])]
        mods.headlines = ["coldSnap": ["Brr"]]
        mods.silentHeadlines.names = ["all"]
        let ticker = GameText.english.ticker(with: mods)
        #expect(ticker.headlines.news.suffix(2).map(\.lines) == [["Brr"], []] && ticker.headlines.news.dropLast(2).allSatisfy(\.lines.isEmpty))
        #expect(ticker.problems == ["A mod's news 'mute' has no lines, so it's never told"])
    }

    @Test func silencingTakesTheGamesLinesAndNotAMods() {
        var mods = ModTicker()
        mods.headlines = ["winter": ["Snow"]]
        mods.stories = ["ishard": ["Another Hero"]]
        mods.storyNames = ["ishard"]
        mods.silentHeadlines.names = ["all"]
        mods.silentStories.names = ["all", "lighthouse"]
        mods.silentFNN.names = ["flavour"]
        let ticker = GameText.english.ticker(with: mods)
        #expect(ticker.headlines.flavour.isEmpty && ticker.headlines.tips.isEmpty && ticker.headlines.newYear.isEmpty)
        #expect(ticker.headlines.stories == [["Another Hero"]])
        // The hints of disasters stay, as the city's messages do.
        let told = ticker.headlines.reactive.filter { !$0.value.isEmpty }
        let hints = Disaster.allCases.map(HeadlineOccasion.signs)
        #expect(Set(told.keys) == Set(hints))
        #expect(ticker.headlines.news.filter { !$0.lines.isEmpty }.map(\.lines) == [["Snow"]])
        #expect(hints.allSatisfy { told[$0] == GameText.english.lines($0) })
        #expect(ticker.regionHeadlines.flavour.isEmpty && !ticker.regionHeadlines.rivals.isEmpty)
        // The city still says what's wrong.
        #expect(ticker.string(.blackouts) == GameText.english.string(CityMessage.blackouts))
        #expect(ticker.problems == ["A mod silences the story 'lighthouse', which the game doesn't tell"])
    }
}
