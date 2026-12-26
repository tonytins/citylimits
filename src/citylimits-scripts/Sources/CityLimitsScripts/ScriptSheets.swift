import CityLimitsCore
import Nightwing

extension ModSheet {
    /// One as a script writes it, for its window or a question: its `title`, who it's `from`, `text`, `figures`, and `buttons`. What it
    /// throws, the script can catch.
    init(_ what: ScriptValue, for user: String) throws {
        guard case .table(let entries) = what else { throw LuaError.badValue("\(user) needs a table") }
        self.init(title: "")
        for (key, value) in entries {
            switch key {
            case "title": title = try value.words(user, "title")
            case "from": from = try value.words(user, "from")
            case "text": text = try value.words(user, "text")
            case "figures": figures = try value.rows(user, "figures").map { try Figure($0, for: user) }
            case "buttons": buttons = try value.rows(user, "buttons").map { try Button($0, for: user) }
            default: throw LuaError.badValue("\(user) has no \(key.asWritten); it has title, from, text, figures, and buttons")
            }
        }
        if let problem { throw LuaError.badValue("\(user): \(problem)") }
    }
}

extension ModSheet.Figure {
    fileprivate init(_ row: [ScriptValue.Key: ScriptValue], for user: String) throws {
        self.init("", "")
        for (key, value) in row {
            switch key {
            case "label": label = try value.words(user, "figure's label")
            case "value": self.value = try value.figure(user, "figure's value")
            case "money":
                guard let amount = value.wholeNumber else { throw LuaError.badValue("\(user): a figure's money needs a whole number") }
                self.value = (amount < 0 ? "-$" : "$") + NewsDesk.grouped(amount).drop { $0 == "-" }
            default: throw LuaError.badValue("\(user): a figure has no \(key.asWritten); it has label, and value or money")
            }
        }
        guard row["value"] == nil || row["money"] == nil else { throw LuaError.badValue("\(user): a figure has a value or money, not both") }
    }
}

extension ModSheet.Button {
    fileprivate init(_ row: [ScriptValue.Key: ScriptValue], for user: String) throws {
        self.init("", "")
        for (key, value) in row {
            switch key {
            case "id": id = try value.words(user, "button's id")
            case "text": text = try value.words(user, "button's text")
            case "enabled":
                guard case .boolean(let isOn) = value else { throw LuaError.badValue("\(user): a button's enabled is true or false") }
                isEnabled = isOn
            default: throw LuaError.badValue("\(user): a button has no \(key.asWritten); it has id, text, and enabled")
            }
        }
    }
}

extension ScriptValue.Key {
    fileprivate var asWritten: String {
        switch self {
        case .integer(let index): "list, or number \(index)"
        case .string(let name): "'\(name)'"
        }
    }
}

extension ScriptValue {
    /// It as a whole number, `6.0` too, as Lua's division gives, or nil for anything else.
    var wholeNumber: Int? {
        switch self {
        case .integer(let number): number
        case .number(let number): Int(exactly: number)
        default: nil
        }
    }

    fileprivate func words(_ user: String, _ what: String) throws -> String {
        guard case .string(let text) = self else { throw LuaError.badValue("\(user): its \(what) is text") }
        return text
    }

    // A number is written as the game writes them, with commas.
    fileprivate func figure(_ user: String, _ what: String) throws -> String {
        if let number = wholeNumber { return NewsDesk.grouped(number) }
        switch self {
        case .string(let text): return text
        case .number(let number) where number.isFinite: return "\(number)"
        default: throw LuaError.badValue("\(user): its \(what) is text or a number")
        }
    }

    // A list of tables, in order.
    fileprivate func rows(_ user: String, _ what: String) throws -> [[Key: ScriptValue]] {
        guard case .table(let entries) = self else { throw LuaError.badValue("\(user): its \(what) are a list") }
        return try entries.sorted { $0.key < $1.key }.enumerated().map { index, entry in
            guard entry.key == .integer(index + 1), case .table(let row) = entry.value else { throw LuaError.badValue("\(user): its \(what) are a list of tables") }
            return row
        }
    }
}
