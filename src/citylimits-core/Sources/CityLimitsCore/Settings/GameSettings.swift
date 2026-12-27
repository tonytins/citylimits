import Foundation

/// The player's settings, kept in `settings.json`. The C# build keeps the same file under the same
/// names, so both read what the other writes; a name this one doesn't know is kept as it was.
public struct GameSettings: Equatable, Sendable {
    public static let windowWidths = 640...3840
    public static let windowHeights = 480...2160
    /// How large the interface may be drawn, in percent.
    public static let interfaceSizes = 100...200
    public static let speeds = GameSpeed.paused.rawValue...GameSpeed.superFast.rawValue
    public static let autosaveSlotCounts = 0...2
    /// More tips than the game and its mods have, as the window goes round.
    public static let tipNumbers = 0...9999
    /// The biggest settings file read; anything bigger isn't settings.
    public static let maxFileBytes = 64 * 1024

    public var windowWidth = 1280
    public var windowHeight = 720
    public var speed = GameSpeed.normal
    public var autosaveSlots = 1
    public var fullscreen = false
    /// How large the windows and the bar are drawn, in percent, where the window has room for it.
    public var interfaceSize = 100
    public var disasters = true
    public var fires = true
    public var floods = true
    public var earthquakes = true
    public var meltdowns = true
    public var airCrashes = true
    public var shipwrecks = true
    public var tornadoes = true
    public var monsters = true
    /// Whether a disaster brings a city back to normal speed.
    public var slowForDisasters = true
    /// Whether a tip is shown with the first city opened after the game starts.
    public var tipWindow = true
    /// Whether tips run among the ticker's headlines.
    public var tickerTips = true
    /// The tip the tip window opens on next, counted from 0.
    public var nextTip = 0
    /// Whether menus such as Milestones slide in from the side, rather than being there at once.
    public var slidingMenus = true
    /// Whether the city behind the main menu scrolls by.
    public var movingSkyline = true
    /// Whether the main menu comes up as soon as the game has loaded.
    public var skipIntro = false
    /// Which mods play. One that's off and isn't installed stays off, in case it comes back.
    public var mods = ModSwitches()
    /// The fields of the file this build doesn't use, such as the C# build's SaveOlderFormats,
    /// written back unchanged.
    public var kept: [(key: String, value: JSON)] = []

    public init() {}

    public static func == (lhs: GameSettings, rhs: GameSettings) -> Bool {
        lhs.switches == rhs.switches && lhs.windowWidth == rhs.windowWidth && lhs.windowHeight == rhs.windowHeight && lhs.interfaceSize == rhs.interfaceSize
            && lhs.speed == rhs.speed && lhs.autosaveSlots == rhs.autosaveSlots && lhs.nextTip == rhs.nextTip && lhs.mods == rhs.mods && JSON.object(lhs.kept) == JSON.object(rhs.kept)
    }

    // The on-or-off settings, by their names in the file.
    private static var switchNames: [(name: String, path: WritableKeyPath<GameSettings, Bool>)] {
        [
            ("Fullscreen", \.fullscreen), ("Disasters", \.disasters), ("Fires", \.fires), ("Floods", \.floods),
            ("Earthquakes", \.earthquakes), ("Meltdowns", \.meltdowns), ("AirCrashes", \.airCrashes),
            ("Shipwrecks", \.shipwrecks), ("Tornadoes", \.tornadoes), ("Monsters", \.monsters),
            ("SlidingMenus", \.slidingMenus), ("MovingSkyline", \.movingSkyline), ("SkipIntro", \.skipIntro), ("SlowForDisasters", \.slowForDisasters),
            ("TipWindow", \.tipWindow), ("TickerTips", \.tickerTips), ("Mods", \.mods.mods), ("Scripts", \.mods.scripts),
        ]
    }

    private static let modsOffName = "ModsOff"
    private static let modPicksName = "ModSettings"

    private var switches: [Bool] { Self.switchNames.map { self[keyPath: $0.path] } }

    /// The disasters that may strike on their own: each needs Disasters on too.
    public var randomDisasters: Set<Disaster> {
        guard disasters else { return [] }
        let switches: [(isOn: Bool, disaster: Disaster)] = [
            (fires, .fire), (floods, .flood), (earthquakes, .earthquake), (meltdowns, .meltdown),
            (airCrashes, .planeCrash), (shipwrecks, .shipwreck), (tornadoes, .tornado), (monsters, .monster),
        ]
        return Set(switches.filter(\.isOn).map(\.disaster))
    }

    /// These settings with everything the player chooses in the settings window back to its default.
    /// Mods stay as they're switched, and the window's size, the speed a city opens at, the next
    /// tip, and what this build doesn't know stay too.
    public var withDefaults: GameSettings {
        var settings = GameSettings()
        (settings.windowWidth, settings.windowHeight) = (windowWidth, windowHeight)
        (settings.speed, settings.nextTip, settings.mods, settings.kept) = (speed, nextTip, mods, kept)
        return settings
    }

    // MARK: Reading and writing

    /// Reads settings from the file's text. A setting that's missing takes its default quietly; one
    /// of the wrong kind or out of range takes its default too, and the warning names it.
    public static func read(_ text: String) -> (settings: GameSettings, warning: String?) {
        guard case .object(let fields)? = try? JSON.parse(text) else {
            return (GameSettings(), "it holds no settings, so the defaults are in use")
        }
        var settings = GameSettings()
        var refused: [String] = []
        let numbers: [(String, ClosedRange<Int>, (inout GameSettings, Int) -> Void)] = [
            ("WindowWidth", windowWidths, { $0.windowWidth = $1 }),
            ("WindowHeight", windowHeights, { $0.windowHeight = $1 }),
            ("InterfaceSize", interfaceSizes, { $0.interfaceSize = $1 }),
            ("Speed", speeds, { $0.speed = GameSpeed(rawValue: $1) ?? .normal }),
            ("AutosaveSlots", autosaveSlotCounts, { $0.autosaveSlots = $1 }),
            ("NextTip", tipNumbers, { $0.nextTip = $1 }),
        ]
        for (key, value) in fields {
            if let (_, range, set) = numbers.first(where: { $0.0 == key }) {
                guard case .number(let digits) = value, let number = Int(digits) else {
                    if value != .null { refused.append("\(key) that isn't a whole number") }
                    continue
                }
                guard range.contains(number) else {
                    refused.append("\(key) \(number), outside \(range.lowerBound) to \(range.upperBound)")
                    continue
                }
                set(&settings, number)
            } else if let path = switchNames.first(where: { $0.name == key })?.path {
                guard case .bool(let on) = value else {
                    if value != .null { refused.append("\(key) that isn't true or false") }
                    continue
                }
                settings[keyPath: path] = on
            } else if key == modsOffName {
                guard case .array(let names) = value else {
                    if value != .null { refused.append("\(key) that isn't a list") }
                    continue
                }
                for name in names {
                    if case .string(let folder) = name { settings.mods.off.insert(folder) }
                }
                if !names.allSatisfy({ if case .string = $0 { true } else { false } }) { refused.append("a name in \(key) that isn't text") }
            } else if key == modPicksName {
                guard case .object(let mods) = value else {
                    if value != .null { refused.append("\(key) that aren't settings") }
                    continue
                }
                for (folder, value) in mods {
                    guard case .object(let picks) = value, picks.allSatisfy({ if case .string = $0.value { true } else { false } }) else {
                        refused.append("\(key) for '\(folder)' that aren't text")
                        continue
                    }
                    for case (let setting, .string(let pick)) in picks { settings.mods.picks[folder, default: [:]][setting] = pick }
                }
            } else {
                settings.kept.append((key, value))
            }
        }
        guard !refused.isEmpty else { return (settings, nil) }
        let these = refused.count == 1 ? "that one is" : "those are"
        return (settings, "it had \(refused.joined(separator: ", ")), so \(these) back to the default; the rest are kept")
    }

    /// The file's text, under the names the C# build uses, with the fields kept from the file read.
    public func text() -> String {
        var fields: [(key: String, value: JSON)] = [
            ("WindowWidth", .int(windowWidth)), ("WindowHeight", .int(windowHeight)), ("Speed", .int(speed.rawValue)),
            ("AutosaveSlots", .int(autosaveSlots)), ("NextTip", .int(nextTip)), ("InterfaceSize", .int(interfaceSize)),
        ]
        fields += Self.switchNames.map { ($0.name, .bool(self[keyPath: $0.path])) }
        fields.append((Self.modsOffName, .array(mods.off.sorted().map(JSON.string))))
        if !mods.picks.isEmpty {
            fields.append((Self.modPicksName, .object(mods.picks.sorted { $0.key < $1.key }.map { folder, picks in
                (folder, .object(picks.sorted { $0.key < $1.key }.map { ($0.key, .string($0.value)) }))
            })))
        }
        fields += kept
        return JSON.object(fields).text()
    }

    /// Reads the settings file. A missing file gives the defaults quietly; one that can't be read
    /// gives them with a warning saying why.
    public static func load(_ file: URL) -> (settings: GameSettings, warning: String?) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return (GameSettings(), nil) }
        do {
            let attributes = try manager.attributesOfItem(atPath: file.path)
            if let size = attributes[.size] as? Int, size > maxFileBytes {
                return (GameSettings(), "The settings file \(file.path) is bigger than \(maxFileBytes / 1024) KB, so the defaults are in use.")
            }
            let (settings, warning) = read(String(decoding: try Data(contentsOf: file), as: UTF8.self))
            return (settings, warning.map { "The settings file \(file.path): \($0)." })
        } catch {
            return (GameSettings(), "The settings file \(file.path) couldn't be read (\(error.localizedDescription)), so the defaults are in use.")
        }
    }

    /// Copies a settings file that couldn't all be read, since saving the settings writes over it.
    public static func keepDamaged(_ file: URL) throws(FormatError) -> URL {
        do {
            return try CityFiles.copy(file, to: file.deletingLastPathComponent(), as: file.deletingPathExtension().lastPathComponent + " (damaged)")
        } catch {
            throw FormatError("The settings file \(file.path) couldn't be copied: \(error.localizedDescription)")
        }
    }

    public func save(to file: URL) throws(FormatError) {
        try CityFiles.replace(file, with: Array(text().utf8))
    }
}
