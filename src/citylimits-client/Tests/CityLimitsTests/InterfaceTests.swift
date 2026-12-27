import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Testing

@testable import CityLimits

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

    @Test func everyButtonIsInTitleCase() throws {
        let small: Set = ["a", "an", "and", "or", "the", "of", "to", "in", "for", "on", "by", "at", "from", "with"]
        let documents = try FileManager.default.contentsOfDirectory(at: Self.interface, includingPropertiesForKeys: nil)
        var checked = 0
        for document in documents where document.pathExtension == "uix" {
            let reader = StringReader()
            let parser = try #require(XMLParser(contentsOf: document))
            parser.delegate = reader
            #expect(parser.parse())
            for name in reader.buttons {
                let (table, index) = try #require(reader.named[name], "\(document.lastPathComponent) has no string \(name)")
                let text = try #require(Int(index).flatMap { GameText.english.string(table: table, index: $0) })
                let words = text.split(separator: " ")
                for (place, word) in words.enumerated() where word.first?.isLetter == true {
                    let isInside = place > 0 && place < words.count - 1
                    #expect(isInside && small.contains(String(word)) || word.first?.isUppercase == true, "\(text), in \(document.lastPathComponent)")
                }
                checked += 1
            }
        }
        #expect(checked > 0)
    }

    // The accent says something can be clicked, so words that can't be don't have it.
    @Test func onlyWhatCanBeClickedIsInTheAccent() throws {
        func read(_ url: URL) throws -> StringReader {
            let reader = StringReader()
            let parser = try #require(XMLParser(contentsOf: url))
            parser.delegate = reader
            #expect(parser.parse())
            return reader
        }
        let accented = try read(Self.interface.appendingPathComponent("appearance.xml")).accented
        #expect(accented.contains("link"))
        let documents = try FileManager.default.contentsOfDirectory(at: Self.interface, includingPropertiesForKeys: nil)
        for document in documents where document.pathExtension == "uix" {
            #expect(try read(document).textStyles.isDisjoint(with: accented), "\(document.lastPathComponent)")
        }
    }

    @Test func theModsPageHasEveryPlaceItsCodeFills() throws {
        let document = try String(contentsOf: Self.interface.appendingPathComponent("settings.uix"), encoding: .utf8)
        for row in 0..<ModsPage.places {
            for part in ModsPage.parts {
                #expect(document.contains("name=\"mod\(part)\(row)\""), "\(part) \(row)")
            }
        }
    }

    @Test func aModsWindowHasEveryPlaceItsScriptCanFill() throws {
        let script = try Self.script("modsheet")
        let names = Set(script.controls.map(\.name)), visuals = script.visuals.map(\.name)
        for index in 1...ModSheet.mostFigures { #expect(names.isSuperset(of: ["label\(index)", "value\(index)"])) }
        for index in 1...ModSheet.mostButtons { #expect(names.contains("button\(index)")) }
        #expect(names.isSuperset(of: ["name", "role"]) && visuals.contains("portrait"))
    }

    @Test func aModsSettingsHaveEveryPlaceItsFileCanFill() throws {
        let names = Set(try Self.script("modsettings").controls.map(\.name))
        for index in 0..<ModSetting.mostPerMod { for part in ["switch", "name", "pick", "about"] { #expect(names.contains("\(part)\(index)"), "\(part)\(index)") } }
    }

    // Enter pressed out of habit mustn't delete, spend, or agree to anything.
    @Test func enterAnswersNoQuestionThatCostsSomething() throws {
        for name in ["confirm", "changemods", "deal", "deletephoto", "discuss", "elect", "loan", "modsheet", "petition"] {
            let script = try Self.script(name)
            #expect(script.forms.allSatisfy { $0.defaultButton == nil }, "\(name).uix")
        }
    }

    @Test func escapeKeepsThingsAsTheyAre() throws {
        for (name, button) in [("confirm", "no"), ("deletephoto", "cancel"), ("leave", "cancel"), ("loan", "cancel"), ("discuss", "cancel"), ("gamemenu", "resume")] {
            #expect(try Self.script(name).forms.map(\.cancelButton) == [button], "\(name).uix")
        }
        // Declining a neighbour has a price, so Escape only closes the window.
        #expect(try Self.script("deal").forms.isEmpty)
    }

    // Tab goes in the document's order, and Escape, pressed once too often, mustn't quit.
    @Test func theMainMenusDocumentHasItsItemsInOrder() throws {
        let script = try Self.script("mainmenu")
        #expect(script.controls.filter { $0.type == .button }.map(\.name) == MainMenu.Item.allCases.map(\.rawValue))
        #expect(script.shell?.isModal == true)
        #expect(script.forms.isEmpty)
        for style in ["smallMenuTitle", "smallMenuItem"] { #expect(script.styles[style] != nil) }
    }

    private static func script(_ name: String) throws -> UIScript {
        let appearance = try Appearance(contentsOf: interface.appendingPathComponent("appearance.xml"))
        return try UIScript(contentsOf: interface.appendingPathComponent("\(name).uix"), appearance: appearance)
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
    var named: [String: (table: String, index: String)] = [:]
    /// The strings the document's buttons show.
    var buttons: [String] = []
    /// The styles its `<Text>` has, and the ones it defines with words in the accent.
    var textStyles: Set<String> = []
    var accented: Set<String> = []

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        if name == "String" {
            let string = (attributes["table"] ?? "", attributes["index"] ?? "")
            strings.append(string)
            if let name = attributes["name"] { named[name] = string }
        }
        if name == "Text", let style = attributes["style"] { textStyles.insert(style) }
        if name == "Style", attributes["textColor"] == "accent", let style = attributes["name"] { accented.insert(style) }
        if name == "Button", let string = attributes["string"] { buttons.append(string) }
    }
}
