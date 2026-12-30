import CityLimitsContent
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
        let text = GameText(directory: CSTDirectory(tables: [21: table, 32: table]))
        #expect(text.lines(LoadingText.loading) == ["Waking up", "100% ready", "%s"])
        #expect(text.lines(HeadlineText.newYear) == [])
        #expect(text.ticker().headlines.flavour == ["{city} Wins"])
        #expect(text.problems.contains("Text table 32, loading: 1 placeholders, where the game fills 0"))
        #expect(text.problems.contains("Text table 21 has no homesByWoods"))
        #expect(text.ticker().problems.contains("The news 'winter' has no lines, so it's never told"))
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

    // The news is kept apart from the rest, and either can be there without the other.
    @Test func theRestOfTheTextIsThereWithoutTheNews() {
        let text = GameText(folder: GameContent.bundled.text, and: URL(fileURLWithPath: "/nowhere/at/all"))
        #expect(!text.isMissing && text.string(AlertText.notSavedTitle) == GameText.english.string(AlertText.notSavedTitle))
        #expect(text.problems.first?.hasPrefix("The game's text couldn't be read from /nowhere/at/all") == true)
        // A disaster is still told of, in plainer words.
        #expect(text.ticker(with: .blank).string(.fireReported) == "Fire Reported" && text.ticker(with: .blank).headlines.flavour.isEmpty)
    }

    @Test func aMissingFolderIsReportedOnce() {
        let text = GameText(folder: URL(fileURLWithPath: "/nowhere/at/all"))
        #expect(text.problems.count == 1 && text.isMissing)
        #expect(text.string(AlertText.notSavedTitle) == "2.notSavedTitle")
    }

    @Test func theGamesAdvisorsIntroduceThemselves() {
        for advisor in CityDefinitions.base.advisors {
            let words = GameText.english.words(for: advisor, mayor: "Mayor Ann", city: "Senri")
            #expect(words.role != "Advisor" && words.introduction.contains("Mayor Ann") && words.introduction.contains(advisor.name))
            #expect(!words.introduction.contains("{"))
        }
    }

    @Test func theAdviceOnTheMayorsRatingIsAboutWhatsBehindIt() throws {
        for topic in RatingTopic.allCases {
            for part in ["Grievance", "Remedy"] { #expect(AdvisorText(rawValue: topic.rawValue + part) != nil, "\(topic)") }
        }
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1)
        func advice(_ id: String) throws -> String {
            let topic = try #require(CityDefinitions.base.advisorTopics.first { $0.id == id })
            return try #require(GameText.english.advice(on: topic, in: city, mayor: "Mayor Ann")).advice
        }
        // With nothing held against the mayor, and nobody there to like or mind anything.
        #expect(try advice("unpopular").contains("how things used to be") && advice("popular").contains("how things are going"))
        // The oldest of the ordinances residents ask for, turned down.
        #expect(city.perform(.declinePetition("salesTax")) == .done)
        #expect(try advice("unpopular").contains("the petitions we've turned down"))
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
        #expect(GameText.english.advice(on: AdvisorTopic(id: "finance", advisor: "finance", condition: .crime), in: city, mayor: "") == nil)
    }

    @Test func everyPetitionerHasAPleaOfTheirOwn() throws {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        for petitioner in city.definitions.petitioners {
            // One with no issue brings deals, tested below.
            guard let issue = petitioner.issue else { continue }
            let ordinance = OrdinanceSpec(id: "naps", name: "Afternoon naps", money: 0, effects: [:], petition: PetitionSpec(condition: issue))
            let told = GameText.english.words(for: .ordinance(ordinance), in: city, mayor: "Mayor Ann")
            #expect(told.petitioner == petitioner.name && told.wanted == "Afternoon Naps")
            #expect(told.plea.contains("Mayor Ann") && told.plea.contains("Afternoon Naps"))
            #expect(!told.plea.contains("{") && !told.plea.hasPrefix("We've talked it over") && told.group?.contains("{") == false)
            #expect(GameText.english.yearlyMoney(of: .ordinance(ordinance), in: city) == nil)
        }
        let nobodys = OrdinanceSpec(id: "naps", name: "Naps", money: 0, effects: [:], petition: PetitionSpec(condition: .population, limit: .above(1)))
        let residents = GameText.english.words(for: .ordinance(nobodys), in: city, mayor: "Mayor")
        #expect(residents.petitioner == "The Residents" && residents.group == nil && residents.wanted == "Naps" && residents.plea.contains("We'd like Naps."))
        city.census.cityPopulation = 4000
        let tax = try #require(city.definitions.ordinance("salesTax"))
        #expect(GameText.english.yearlyMoney(of: .ordinance(tax), in: city) == "$24 a year")
    }

    @Test func everyPetitionerAnswersTheMayorInTheirOwnWords() throws {
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1)
        let warehouse = try #require(city.definitions.building("tpaw-warehouse"))
        var petitions = city.definitions.petitioners.compactMap(\.issue).map { issue in
            Petition.ordinance(OrdinanceSpec(id: "naps", name: "Naps", money: 0, effects: [:], petition: PetitionSpec(condition: issue)))
        }
        petitions.append(.deal(warehouse, try #require(warehouse.deal)))
        petitions.append(.ordinance(OrdinanceSpec(id: "naps", name: "Naps", money: 0, effects: [:], petition: PetitionSpec(condition: .population, limit: .above(1)))))
        let said = petitions.flatMap { petition in [true, false].map { GameText.english.reply(to: petition, agreed: $0, in: city, mayor: "Mayor Ann") } }
        #expect(said.count == 20 && Set(said).count == 20)
        for words in said { #expect(words.contains("Mayor Ann") && !words.contains("{"), "\(words)") }

        let modded = CitySimulation(
            map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1,
            definitions: try CityDefinitions.base.applying([SpecFile("a.xml", #"<definitions version="1"><petitioner id="otis"><thanks>{ordinance}!</thanks></petitioner></definitions>"#)]))
        #expect(GameText.english.reply(to: petitions[0], agreed: true, in: modded, mayor: "") == "Naps!")
        #expect(GameText.english.reply(to: petitions[0], agreed: false, in: modded, mayor: "Mayor Ann") == said[1])
    }

    private static func opinion(_ advisor: AdvisorSpec, _ ordinance: OrdinanceSpec, people: Int = 4000) -> String {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        city.census.cityPopulation = people
        return GameText.english.opinion(of: advisor, on: .ordinance(ordinance), in: city, mayor: "Mayor Ann")
    }

    @Test func eachOfTheGamesAdvisorsHasAViewOfEachOfItsOrdinances() {
        let base = CityDefinitions.base
        let all = base.advisors.flatMap { advisor in base.ordinances.map { Self.opinion(advisor, $0) } }
        #expect(all.count == 30 && Set(all).count == 30)
        for said in all { #expect(!said.contains { "{}".contains($0) } && said.count <= 400 && !said.contains("no strong view"), "\(said)") }
        #expect(all[0].contains("$24 a year"))
    }

    /// Whoever looks after the issue is asked, and anyone else only with a stake in it.
    @Test func onlyThoseWithAStakeAreAskedAboutAPetition() throws {
        func asked(_ petition: Petition, losing: Bool = false, _ change: (inout CityDefinitions) -> Void = { _ in }) -> [String] {
            var definitions = CityDefinitions.base
            change(&definitions)
            let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1, definitions: definitions)
            city.census.cityPopulation = 4000
            city.demand.taxablePopulation = losing ? 0 : 4000
            city.maps.landValueAverage = 120
            return GameText.advisorsToAsk(about: petition, in: city).map { definitions.advisors[$0].id }
        }
        func games(_ id: String) throws -> Petition { .ordinance(try #require(CityDefinitions.base.ordinance(id))) }
        #expect(try asked(games("smokeDetectors")) == ["transport"])
        #expect(try asked(games("parkingFines")) == ["finance", "transport"])
        #expect(try asked(games("salesTax")) == ["finance", "transport"])
        #expect(try asked(games("legalizedGambling")) == ["finance", "planning"])
        #expect(try asked(games("neighbourhoodWatch")) == ["planning"])
        #expect(try asked(games("tourismPromotion")) == ["transport"])
        #expect(try asked(.taxCut(#require(TaxCut(from: 9, spec: PetitionSpec(condition: .taxRate))))) == ["finance", "transport"])
        #expect(try asked(games("energyConservation")) == ["finance"])
        #expect(try asked(games("smokeDetectors"), losing: true) == ["transport", "finance"])
        let warehouse = try #require(CityDefinitions.base.building("tpaw-warehouse")), deal = try #require(warehouse.deal)
        #expect(asked(.deal(warehouse, deal)) == ["finance", "planning"])
        // A mod's words on it, or on any, are there to be heard, and one with neither isn't asked.
        for (ordinance, heard) in [("smokeDetectors", true), (nil, true), ("salesTax", false)] as [(String?, Bool)] {
            let all = try asked(games("smokeDetectors")) { $0.advisors.append(AdvisorSpec(id: "moss", name: "Moss", opinions: [.init(ordinance: ordinance, words: "No.")])) }
            #expect(all == (heard ? ["transport", "moss"] : ["transport"]))
        }
        #expect(try asked(games("salesTax")) { $0.advisors = [] } == [])
        // And one a mod gives a department is asked as the game's are, and has its words.
        let moss = AdvisorSpec(id: "moss", name: "Moss", departments: [.utilities]), watch = try #require(CityDefinitions.base.ordinance("energyConservation"))
        #expect(try asked(games("energyConservation")) { definitions in
            definitions.advisors[0].departments = [.finance]
            definitions.advisors.append(moss)
        } == ["finance", "moss"])
        #expect(Self.opinion(moss, watch).contains("gets more out of those we have"))
        #expect(Self.opinion(AdvisorSpec(id: "moss", name: "Moss", departments: [.health]), watch).contains("no strong view"))
    }

    @Test func advisorsHaveSomethingToSayInPassing() {
        for advisor in CityDefinitions.base.advisors {
            let said = GameText.english.asides(of: advisor, mayor: "Mayor Ann", city: "Senri")
            #expect(!said.isEmpty && said.allSatisfy { !$0.contains("{") })
        }
        let games = GameText.english.asides(of: CityDefinitions.base.advisors[0], mayor: "", city: "").count
        // A mod's joins the game's, or takes the place of one.
        var finance = CityDefinitions.base.advisors[0]
        finance.asides = [.init(id: "gazebo", words: "What gazebo, {mayor}?"), .init(id: "snail", words: "{name} of {city}")]
        let said = GameText.english.asides(of: finance, mayor: "Mayor Ann", city: "Senri")
        #expect(said.count == games + 1 && said.suffix(2) == ["What gazebo, Mayor Ann?", "\(finance.name) of Senri"])
        #expect(GameText.english.asides(of: AdvisorSpec(id: "moss", name: "Moss"), mayor: "", city: "").isEmpty)
    }

    /// Before a loan, the advice goes by the city's figures and every one of them is filled in.
    @Test func aLoanIsWarnedAgainstInTheCitysFigures() throws {
        let lender = try #require(CityDefinitions.base.lender("acorn"))
        func said(funds: Int, change: (CitySimulation) -> Void = { _ in }) -> (headline: String, advice: String) {
            let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1, funds: funds)
            change(city)
            return GameText.english.words(onBorrowingFrom: lender, in: city, mayor: "Mayor Ann")
        }
        let rich = said(funds: 25_000)
        #expect(rich.headline == "Borrow $1,000 From Acorn Savings" && rich.advice.contains("$25,000") && rich.advice.contains("a bill for $200"))
        #expect(rich.advice.contains("wants $1,200 back, $120 a year, starting at the end of 1900"))
        let waits = said(funds: 0) { city in
            city.demand.taxablePopulation = 100
            city.maps.landValueAverage = 120
        }
        #expect(waits.advice.contains("clears $980 a year") && waits.advice.contains("by 1902"))
        let raises = said(funds: 0) { city in
            city.demand.taxablePopulation = 10
            city.maps.landValueAverage = 120
        }
        #expect(raises.advice.contains("brings in $14 a year"))
        let cuts = said(funds: 0) { city in
            city.census.cityPopulation = 4000
            city.perform(.setOrdinance("neighbourhoodWatch", enacted: true))
        }
        #expect(cuts.advice.contains("cost $20 a year"))
        let needs = said(funds: 0)
        #expect(needs.advice.contains("easier way"))
        for words in [rich, waits, raises, cuts, needs] { #expect(!(words.headline + words.advice).contains { "{}".contains($0) }) }
    }

    @Test func aShortYearsAdviceSaysWhatIsMissing() throws {
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1, funds: 1000)
        city.perform(.borrow("hoard"))
        city.treasury.settle(-5900)
        let topic = try #require(city.definitions.advisorTopics.first { $0.id == "loan" })
        let said = try #require(GameText.english.advice(on: topic, in: city, mayor: "Mayor Ann"))
        #expect(said.advice.contains("We owe $600 on our loans") && said.advice.contains("$500 short"))
    }

    /// An advisor's words on one of the game's could be wrong of it once a mod changes what it does.
    @Test func anOrdinanceIsJudgedByWhatItDoes() throws {
        let base = CityDefinitions.base
        let (finance, planning, transport) = (base.advisors[0], base.advisors[1], base.advisors[2])
        var tax = try #require(base.ordinance("salesTax"))
        tax.name = "Shop tax"
        #expect(Self.opinion(finance, tax).contains("Small change adds up"))
        tax.money = -6
        #expect(Self.opinion(finance, tax).contains("costs $24 a year, every year"))
        func naps(_ money: Int, _ effects: [OrdinanceEffect: Int]) -> OrdinanceSpec { OrdinanceSpec(id: "naps", name: "Naps", money: money, effects: effects) }
        #expect(Self.opinion(finance, naps(3, [:])).contains("brings in $12 a year") && Self.opinion(finance, naps(0, [:])).contains("costs nothing"))
        #expect(Self.opinion(planning, naps(0, [.crime: -5, .powerCapacity: 5])).contains("all of it is"))
        #expect(Self.opinion(planning, naps(0, [.crime: 5, .powerCapacity: -5])).contains("I can't support that"))
        #expect(Self.opinion(planning, naps(0, [.crime: 5, .powerCapacity: 5])).contains("yours to decide"))
        #expect(Self.opinion(planning, naps(0, [.crime: 0])).contains("I've no view"))
        #expect(Self.opinion(transport, naps(0, [.traffic: -5])).contains("I'm for it") && Self.opinion(transport, naps(0, [.traffic: 5])).contains("I'd turn it down"))
        for (effects, words) in [
            ([.fires: -5], "Fewer fires"), ([.fires: 5], "More fires"), ([.commercialDemand: 5], "more of them will want"), ([.residentialDemand: -5], "fewer of them will want"),
            ([.residentialDemand: 5, .commercialDemand: -5], "sit this one out"), ([.crime: -5], "sit this one out"),
        ] as [([OrdinanceEffect: Int], String)] {
            #expect(Self.opinion(transport, naps(0, effects)).contains(words), "\(words)")
        }
    }

    @Test func aTaxCutIsAskedForAndJudgedInWords() throws {
        func petition(_ rate: Int) throws -> (city: CitySimulation, petition: Petition) {
            let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1)
            city.census.cityPopulation = 4000
            city.perform(.setTaxRate(rate))
            return (city, try #require(city.mostWanted))
        }
        let (fair, high) = (try petition(12), try petition(13))
        let told = GameText.english.words(for: fair.petition, in: fair.city, mayor: "Mayor Ann")
        #expect(told.petitioner == "Doris Goose" && told.wanted == "A Tax Cut To 10%" && told.plea.contains("We want A Tax Cut To 10%."))
        let said = [fair, high].flatMap { each in
            CityDefinitions.base.advisors.map { GameText.english.opinion(of: $0, on: each.petition, in: each.city, mayor: "Mayor Ann") }
        }
        #expect(said[0].contains("live with 12%. I'd keep the rate") && said[3].contains("13% keeps them away") && said[3].contains("I'd make it"))
        #expect(said.allSatisfy { !$0.contains("{") && !$0.contains("no strong view") } && Set(said).count == 4)
        var moss = AdvisorSpec(id: "moss", name: "Moss")
        moss.opinions = [.init(ordinance: "taxCut", words: "From {taxRate}%.")]
        #expect(GameText.english.opinion(of: moss, on: fair.petition, in: fair.city, mayor: "") == "From 12%.")
        guard case .taxCut(let cut) = fair.petition else { Issue.record("not a tax cut"); return }
        #expect(GameText.english.taxes(of: cut) == "12% to 10%")
    }

    @Test func aDealIsOfferedAndJudgedInWords() throws {
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1)
        var warehouse = try #require(city.definitions.building("tpaw-warehouse"))
        let deal = try #require(warehouse.deal)
        func offered() -> Petition { .deal(warehouse, deal) }
        let told = GameText.english.words(for: offered(), in: city, mayor: "Mayor Ann")
        #expect(told.petitioner == "Draxon Tigerpaw" && told.group == "CEO, TPaw" && told.wanted == "TPaw Warehouse")
        #expect(told.plea.contains("Mayor Ann") && told.plea.contains("$250 a year") && !told.plea.contains("{") && told.plea.count <= 400)
        #expect(GameText.english.yearlyMoney(of: offered(), in: city) == "$250 a year")
        #expect(GameText.english.nearby(warehouse) == "crime +40, pollution +40")
        func opinions() -> [String] { CityDefinitions.base.advisors.map { GameText.english.opinion(of: $0, on: offered(), in: city, mayor: "Mayor Ann") } }
        let said = opinions()
        #expect(said.allSatisfy { !$0.contains("{") && !$0.contains("no strong view") && $0.count <= 400 } && Set(said).count == 3)
        #expect(said[0].contains("$250 a year") && said[0].contains("$500"))
        // Changed by a mod, it's judged by what it does.
        warehouse.money = -20
        warehouse.influences = [InfluenceSpec(effect: .crime, strength: -10, reach: 1)]
        let changed = opinions()
        #expect(changed[0].contains("costs $20 a year") && changed[1].contains("all of it is") && changed[2].contains("sit this one out"))
        var moss = AdvisorSpec(id: "moss", name: "Moss")
        moss.opinions = [.init(ordinance: "deal-tpaw-warehouse", words: "{fee} to leave.")]
        #expect(GameText.english.opinion(of: moss, on: offered(), in: city, mayor: "") == "$500 to leave.")
    }

    @Test func aModsOpinionsComeBeforeTheGames() throws {
        let tax = try #require(CityDefinitions.base.ordinance("salesTax")), watch = try #require(CityDefinitions.base.ordinance("neighbourhoodWatch"))
        let naps = OrdinanceSpec(id: "naps", name: "Naps", money: 0, effects: [:])
        var finance = AdvisorSpec(id: "finance", name: "Kit")
        finance.opinions = [.init(ordinance: nil, words: "Any {ordinance}."), .init(ordinance: "salesTax", words: "{name}, {mayor}: {money} {nonsense}")]
        #expect(Self.opinion(finance, tax) == "Kit, Mayor Ann: $24 {nonsense}")
        #expect(Self.opinion(finance, watch).contains("covers one district") && Self.opinion(finance, naps) == "Any Naps.")
        #expect(Self.opinion(AdvisorSpec(id: "moss", name: "Moss"), tax) == "I've no strong view on Sales Tax, Mayor Ann.")
    }

    @Test func aModsWordsComeBeforeTheGamesAndTellTheCitysFigures() throws {
        let map = TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144))
        let city = CitySimulation(map: map, seed: 1)
        city.perform(.setTaxRate(15))
        let words = AdvisorTopic.Words(headline: "{city} At {figure}%", advice: "{taxRate}% of {population}, {mayor}. {budgetTrouble} {nonsense}")
        let topic = AdvisorTopic(id: "taxes", advisor: "finance", condition: .taxRate, words: words)
        let said = try #require(GameText.english.advice(on: topic, in: city, mayor: "Mayor Ann"))
        #expect(said.headline == "\(city.name) At 15%" && said.advice == "15% of 0, Mayor Ann. {budgetTrouble} {nonsense}")
        let moss = AdvisorSpec(id: "finance", name: "Moss", role: "Gardener", introduction: "{name} of {city}")
        #expect(GameText.english.words(for: moss, mayor: "", city: "Senri") == ("Gardener", "Moss of Senri"))
    }

    @Test func aModsAdvisorIsIntroducedAndARenamedOneKeepsTheirWords() {
        let moss = GameText.english.words(for: AdvisorSpec(id: "moss", name: "Moss"), mayor: "Mayor", city: "Senri")
        #expect(moss.role == "Advisor" && moss.introduction == "Moss advises the mayor of Senri.")
        // An id that would make the name of a line that isn't an advisor's own.
        #expect(GameText.english.words(for: AdvisorSpec(id: "title", name: "A"), mayor: "", city: "").role == "Advisor")
        let finance = GameText.english.words(for: AdvisorSpec(id: "finance", name: "Someone Else"), mayor: "Mayor", city: "Senri")
        #expect(finance.role == "Financial Advisor" && finance.introduction.contains("Someone Else"))
    }

    @Test func aNameThatLooksLikeAPlaceholderIsOnlyAName() {
        let filled = GameText.filling("{name} of {city}, {what} {", ["{name}": "{city}", "{city}": "{name}"])
        #expect(filled == "{city} of {name}, {what} {")
    }

    @Test func aPercentSignIsNotAPlaceholder() {
        #expect(GameText.placeholders(in: "100%% of 5% in %s, %d, and %.3d") == 3)
        #expect(GameText.placeholders(in: "Plain") == 0)
    }

    @Test func whatAnUnlockTakesIsSaidWithHowTheCityStands() throws {
        let unlock = """
            <definitions version="1"><facility id="airport"><unlock when="population" above="4999" months="12"><and when="taxRate" below="8"/>
            <and when="funds" above="-500"/><and when="brownout"/><and when="month" is="1 2"/></unlock></facility></definitions>
            """
        let definitions = try CityDefinitions.base.applying([SpecFile("unlock.xml", unlock)])
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1, definitions: definitions)
        let progress = try #require(city.unlockProgress(of: "Airport"))
        #expect(GameText.english.words(for: progress.spec, in: definitions) == [
            "5,000 people or more", "Taxes below 8%", "City funds above -$500", "Not enough power", "The month at 1, 2", "For 12 months in a row",
        ])
        #expect(GameText.english.standing(progress) == ["0 so far", "7% now", "$\(NewsDesk.grouped(city.treasury.funds)) now", "", "1 now", "0 so far"])
        #expect(GameText.english.list(["A"]) == "A" && GameText.english.list(["A", "B"]) == "A And B" && GameText.english.list(["A", "B", "C"]) == "A And 2 More")
    }
}
