import CityLimitsCore
import Nightwing

extension ModEffect {
    /// One as a script writes it: its `name`, its `money` a year, how many `months` it lasts, and what it changes, each
    /// by the name an ordinance's effect has. What it throws, the script can catch.
    init(_ id: String, of mod: String, _ what: ScriptValue) throws {
        guard case .table(let entries) = what else { throw LuaError.badValue("city.effect takes an id and a table") }
        var name: String?, money = 0, months: Int?, changes: [OrdinanceEffect: Int] = [:]
        for (key, value) in entries {
            guard case .string(let key) = key else { throw LuaError.badValue("an effect takes no list") }
            if key == "name" {
                guard case .string(let text) = value else { throw LuaError.badValue("an effect's name is text") }
                name = text
                continue
            }
            guard let number = value.wholeNumber else { throw LuaError.badValue("an effect's \(key) needs a whole number") }
            switch key {
            case "money": money = number
            case "months": months = number
            default:
                guard let change = OrdinanceEffect(name: key) else {
                    throw LuaError.badValue("an effect has no '\(key)'; it has name, money, months, \(OrdinanceEffect.names.joined(separator: ", "))")
                }
                changes[change] = number
            }
        }
        guard let name else { throw LuaError.badValue("an effect needs a name") }
        self.init(mod: mod, id: id, name: name, money: money, changes: changes, months: months)
        if let problem { throw LuaError.badValue("effect '\(id)': \(problem)") }
    }
}

extension ScriptValue {
    /// It as a whole number, `6.0` too, as Lua's division gives, or nil for anything else.
    fileprivate var wholeNumber: Int? {
        switch self {
        case .integer(let number): number
        case .number(let number): Int(exactly: number)
        default: nil
        }
    }
}
