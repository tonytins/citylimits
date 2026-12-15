/// An entry in a file people write, whichever format it's in: the fields of a JSON object, or an
/// XML element's attributes and the elements inside it. Definitions and scenarios are read through
/// it, so both formats follow the same rules. When the JSON reader goes, so can this.
protocol FieldSource {
    /// Where the entry is, for messages.
    var path: String { get }

    func at(_ key: String) -> String
    mutating func has(_ key: String) -> Bool
    mutating func int(_ key: String) throws(FormatError) -> Int?
    mutating func int(_ key: String, in range: ClosedRange<Int>) throws(FormatError) -> Int?
    mutating func requiredInt(_ key: String, in range: ClosedRange<Int>) throws(FormatError) -> Int
    mutating func bool(_ key: String) throws(FormatError) -> Bool?
    mutating func string(_ key: String) throws(FormatError) -> String?
    mutating func requiredString(_ key: String) throws(FormatError) -> String
    mutating func ints(_ key: String, in range: ClosedRange<Int>) throws(FormatError) -> [Int]?
    mutating func strings(_ key: String) throws(FormatError) -> [String]?
    /// Longer words: a JSON field, or the text of an XML element inside this one.
    mutating func prose(_ key: String) throws(FormatError) -> String?
    /// An entry inside this one: a JSON object, or an XML element.
    mutating func object(_ key: String) throws(FormatError) -> Self?
    /// The entries of a list: a JSON array, or the elements named `element` inside an XML one
    /// named for the list. Nil when the list isn't there, which isn't the same as an empty one.
    mutating func entries(_ list: String, of element: String) throws(FormatError) -> [Self]?
    /// Deals with whatever nobody asked for: JSON refuses it, and XML notes that it's ignored.
    func finish(noun: String) throws(FormatError)
}

extension JSONFields: FieldSource {
    mutating func prose(_ key: String) throws(FormatError) -> String? { try string(key) }

    mutating func entries(_ list: String, of element: String) throws(FormatError) -> [JSONFields]? {
        guard let items = try array(list) else { return nil }
        var entries: [JSONFields] = []
        for (index, item) in items.enumerated() {
            let path = "\(at(list))[\(index)]"
            guard item != .null else { throw FormatError("\(path): needs an entry, not null.") }
            entries.append(try JSONFields(item, at: path))
        }
        return entries
    }
}
