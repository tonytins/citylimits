import Foundation
import SwiftCST

/// A mod's words in a table of its own, as the game's are, so they can be edited or translated
/// apart from its numbers. They become part of the definitions, so a region's players get them
/// with its rules.
enum ModText {
    /// The table of ordinances' words, within a mod's folder. English is the only language so far.
    static let ordinances = "english.dir/_1_ordinances.cst"
}

extension CityDefinitions {
    /// These definitions with a table's words for their ordinances, over any the XML gave. An
    /// entry is named for the ordinance and what it says: `bikeLanes.name`, `.description`, or
    /// `.petition`. The first problem refuses the table.
    func worded(by table: SpecFile) throws(FormatError) -> CityDefinitions {
        var result = self
        let ignored = IgnoredParts()
        do throws(FormatError) {
            try result.applyOrdinanceWords(CSTTable(table.text), ignored: ignored)
        } catch {
            throw FormatError("\(table.name): \(error.message)")
        }
        ignored.log(table.name)
        return result
    }

    private mutating func applyOrdinanceWords(_ table: CSTTable, ignored: IgnoredParts) throws(FormatError) {
        for problem in table.problems {
            switch problem {
            case .unclosedValue(let line): throw FormatError("line \(line): the text has no closing ^.")
            case .repeatedKey(let key, let line): throw FormatError("line \(line): \(key) is there already.")
            }
        }
        var seen = Set<String>()
        for entry in table.entries {
            guard let value = entry.value else { continue }
            let name = entry.name ?? entry.key ?? ""
            let parts = name.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2 else {
                throw FormatError("'\(name)' needs to be an ordinance's id, a period, and name, description, or petition.")
            }
            guard let index = ordinances.firstIndex(where: { $0.id == parts[0] }) else {
                throw FormatError("\(name): '\(parts[0])' isn't an ordinance.")
            }
            guard seen.insert(name).inserted else { throw FormatError("\(name): is given twice.") }
            let text = CST.format(value, with: [])
            switch parts[1] {
            case "name": ordinances[index].name = try SpecFormat.line(text, atMost: SpecFormat.maxNameLength, at: name)
            case "description": ordinances[index].description = try SpecFormat.line(text, atMost: SpecFormat.maxLineLength, at: name)
            case "petition":
                let headline = try SpecFormat.line(text, atMost: SpecFormat.maxLineLength, at: name)
                if ordinances[index].petition == nil { ignored.add("\(name): nobody asks for this ordinance, so it's ignored.") }
                ordinances[index].petition?.headline = headline
            default: ignored.add("\(name): '\(parts[1])' isn't something this version knows, so it's ignored.")
            }
        }
    }
}
