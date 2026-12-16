import Foundation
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

    @Test func textIsFoundByNameAndByNumber() {
        let text = text("1.notSavedTitle ^Not saved^")
        #expect(text.string(AlertText.notSavedTitle) == "Not saved")
        #expect(text.string(table: "2", index: 1) == "Not saved")
    }

    @Test func variablesFillPlaceholdersInOrderAndOnlyOnce() {
        let text = text("1.notSavedTitle ^%s at %s%%^")
        // A city's name may hold a placeholder of its own, which is only its name.
        #expect(text.string(AlertText.notSavedTitle, "%s", 7) == "%s at 7%")
        #expect(text.string(AlertText.notSavedTitle, "Taxes") == "Taxes at %s%")
    }

    @Test func missingTextShowsItsNameAndIsReported() {
        let text = text("1.notSavedTitle ^Not saved^")
        #expect(text.string(AlertText.notSavedDuringDisaster) == "2.notSavedDuringDisaster")
        #expect(text.string(table: "2", index: 9) == nil)
        #expect(text.string(table: "alerts", index: 1) == nil)
        #expect(text.problems == ["Text table 2 has no notSavedDuringDisaster"])
    }

    @Test func malformedTablesAreReportedAndTheRestIsKept() {
        let text = text("1.notSavedTitle ^Not %s^\n1.again ^Twice^\n2.notSavedDuringDisaster ^never closed")
        #expect(text.string(AlertText.notSavedTitle, "saved") == "Not saved")
        #expect(text.problems == [
            "Text table 2, line 2: 1 is there already, so this one is left out",
            "Text table 2, line 3: the text has no closing ^, so it's left out",
            "Text table 2, notSavedTitle: 1 placeholders, where the game fills 0",
            "Text table 2 has no notSavedDuringDisaster",
        ])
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
