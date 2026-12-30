import CityLimitsContent
import CityLimitsCore
import Foundation
import SwiftCST

/// The game's text in one language, read once from a folder of `.cst` tables. Text that's missing
/// is listed in `problems` and shown as its table and name, so the game goes on without it.
public struct GameText: Sendable {
    /// Every set of keys code looks text up by, which `problems` checks the tables against.
    static let keys: [any TextKey.Type] = [
        ButtonText.self, AlertText.self, MenuText.self, NewCityText.self, LoadText.self,
        ScenarioText.self, ScenarioDetailsText.self, SettingsText.self, HelpText.self, BudgetText.self,
        DemandText.self, CityPanelText.self, NeighbourText.self, DealText.self, DataText.self, StatusText.self, SharedText.self,
        ToolText.self, EditorText.self, RegionText.self,
        TileText.self, LandText.self, QueryText.self, AdvisorText.self, CityMessage.self, NewsText.self, LoadingText.self, HeadlineText.self, HeadlineOccasion.self, RegionNewsText.self,
        AboutText.self, MilestoneText.self, CityCondition.self,
    ]

    private let directory: CSTDirectory
    /// What's wrong with the tables, for the log: one line each.
    public let problems: [String]

    /// The game's text in English, the only language so far, with the ticker's.
    public static let english = GameText(folder: GameContent.bundled.text, and: GameContent.bundled.newsText)

    /// Reads the tables in `folder`, and in `others`. The text in one that can't be read is missing.
    public init(folder: URL, and others: URL? = nil) {
        var (tables, reading) = ([Int: CSTTable](), [String]())
        for folder in [folder] + (others.map { [$0] } ?? []) {
            do {
                let directory = try CSTDirectory(contentsOf: folder)
                tables.merge(directory.tables) { mine, _ in mine }
                reading += directory.problems.map { problem in
                    switch problem {
                    case .repeatedTable(let id, let file): "Text/\(file) is skipped: another file is table \(id) already"
                    }
                }
            } catch {
                reading.append("The game's text couldn't be read from \(folder.path): \(error.localizedDescription)")
            }
        }
        self.init(directory: CSTDirectory(tables: tables), reading: reading)
    }

    /// Whether the text of the game's windows and menus is missing, so there's nothing to read them by.
    public var isMissing: Bool { directory.table(for: ButtonText.table) == nil }

    init(directory: CSTDirectory) { self.init(directory: directory, reading: []) }

    private init(directory: CSTDirectory, reading: [String]) {
        self.directory = directory
        // With no tables at all, saying so once is enough.
        problems = reading + (directory.tables.isEmpty && !reading.isEmpty ? [] : Self.check(directory))
    }

    /// The text for `key`, with its placeholders filled in order. Given more or fewer variables
    /// than the key takes, it says so in place of the text.
    public func string<Key: TextKey>(_ key: Key, _ variables: any CustomStringConvertible...) -> String {
        guard let value = directory.table(for: Key.table)?.value(forKey: key.rawValue) else { return "\(Key.table).\(key.rawValue)" }
        guard variables.count == key.variables else {
            return "\(Key.table).\(key.rawValue) takes \(key.variables), given \(variables.count)"
        }
        return CST.format(value, with: variables)
    }

    /// Every text named `key`, in the table's order, for a set the game picks from.
    public func lines<Key: TextKey>(_ key: Key) -> [String] { lines(key.rawValue, in: Key.table) }

    /// The same for a set only the game's files name, such as news that goes by a trigger.
    func lines(_ name: String, in table: Int) -> [String] {
        Self.values(name, in: directory.table(for: table)).map { CST.format($0, with: []) }
    }

    /// The text a UIScript document asks for by its table and number, or nil when there's none.
    public func string(table: String, index: Int) -> String? {
        Int(table).flatMap { directory.table(for: $0) }?.value(forKey: index).map { CST.format($0, with: []) }
    }

    // MARK: Checking the tables

    private static func check(_ directory: CSTDirectory) -> [String] {
        let malformed = directory.tables.sorted { $0.key < $1.key }.flatMap { id, table in
            table.problems.map { problem in
                switch problem {
                case .unclosedValue(let line): "Text table \(id), line \(line): the text has no closing ^, so it's left out"
                case .repeatedKey(let key, let line): "Text table \(id), line \(line): \(key) is there already, so this one is left out"
                }
            }
        }
        return malformed + keys.flatMap { check($0, in: directory) }
    }

    private static func check<Key: TextKey>(_ keys: Key.Type, in directory: CSTDirectory) -> [String] {
        guard let table = directory.table(for: Key.table) else { return ["Text table \(Key.table) is missing"] }
        return Key.allCases.flatMap { key in
            let values = values(key.rawValue, in: table)
            guard !values.isEmpty else { return ["Text table \(Key.table) has no \(key.rawValue)"] }
            return values.map(placeholders).filter { $0 != key.variables }.map { found in
                "Text table \(Key.table), \(key.rawValue): \(found) placeholders, where the game fills \(key.variables)"
            }
        }
    }

    private static func values(_ name: String, in table: CSTTable?) -> [String] {
        table?.entries.filter { $0.name == name }.compactMap(\.value) ?? []
    }

    // How many placeholders swift-cst finds in a value, by counting the marks it puts in them.
    static func placeholders(in value: String) -> Int {
        let mark = "\u{FFFC}"
        let most = value.count { $0 == "%" }
        return CST.format(value, with: Array(repeating: mark, count: most)).components(separatedBy: mark).count - 1
    }
}
