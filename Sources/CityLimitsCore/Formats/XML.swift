import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// An XML element: its name, its attributes in order, the elements inside it, and its text. Two
/// are equal when they say the same thing, wherever in a file each was read from.
public struct XMLTag: Hashable, Sendable {
    public struct Attribute: Hashable, Sendable {
        public var name: String
        public var value: String
    }

    public var name: String
    public var attributes: [Attribute]
    public var children: [XMLTag]
    /// Its own words, with the space around them trimmed and each run of it one space, so a line
    /// may be wrapped anywhere. A blank line starts a new paragraph.
    public var text: String
    /// The line it starts on, or 0 when it wasn't read from a file.
    public var line = 0

    public init(_ name: String, _ attributes: [(String, String?)] = [], text: String = "", children: [XMLTag] = []) {
        self.name = name
        self.attributes = attributes.compactMap { name, value in value.map { Attribute(name: name, value: $0) } }
        self.text = text
        self.children = children
    }

    public subscript(_ attribute: String) -> String? { attributes.first { $0.name == attribute }?.value }

    public static func == (lhs: XMLTag, rhs: XMLTag) -> Bool {
        lhs.name == rhs.name && lhs.attributes == rhs.attributes && lhs.text == rhs.text && lhs.children == rhs.children
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(attributes)
        hasher.combine(text)
        hasher.combine(children)
    }

    // MARK: Reading

    /// Nesting deeper than this is refused, so a hostile file can't exhaust the stack.
    static let deepest = 32

    /// Parses an XML document. One with a DOCTYPE is refused, so it can't declare entities for the
    /// parser to expand or files for it to fetch.
    public static func parse(_ text: String) throws(FormatError) -> XMLTag {
        let text = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        guard !text.contains("\0") else { throw FormatError("the file is not text.") }
        guard text.range(of: "<!DOCTYPE", options: .caseInsensitive) == nil else {
            throw FormatError("the file has a DOCTYPE, which CityLimits doesn't read: take it out.")
        }
        // The text is UTF-8 by now. Another encoding named here would have the parser read it
        // differently from the check above.
        if text.hasPrefix("<?xml"), let end = text.range(of: "?>") {
            let declaration = text[..<end.lowerBound].lowercased()
            guard !declaration.contains("encoding") || declaration.contains("utf-8") else {
                throw FormatError("the file needs to be UTF-8, and say so or leave its encoding out.")
            }
        }
        let builder = TagBuilder()
        let parser = XMLParser(data: Data(text.utf8))
        parser.shouldResolveExternalEntities = false
        parser.delegate = builder
        let parsed = parser.parse()
        if builder.tooDeep { throw FormatError("line \(parser.lineNumber): nests more than \(deepest) deep.") }
        guard parsed, let root = builder.root else {
            throw FormatError("the file is not valid XML at line \(max(1, parser.lineNumber)), column \(max(1, parser.columnNumber)).")
        }
        return root
    }

    /// Wrapped lines as one, and blank lines as a break between paragraphs.
    static func unwrapped(_ text: String) -> String {
        var paragraphs: [[Substring]] = [[]]
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace)
            if words.isEmpty {
                if paragraphs.last?.isEmpty == false { paragraphs.append([]) }
            } else {
                paragraphs[paragraphs.count - 1] += words
            }
        }
        return paragraphs.filter { !$0.isEmpty }.map { $0.joined(separator: " ") }.joined(separator: "\n\n")
    }

    // MARK: Writing

    /// The element as a whole document, indented two spaces, an element to a line.
    public func document() -> String {
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        write(into: &out, indent: 0)
        return out
    }

    private func write(into out: inout String, indent: Int) {
        let margin = String(repeating: " ", count: indent)
        out += margin + "<" + name
        for attribute in attributes { out += " \(attribute.name)=\"\(Self.escaped(attribute.value))\"" }
        guard !text.isEmpty || !children.isEmpty else {
            out += "/>\n"
            return
        }
        out += ">" + Self.escaped(text, inAttribute: false)
        if !children.isEmpty {
            out += "\n"
            for child in children { child.write(into: &out, indent: indent + 2) }
            out += margin
        }
        out += "</\(name)>\n"
    }

    private static func escaped(_ text: String, inAttribute: Bool = true) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"" where inAttribute: out += "&quot;"
            case "\n" where inAttribute: out += "&#10;"
            case "\t" where inAttribute: out += "&#9;"
            // XML can't hold the other control characters at all.
            case let control where control.value < 0x20 && control != "\n" && control != "\t": out += " "
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}

/// Builds the tree of elements as the parser meets them.
private final class TagBuilder: NSObject, XMLParserDelegate {
    private(set) var root: XMLTag?
    private(set) var tooDeep = false
    private var open: [XMLTag] = []

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]
    ) {
        guard open.count < XMLTag.deepest else {
            tooDeep = true
            parser.abortParsing()
            return
        }
        // The parser gives attributes in no order, so they're put in one.
        var tag = XMLTag(name, attributes.sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
        tag.line = parser.lineNumber
        open.append(tag)
    }

    func parser(_ parser: XMLParser, foundCharacters text: String) {
        guard !open.isEmpty else { return }
        open[open.count - 1].text += text
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        guard !open.isEmpty else { return }
        open[open.count - 1].text += String(decoding: block, as: UTF8.self)
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard var tag = open.popLast() else { return }
        tag.text = XMLTag.unwrapped(tag.text)
        if open.isEmpty { root = tag } else { open[open.count - 1].children.append(tag) }
    }
}

/// What a file holds that this version doesn't know. It's ignored, and told to whoever reads the
/// log, since it may be a newer version's, or a misspelling.
final class IgnoredParts {
    private(set) var lines: [String] = []

    func add(_ line: String) { if lines.count < 20 { lines.append(line) } }

    /// Logs each part under the file's name.
    func log(_ file: String) {
        for line in lines { coreLog.warning("\(file): \(line)") }
    }
}

/// Reads an XML element's attributes and the elements inside it by name and type, saying where a
/// problem is by its line.
struct XMLFields {
    let tag: XMLTag
    private let ignored: IgnoredParts
    private var used = Set<String>()

    init(_ tag: XMLTag, ignored: IgnoredParts) {
        self.tag = tag
        self.ignored = ignored
    }

    /// The only version of each XML format there is. Additions don't raise it: an older reader
    /// ignores one, or is told by `requires` that it can't.
    static let version = 1
    /// The extensions a file's `requires` may name. There are none yet.
    static let extensions: Set<String> = []

    /// Reads a document's root, which must be the element expected, in a version and with
    /// extensions this reader knows.
    static func root(_ tag: XMLTag, _ name: String, ignored: IgnoredParts) throws(FormatError) -> XMLFields {
        guard tag.name == name else { throw FormatError("needs to be a <\(name)> file, not a <\(tag.name)> one.") }
        var fields = XMLFields(tag, ignored: ignored)
        let version = try fields.requiredInt("version", in: 1...Int.max)
        guard version == Self.version else {
            throw FormatError("\(fields.at("version")): this is version \(version); this version of CityLimits reads \(Self.version).")
        }
        let unknown = (fields.strings("requires") ?? []).filter { !extensions.contains($0) }
        guard unknown.isEmpty else {
            throw FormatError("\(fields.at("requires")): it needs \(unknown.joined(separator: ", ")), which this version of CityLimits doesn't have.")
        }
        return fields
    }

    var path: String { tag.line > 0 ? "line \(tag.line), <\(tag.name)>" : "<\(tag.name)>" }
    func at(_ key: String) -> String { "\(path) \(key)" }

    func has(_ key: String) -> Bool { tag[key] != nil || tag.children.contains { $0.name == key } }

    mutating func string(_ key: String) -> String? {
        used.insert(key)
        return tag[key]
    }

    mutating func requiredString(_ key: String) throws(FormatError) -> String {
        guard let text = string(key) else { throw FormatError("\(at(key)): is required.") }
        return text
    }

    mutating func int(_ key: String) throws(FormatError) -> Int? {
        guard let text = string(key) else { return nil }
        return try Self.int(text[...], at: at(key))
    }

    mutating func int(_ key: String, in range: ClosedRange<Int>) throws(FormatError) -> Int? {
        guard let number = try int(key) else { return nil }
        return try JSONFields.check(number, in: range, at: at(key))
    }

    mutating func requiredInt(_ key: String, in range: ClosedRange<Int>) throws(FormatError) -> Int {
        guard let number = try int(key, in: range) else { throw FormatError("\(at(key)): is required.") }
        return number
    }

    mutating func bool(_ key: String) throws(FormatError) -> Bool? {
        guard let text = string(key)?.trimmingWhitespace else { return nil }
        switch text {
        // XSD's booleans may be 1 and 0 too.
        case "true", "1": return true
        case "false", "0": return false
        default: throw FormatError("\(at(key)): needs true or false, not '\(text)'.")
        }
    }

    /// Words with spaces between them, as XSD writes a list.
    mutating func strings(_ key: String) -> [String]? {
        string(key)?.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    mutating func ints(_ key: String, in range: ClosedRange<Int>) throws(FormatError) -> [Int]? {
        guard let texts = strings(key) else { return nil }
        var numbers: [Int] = []
        for text in texts { numbers.append(try JSONFields.check(Self.int(text[...], at: at(key)), in: range, at: at(key))) }
        return numbers
    }

    /// Longer words: the text of an element inside this one.
    mutating func prose(_ key: String) throws(FormatError) -> String? {
        guard let element = try object(key) else { return nil }
        element.finish()
        return element.tag.text
    }

    /// The element of a name inside this one, which may be there once.
    mutating func object(_ key: String) throws(FormatError) -> XMLFields? {
        let found = elements(key)
        guard found.count <= 1 else { throw FormatError("\(found[1].path): is given twice.") }
        return found.first
    }

    /// The elements named `element` inside the one named for their list. Nil when the list isn't
    /// there, which isn't the same as an empty one.
    mutating func entries(_ list: String, of element: String) throws(FormatError) -> [XMLFields]? {
        guard var wrapper = try object(list) else { return nil }
        let items = wrapper.elements(element)
        wrapper.finish()
        return items
    }

    /// The elements of a name directly inside this one.
    mutating func elements(_ name: String) -> [XMLFields] { elements([name]) }

    /// The elements of any of these names directly inside this one, in the file's order.
    mutating func elements(_ names: [String]) -> [XMLFields] {
        used.formUnion(names)
        return tag.children.filter { names.contains($0.name) }.map { XMLFields($0, ignored: ignored) }
    }

    /// Notes each attribute and element nobody asked for. A name with a prefix belongs to another
    /// vocabulary, such as a schema's location, and isn't CityLimits' to mention.
    func finish() {
        for attribute in tag.attributes where !used.contains(attribute.name) && !attribute.name.contains(":") && attribute.name != "xmlns" {
            ignored.add("\(path): '\(attribute.name)' isn't something this version knows, so it's ignored.")
        }
        for child in tag.children where !used.contains(child.name) && !child.name.contains(":") {
            ignored.add("line \(child.line): <\(child.name)> isn't something this version knows here, so it's ignored.")
        }
    }

    private static func int(_ text: Substring, at path: String) throws(FormatError) -> Int {
        guard let number = Int(String(text).trimmingWhitespace) else { throw FormatError("\(path): needs a whole number, not '\(text)'.") }
        return number
    }
}

extension SchemaLinks {
    /// The attributes that name an XML file's schema, for an editor to check it against.
    static func attributes(for name: String) -> [(String, String?)] {
        [
            ("version", "\(XMLFields.version)"), ("xmlns:xsi", "http://www.w3.org/2001/XMLSchema-instance"),
            ("xsi:noNamespaceSchemaLocation", "\(base)\(name).v\(XMLFields.version).xsd"),
        ]
    }
}
