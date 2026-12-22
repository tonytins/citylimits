import Foundation
import SwiftCST
import Testing

@testable import CityLimitsCore
@testable import CityLimitsText

struct GameTextTests {
    private func text(_ alerts: String) -> GameText { GameText(directory: CSTDirectory(tables: [2: CSTTable(alerts)])) }

    @Test func theGamesTablesHoldEveryKeyWithItsPlaceholders() {
        #expect(GameText.english.problems == [])
    }

    @Test func textIsFoundByNameAndByNumber() {
        let text = text("1.notSavedTitle ^Not saved^")
        #expect(text.string(AlertText.notSavedTitle) == "Not saved")
        #expect(text.string(table: "2", index: 1) == "Not saved")
    }

    @Test func variablesFillPlaceholdersInOrderAndOnlyOnce() {
        let text = text("1.saved ^%s to %s, 100%%^")
        // A city's name may hold a placeholder of its own, which is only its name.
        #expect(text.string(AlertText.saved, "%s", 7) == "%s to 7, 100%")
    }

    @Test func theWrongNumberOfVariablesShowsInPlaceOfTheText() {
        let text = text("1.saved ^Saved %s to %s^")
        #expect(text.string(AlertText.saved, "Senri") == "2.saved takes 2, given 1")
        #expect(text.string(AlertText.saved, "Senri", "a", "b") == "2.saved takes 2, given 3")
    }

    @Test func aSetIsEveryLineWithItsName() {
        let table = CSTTable("1.loading ^Waking up^\n2.flavour ^{city} Wins^\n3.loading ^100%% ready^\n4.loading ^%s^")
        let text = GameText(directory: CSTDirectory(tables: [21: table]))
        #expect(text.lines(HeadlineText.loading) == ["Waking up", "100% ready", "%s"])
        #expect(text.lines(HeadlineText.newYear) == [])
        #expect(text.headlines.flavour == ["{city} Wins"])
        #expect(text.problems.contains("Text table 21, loading: 1 placeholders, where the game fills 0"))
        #expect(text.problems.contains("Text table 21 has no winter"))
    }

    @Test func missingTextShowsItsNameAndIsReported() {
        let text = text("1.notSavedTitle ^Not saved^")
        #expect(text.string(AlertText.notSavedDuringDisaster) == "2.notSavedDuringDisaster")
        #expect(text.string(table: "2", index: 9) == nil)
        #expect(text.string(table: "alerts", index: 1) == nil)
        #expect(text.problems.contains("Text table 2 has no notSavedDuringDisaster"))
        #expect(text.problems.contains("Text table 3 is missing"))
    }

    @Test func malformedTablesAreReportedAndTheRestIsKept() {
        let text = text("1.autosaved ^Saved %s of %s^\n1.again ^Twice^\n2.unsaved ^never closed")
        #expect(text.string(AlertText.autosaved, "Senri") == "Saved Senri of %s")
        #expect(Set(text.problems).isSuperset(of: [
            "Text table 2, line 2: 1 is there already, so this one is left out",
            "Text table 2, line 3: the text has no closing ^, so it's left out",
            "Text table 2, autosaved: 2 placeholders, where the game fills 1",
            "Text table 2 has no unsaved",
        ]))
    }

    @Test(arguments: [nil, URL(fileURLWithPath: "/nowhere/at/all")])
    func aMissingFolderIsReportedOnce(folder: URL?) {
        let text = GameText(folder: folder)
        #expect(text.problems.count == 1)
        #expect(text.string(AlertText.notSavedTitle) == "2.notSavedTitle")
    }

    @Test func theGamesAdvisorsIntroduceThemselves() {
        for advisor in CityDefinitions.base.advisors {
            let words = GameText.english.words(for: advisor, mayor: "Mayor Ann", city: "Senri")
            #expect(words.role != "Advisor" && words.introduction.contains("Mayor Ann") && words.introduction.contains(advisor.name))
            #expect(!words.introduction.contains("{"))
        }
    }

    @Test func everyTopicOfTheGamesHasAHeadlineAndAdvice() throws {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        city.perform(.setTaxRate(15))
        for topic in CityDefinitions.base.advisorTopics {
            let words = try #require(GameText.english.advice(on: topic, in: city, mayor: "Mayor Ann"), "\(topic.id)")
            #expect(!words.headline.isEmpty && !words.advice.isEmpty, "\(topic.id)")
            #expect(!(words.headline + words.advice).contains { "{}".contains($0) }, "\(topic.id)")
        }
        let taxes = try #require(CityDefinitions.base.advisorTopics.first { $0.id == "taxes" })
        #expect(GameText.english.advice(on: taxes, in: city, mayor: "")?.advice.contains("15%") == true)
        // One with no words of its own isn't given an advisor's.
        #expect(GameText.english.advice(on: AdvisorTopic(id: "kit", advisor: "kit", condition: .crime), in: city, mayor: "") == nil)
        #expect(GameText.english.asksToBeHeard(AdvisorSpec(id: "kit", name: "{headline}"), "Taxes") == "{headline}: Taxes")
    }

    @Test func everyPetitionerHasAPleaOfTheirOwn() throws {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        for petitioner in city.definitions.petitioners {
            let ordinance = OrdinanceSpec(id: "naps", name: "Afternoon naps", money: 0, effects: [:], petition: PetitionSpec(condition: petitioner.issue))
            let told = GameText.english.petition(for: ordinance, in: city, mayor: "Mayor Ann")
            #expect(told.petitioner == petitioner.name && told.ordinance == "Afternoon Naps")
            #expect(told.plea.contains("Mayor Ann") && told.plea.contains("Afternoon Naps") && told.plea.contains(petitioner.name))
            #expect(!told.plea.contains("{") && !told.plea.hasPrefix("We'd like"))
            #expect(GameText.english.yearlyMoney(of: ordinance, in: city) == nil)
        }
        let nobodys = OrdinanceSpec(id: "naps", name: "Naps", money: 0, effects: [:], petition: PetitionSpec(condition: .population, limit: .above(1)))
        #expect(GameText.english.petition(for: nobodys, in: city, mayor: "Mayor") == ("The Residents", "Naps", "We'd like Naps in \(city.name), Mayor."))
        city.census.cityPopulation = 4000
        let tax = try #require(city.definitions.ordinance("salesTax"))
        #expect(GameText.english.yearlyMoney(of: tax, in: city) == "Earns $24 a year")
    }

    @Test func aModsWordsComeBeforeTheGamesAndTellTheCitysFigures() throws {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        city.perform(.setTaxRate(15))
        let words = AdvisorTopic.Words(headline: "{city} At {figure}%", advice: "{taxRate}% of {population}, {mayor}. {budgetTrouble} {nonsense}")
        let topic = AdvisorTopic(id: "taxes", advisor: "kit", condition: .taxRate, words: words)
        let said = try #require(GameText.english.advice(on: topic, in: city, mayor: "Mayor Ann"))
        #expect(said.headline == "\(city.name) At 15%" && said.advice == "15% of 0, Mayor Ann. {budgetTrouble} {nonsense}")
        let moss = AdvisorSpec(id: "kit", name: "Moss", role: "Gardener", introduction: "{name} of {city}")
        #expect(GameText.english.words(for: moss, mayor: "", city: "Senri") == ("Gardener", "Moss of Senri"))
    }

    @Test func aModsAdvisorIsIntroducedAndARenamedOneKeepsTheirWords() {
        let moss = GameText.english.words(for: AdvisorSpec(id: "moss", name: "Moss"), mayor: "Mayor", city: "Senri")
        #expect(moss.role == "Advisor" && moss.introduction == "Moss advises the mayor of Senri.")
        // An id that would make the name of a line that isn't an advisor's own.
        #expect(GameText.english.words(for: AdvisorSpec(id: "title", name: "A"), mayor: "", city: "").role == "Advisor")
        let kit = GameText.english.words(for: AdvisorSpec(id: "kit", name: "Someone Else"), mayor: "Mayor", city: "Senri")
        #expect(kit.role == "Financial Advisor" && kit.introduction.contains("Someone Else"))
    }

    @Test func aNameThatLooksLikeAPlaceholderIsOnlyAName() {
        let filled = GameText.filling("{name} of {city}, {what} {", ["{name}": "{city}", "{city}": "{name}"])
        #expect(filled == "{city} of {name}, {what} {")
    }

    @Test func aPercentSignIsNotAPlaceholder() {
        #expect(GameText.placeholders(in: "100%% of 5% in %s, %d, and %.3d") == 3)
        #expect(GameText.placeholders(in: "Plain") == 0)
    }
}
