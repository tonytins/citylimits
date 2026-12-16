import Foundation
import Hudini
import SwiftCST
import Testing

#if canImport(FoundationXML)
import FoundationXML
#endif

@testable import CityLimitsText

struct GameTextTests {
    private static let resources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/CityLimits/Resources")
    private static let english = resources.appendingPathComponent("Text/english.dir")

    private func text(_ alerts: String) -> GameText { GameText(directory: CSTDirectory(tables: [2: CSTTable(alerts)])) }

    @Test func theGamesTablesHoldEveryKeyWithItsPlaceholders() {
        #expect(GameText(folder: Self.english).problems == [])
    }

    @Test func theDocumentsAskOnlyForTextTheTablesHold() throws {
        let text = GameText(folder: Self.english)
        let documents = try FileManager.default.contentsOfDirectory(
            at: Self.resources.appendingPathComponent("Interface"), includingPropertiesForKeys: nil)
        var asked = 0
        for document in documents where document.pathExtension == "uix" {
            let reader = StringReader()
            let parser = try #require(XMLParser(contentsOf: document))
            parser.delegate = reader
            #expect(parser.parse())
            for (table, index) in reader.strings {
                asked += 1
                let found = Int(index).flatMap { text.string(table: table, index: $0) }
                #expect(found != nil, "\(document.lastPathComponent) asks for table \(table), \(index)")
            }
        }
        #expect(asked > 0)
    }

    // Every window is read with the appearance, so a mistake in it leaves them all out of the game.
    @Test func theAppearanceReadsAndSoDoesEveryWindowWithIt() throws {
        let interface = Self.resources.appendingPathComponent("Interface")
        let appearance = try Appearance(contentsOf: interface.appendingPathComponent("appearance.xml"))
        #expect(appearance.ignoredAttributes.isEmpty)
        #expect(!appearance.fonts.isEmpty)
        for font in appearance.fonts.values {
            #expect(FileManager.default.fileExists(atPath: interface.appendingPathComponent(font.path).path), "\(font.path) is missing")
        }

        let documents = try FileManager.default.contentsOfDirectory(at: interface, includingPropertiesForKeys: nil)
        for document in documents where document.pathExtension == "uix" {
            #expect(throws: Never.self, "\(document.lastPathComponent)") {
                _ = try UIScript(contentsOf: document, appearance: appearance)
            }
        }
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

// The text a document's `<String>` elements ask for.
private final class StringReader: NSObject, XMLParserDelegate {
    var strings: [(table: String, index: String)] = []

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        if name == "String" { strings.append((attributes["table"] ?? "", attributes["index"] ?? "")) }
    }
}
