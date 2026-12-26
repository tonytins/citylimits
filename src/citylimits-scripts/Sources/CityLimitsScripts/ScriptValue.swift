import CityLimitsCore
import Foundation
import Nightwing

/// What a script is told and remembers: nothing, a yes or no, a number, text, or a table of those. It's
/// a copy, and it's `Codable`.
public typealias ScriptValue = LuaValue

extension ScriptValue {
    /// It as text for a save, the same each time, or nil for nothing.
    var saved: String? {
        get throws {
            guard self != .nil else { return nil }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            return String(decoding: try encoder.encode(self), as: UTF8.self)
        }
    }

    /// Reads what `saved` wrote.
    init(saved text: String) throws(FormatError) {
        do { self = try JSONDecoder().decode(ScriptValue.self, from: Data(text.utf8)) } catch {
            throw FormatError("what it remembers of this city can't be read")
        }
    }
}
