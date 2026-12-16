import Foundation
import SwiftCST
import Testing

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

    @Test func aPercentSignIsNotAPlaceholder() {
        #expect(GameText.placeholders(in: "100%% of 5% in %s, %d, and %.3d") == 3)
        #expect(GameText.placeholders(in: "Plain") == 0)
    }
}
