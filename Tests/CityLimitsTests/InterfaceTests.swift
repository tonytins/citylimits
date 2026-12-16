import CityLimitsText
import Foundation
import Hudini
import Testing

#if canImport(FoundationXML)
import FoundationXML
#endif

struct InterfaceTests {
    private static let interface = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/CityLimits/Resources/Interface")

    @Test func theDocumentsAskOnlyForTextTheTablesHold() throws {
        let text = GameText.english
        let documents = try FileManager.default.contentsOfDirectory(
            at: Self.interface, includingPropertiesForKeys: nil)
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
        let interface = Self.interface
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
