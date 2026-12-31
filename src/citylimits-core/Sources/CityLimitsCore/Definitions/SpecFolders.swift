import CityLimitsContent
import Foundation

/// A mod's `mod.xml`: who the mod is.
public struct ModManifest: Hashable, Sendable {
    public var id: String
    public var name: String
    /// Who made it, if the mod says.
    public var author: String?
    public var description: String?
    /// What the player can pick about it.
    public var settings: [ModSetting] = []
    /// Where it comes among the mods, the lowest first. Between equals, it goes by id.
    public var order = Self.standardOrder
    /// The image it hangs under the game's sign on the main menu, by its path within the mod.
    public var sign: String?

    public static let orders = 1...999
    public static let standardOrder = 100

    /// Reads a mod's `mod.xml`, which must name the folder it's in.
    public static func read(xml text: String, folder: String) throws(FormatError) -> ModManifest {
        let ignored = IgnoredParts()
        var fields = try XMLFields.root(XMLTag.parse(text), "mod", ignored: ignored)
        let id = try fields.requiredString("id")
        guard SpecFormat.isValidId(id), id == folder else {
            throw FormatError("\(fields.at("id")): '\(id)' must be the mod's folder name, '\(folder)', in lowercase letters, digits, and single hyphens.")
        }
        guard let name = try fields.shortText("name") else { throw FormatError("\(fields.at("name")): is required.") }
        let author = try fields.shortText("author")
        let description = try fields.prose("description")?.trimmingWhitespace
        if let description, description.count > SpecFormat.maxDescriptionLength {
            throw FormatError("\(fields.at("description")): needs at most \(SpecFormat.maxDescriptionLength) characters, not \(description.count).")
        }
        let order = try fields.string("order").map { text throws(FormatError) in try Self.order(text, at: fields.at("order")) }
        let sign = fields.string("sign")
        if let sign, URL(fileURLWithPath: "/").file(within: sign) == nil {
            throw FormatError("\(fields.at("sign")): '\(sign)' needs to be a file in the mod's folder, or in a folder within it.")
        }
        let settings = try ModSetting.read(&fields)
        fields.finish()
        ignored.log("\(folder)/\(SpecFolders.manifest)")
        return ModManifest(
            id: id, name: name, author: author, description: description, settings: settings, order: order ?? standardOrder, sign: sign)
    }

    // `MOD200` is 200, and `MOD01` and `MOD1` are both 1. The game's own packs have a prefix of theirs, so a mod can't pass for one.
    private static func order(_ text: String, at place: String) throws(FormatError) -> Int {
        let word = text.trimmingWhitespace.uppercased()
        if word.hasPrefix("GP") { throw FormatError("\(place): '\(text)' is for a pack that comes with the game. A mod's is MOD and a number from 1 to 999, such as MOD200.") }
        let digits = word.dropFirst(3).utf8
        guard word.hasPrefix("MOD"), (1...3).contains(digits.count), digits.allSatisfy({ (0x30...0x39).contains($0) }),
            let number = Int(word.dropFirst(3)), orders.contains(number)
        else { throw FormatError("\(place): needs MOD and a number from 1 to 999, such as MOD200, not '\(text)'.") }
        return number
    }
}

/// What the player switched on and off about mods.
public struct ModSwitches: Hashable, Sendable {
    /// Whether any play at all.
    public var mods = true
    /// Whether those that play run the scripts they bring.
    public var scripts = true
    /// The mods switched off, by their folders' names.
    public var off: Set<String> = []
    /// What the player picked of each mod's settings, by its folder's name and then the setting's id. What's as the
    /// mod has it isn't here.
    public var picks: [String: [String: String]] = [:]

    public init(mods: Bool = true, scripts: Bool = true, off: Set<String> = [], picks: [String: [String: String]] = [:]) {
        (self.mods, self.scripts, self.off, self.picks) = (mods, scripts, off, picks)
    }

    /// What a mod's setting is.
    public func value(of setting: ModSetting, in folder: String) -> String { setting.value(picked: picks[folder]?[setting.id]) }

    /// Picks one of a mod's settings.
    public mutating func pick(_ value: String, for setting: ModSetting, in folder: String) {
        guard setting.allows(value) else { return }
        picks[folder, default: [:]][setting.id] = value == setting.standard ? nil : value
        if picks[folder]?.isEmpty == true { picks[folder] = nil }
    }
}

/// A mod in the mods folder, whether or not the game plays with it.
public struct InstalledMod: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case on
        /// The player switched it off, or all of them.
        case off
        /// It has a mistake, so it's left out whole; what's wrong with it.
        case skipped(String)
    }

    /// The name of its folder, which is its id if it's a mod the game can read.
    public var folder: String
    /// Nil if its `mod.xml` is missing or can't be read.
    public var info: ModManifest?
    public var state: State
    /// Whether it brings a script, on or not.
    public var hasScript = false
    /// What it adds to the game and the mods before it, when it's on.
    public var added = ModAdditions()
}

/// Reads spec files and mods from folders on disk.
public enum SpecFolders {
    public static let maxMods = 64
    public static let maxFiles = 64
    public static let maxDepth = 8
    public static let manifest = "mod.xml"
    /// The file a mod's script starts in, beside its `mod.xml`.
    public static let script = "script.lua"
    private static let scriptType = ".lua"
    /// How many other files a script may have.
    public static let maxScriptParts = 32
    /// What 0.5's mods had in its place.
    static let oldManifest = "mod.json"
    // What versions before 1.0.600 kept in `common/`, with no folders, and 0.5 before them.
    private static let oldBaseFiles = [
        "zones.json", "power.json", "services.json", "facilities.json", "infrastructure.json", "economy.json", "ordinances.json",
        "zones.xml", "power.xml", "services.xml", "facilities.xml", "infrastructure.xml", "economy.xml", "ordinances.xml", "buildings.xml", "advisors.xml", "ticker.xml",
    ]
    public static let versionStamp = "version.txt"

    /// A folder's spec files, however deep, by their paths within it, in path order: every `.xml`
    /// file but the mod's own `mod.xml`.
    public static func read(_ folder: URL) throws(FormatError) -> [SpecFile] {
        var paths: [String] = []
        let tables = ModTable.allCases.map(\.path) + ModTicker.Table.allCases.map(\.path)
        func walk(_ directory: URL, _ relative: String, depth: Int) throws(FormatError) {
            guard depth <= maxDepth else { return }
            let entries: [URL]
            do {
                entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey])
            } catch {
                throw FormatError("'\(directory.path)' could not be read: \(error.localizedDescription)")
            }
            for entry in entries {
                let name = entry.lastPathComponent
                let path = relative.isEmpty ? name : "\(relative)/\(name)"
                if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    try walk(entry, path, depth: depth + 1)
                } else if name.lowercased().hasSuffix(".cst"), !name.hasPrefix("."), !tables.contains(path) {
                    coreLog.warning("\(folder.lastPathComponent)/\(path): isn't a table this version knows, so it's ignored. It knows \(tables.joined(separator: ", ")).")
                } else if isXML(name) && path != manifest {
                    paths.append(path)
                    guard paths.count <= maxFiles else { throw FormatError("it holds more than \(maxFiles) spec files.") }
                }
            }
        }
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        try walk(folder, "", depth: 0)
        var files: [SpecFile] = []
        for path in paths.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
            files.append(SpecFile(path, try readBounded(folder.appendingPathComponent(path))))
        }
        return files
    }

    /// The files of a mod's script but the first, by the names it asks for them by: `launches.lua` is
    /// `launches`, and `people/milo.lua` is `people.milo`.
    static func scriptParts(of mod: URL) throws(FormatError) -> [String: String] {
        var parts: [String: String] = [:]
        func walk(_ directory: URL, _ names: [String]) throws(FormatError) {
            guard names.count <= maxDepth else { return }
            let entries = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let name = entry.lastPathComponent
                guard !name.hasPrefix(".") else { continue }
                if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    try walk(entry, names + [name])
                } else if name.lowercased().hasSuffix(scriptType), !(names.isEmpty && name == script) {
                    let part = (names + [String(name.dropLast(scriptType.count))]).joined(separator: ".")
                    guard name.hasSuffix(scriptType), (names + [String(name.dropLast(scriptType.count))]).allSatisfy(isScriptPartName) else {
                        coreLog.warning("\(mod.lastPathComponent)/\((names + [name]).joined(separator: "/")): no script can ask for it, so it's ignored. Its name needs letters, digits, - or _, and \(scriptType).")
                        continue
                    }
                    guard parts.count < maxScriptParts else { throw FormatError("its script has more than \(maxScriptParts) other files.") }
                    parts[part] = try readBounded(entry)
                }
            }
        }
        try walk(mod, [])
        return parts
    }

    private static func isScriptPartName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) || $0 == 0x2D || $0 == 0x5F }
    }

    /// Whether a script could ask for a file of its by this name.
    static func isScriptPart(_ name: String) -> Bool {
        name.utf8.count <= 200 && name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { isScriptPartName(String($0)) }
    }

    // Hidden files are left alone, as macOS leaves a `._zones.xml` beside a `zones.xml` it copies.
    private static func isXML(_ name: String) -> Bool { name.lowercased().hasSuffix(".xml") && !name.hasPrefix(".") }

    /// A text file's contents, refused when it's bigger than a spec file may be.
    public static func readBounded(_ file: URL, limit: Int = SpecFormat.maxFileBytes) throws(FormatError) -> String {
        let data: Data
        do {
            let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int ?? 0
            guard size <= limit else { throw FormatError("\(file.lastPathComponent) is \(size) bytes; the most is \(limit).") }
            data = try Data(contentsOf: file)
        } catch let error as FormatError {
            throw error
        } catch {
            throw FormatError("\(file.lastPathComponent) could not be read: \(error.localizedDescription)")
        }
        guard data.count <= limit else { throw FormatError("\(file.lastPathComponent) is \(data.count) bytes; the most is \(limit).") }
        guard let text = String(data: data, encoding: .utf8) else { throw FormatError("\(file.lastPathComponent) is not UTF-8 text.") }
        return text
    }

    /// Applies every valid mod in a folder, in order, on top of `start`. A mod with any problem
    /// is skipped whole, and the problems say which and why.
    public static func loadMods(_ folder: URL, onto start: CityDefinitions) -> (definitions: CityDefinitions, problems: [String]) {
        let loaded = installedMods(folder, onto: start)
        return (loaded.definitions, loaded.problems + skipped(loaded.mods))
    }

    /// Which mods were left out for a mistake, and why, for a log or the ticker.
    static func skipped(_ mods: [InstalledMod]) -> [String] {
        mods.compactMap { mod in
            if case .skipped(let problem) = mod.state { "The mod '\(mod.folder)' was skipped: \(problem)" } else { nil }
        }
    }

    /// What a folder of mods comes to.
    typealias LoadedMods = (definitions: CityDefinitions, ticker: ModTicker, mods: [InstalledMod], problems: [String])

    /// Every mod in a folder, by its `order` and then its id, and `start` with those applied that have no mistake and
    /// are switched on. The problems are the folder's own.
    static func installedMods(
        _ folder: URL, onto start: CityDefinitions, ticker startingTicker: ModTicker = ModTicker(), switches: ModSwitches = ModSwitches()
    ) -> LoadedMods {
        var (definitions, ticker) = (start, startingTicker)
        var installed: [InstalledMod] = []
        var problems: [String] = []
        guard FileManager.default.fileExists(atPath: folder.path) else { return (definitions, ticker, installed, problems) }
        var mods: [URL]
        do {
            mods = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
                .sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
        } catch {
            return (definitions, ticker, installed, ["The mods folder '\(folder.path)' could not be read: \(error.localizedDescription)"])
        }
        if mods.count > maxMods {
            problems.append("The mods folder holds \(mods.count) mods; only the first \(maxMods) by name are read.")
            mods = Array(mods.prefix(maxMods))
        }
        // One whose mod.xml can't be read goes among those that don't say.
        let read = mods.map { mod in (mod: mod, manifest: Result { () throws(FormatError) in try readManifest(mod) }) }
        func order(_ mod: (mod: URL, manifest: Result<ModManifest, FormatError>)) -> Int { (try? mod.manifest.get().order) ?? ModManifest.standardOrder }
        // They're by name already, which stays so between equals.
        let ordered = read.enumerated().sorted { (order($0.element), $0.offset) < (order($1.element), $1.offset) }.map(\.element)
        for (mod, reading) in ordered {
            let name = mod.lastPathComponent, scriptFile = mod.appendingPathComponent(script)
            let hasScript = FileManager.default.fileExists(atPath: scriptFile.path)
            var info: ModManifest?
            do throws(FormatError) {
                guard switches.mods, !switches.off.contains(name) else {
                    info = try? reading.get()
                    installed.append(InstalledMod(folder: name, info: info, state: .off, hasScript: hasScript))
                    continue
                }
                let manifest = try reading.get()
                info = manifest
                var applied = try applying(mod, to: definitions, ticker, over: GameContent.baseGameFolders.contains(name) ? .bundled : nil)
                let source = hasScript && switches.scripts ? try readBounded(scriptFile) : nil
                let parts = source == nil ? [:] : try scriptParts(of: mod)
                let added = ModAdditions(in: applied.definitions).subtracting(ModAdditions(in: definitions))
                // One with nothing but lines for the ticker or a sign leaves a city as it is, so no city keeps it. One
                // whose script is switched off is there all the same, so a city keeps what it remembers.
                if applied.definitions != definitions || hasScript || (applied.ticker == ticker && manifest.sign == nil) {
                    applied.definitions.mods.append(AppliedMod(
                        id: manifest.id, name: manifest.name, version: nil, author: manifest.author,
                        added: added, script: source, scriptParts: parts,
                        settings: Dictionary(uniqueKeysWithValues: manifest.settings.map { ($0.id, switches.value(of: $0, in: name)) })))
                }
                (definitions, ticker) = applied
                installed.append(InstalledMod(folder: name, info: info, state: .on, hasScript: hasScript, added: added))
            } catch {
                installed.append(InstalledMod(folder: name, info: info, state: .skipped(error.message), hasScript: hasScript))
            }
        }
        return (definitions, ticker, installed, problems)
    }

    /// The sign to hang under the game's on the main menu: that of the last mod that's on and has one.
    public static func sign(of mods: [InstalledMod], in folder: URL) -> URL? {
        guard let mod = mods.last(where: { $0.state == .on && $0.info?.sign != nil }), let sign = mod.info?.sign else { return nil }
        return folder.appendingPathComponent(mod.folder).file(within: sign)
    }

    /// Definitions and a ticker with a folder's spec files on top, and then the words in its tables.
    /// For a copy of one of the base game's folders, `game` is whose it is, and what the copy says
    /// just as the game does isn't the copy's.
    static func applying(
        _ folder: URL, to definitions: CityDefinitions, _ startingTicker: ModTicker, over game: BaseGame? = nil
    ) throws(FormatError) -> (definitions: CityDefinitions, ticker: ModTicker) {
        let files = try read(folder), name = folder.lastPathComponent
        var applied = try definitions.applying(files, folder: folder)
        // The lines of a copy are read apart from those there, to be told from the game's.
        var ticker = game == nil ? startingTicker : startingTicker.withoutLines
        for file in files { try ticker.apply(file, folder: name) }
        func text(_ path: String) throws(FormatError) -> String? {
            let file = folder.appendingPathComponent(path)
            return FileManager.default.fileExists(atPath: file.path) ? try readBounded(file) : nil
        }
        for table in ModTable.allCases {
            if let text = try text(table.path) { applied = try applied.worded(by: table, text, folder: name) }
        }
        var brings = Set<ModTicker.Table>()
        for table in ModTicker.Table.allCases {
            guard let text = try text(table.path) else { continue }
            try ticker.apply(table, text, folder: name)
            brings.insert(table)
        }
        if let game {
            applied = game.withoutUnchanged(applied)
            ticker = startingTicker.taking(ticker, brings: brings, over: game.toldTicker)
        }
        for trigger in ticker.triggers {
            guard let unknown = trigger.conditions.first(where: { !$0.condition.isKnown(to: applied) }) else { continue }
            throw FormatError("news '\(trigger.id)': '\(unknown.condition.rawValue)' isn't about a public service there is.")
        }
        return (applied, ticker)
    }

    static func readManifest(_ mod: URL) throws(FormatError) -> ModManifest {
        let name = mod.lastPathComponent
        let url = mod.appendingPathComponent(manifest)
        guard FileManager.default.fileExists(atPath: url.path) else {
            guard !FileManager.default.fileExists(atPath: mod.appendingPathComponent(oldManifest).path) else {
                throw FormatError("it's a JSON mod from 0.5, which City Limits doesn't read any more. A mod is XML now, with a \(manifest).")
            }
            throw FormatError("it has no \(manifest).")
        }
        let text = try readBounded(url)
        do throws(FormatError) {
            return try ModManifest.read(xml: text, folder: name)
        } catch {
            throw FormatError("\(manifest): \(error.message)")
        }
    }

    /// Whether `common/` holds the copy a build wrote, by the stamp in it.
    static func isBase(_ folder: URL, from build: String) -> Bool {
        (try? String(contentsOf: folder.appendingPathComponent(versionStamp), encoding: .utf8))?.trimmingWhitespace == build
    }

    /// Writes a copy of the base game's folders into `common/`, once for each build, by the stamp in
    /// `version.txt`. Returns whether it wrote them.
    @discardableResult
    static func refreshBase(_ folder: URL, build: String, from game: BaseGame = .bundled) throws(FormatError) -> Bool {
        let files = FileManager.default
        let stamp = folder.appendingPathComponent(versionStamp)
        if isBase(folder, from: build) { return false }
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in GameContent.baseGameFolders + [GameContent.baseGameReadme] {
                // Each goes in whole, so nothing is left of a file a version before had.
                let (new, now) = (folder.appendingPathComponent(".\(name).new"), folder.appendingPathComponent(name))
                if files.fileExists(atPath: new.path) { try files.removeItem(at: new) }
                try files.copyItem(at: game.folder.appendingPathComponent(name), to: new)
                if files.fileExists(atPath: now.path) { try files.removeItem(at: now) }
                try files.moveItem(at: new, to: now)
            }
            // The files of the versions before would only repeat these.
            for name in oldBaseFiles {
                let old = folder.appendingPathComponent(name)
                if files.fileExists(atPath: old.path) { try files.removeItem(at: old) }
            }
            // Last, so a refresh cut short is tried again next time.
            try (build + "\n").write(to: stamp, atomically: true, encoding: .utf8)
        } catch {
            throw FormatError("The base game's files could not be written to '\(folder.path)': \(error.localizedDescription)")
        }
        return true
    }

    /// The base game with what was changed in its folders in `common/`, not counted as a mod. A
    /// problem skips them all, and the game plays with its own.
    static func loadBase(_ folder: URL, game: BaseGame = .bundled) -> (definitions: CityDefinitions, ticker: ModTicker, problems: [String]) {
        var (definitions, ticker) = (game.definitions, game.ticker)
        do throws(FormatError) {
            for name in GameContent.baseGameFolders {
                do throws(FormatError) {
                    (definitions, ticker) = try applying(folder.appendingPathComponent(name), to: definitions, ticker, over: game)
                } catch {
                    throw FormatError("\(name): \(error.message)")
                }
            }
        } catch {
            return (game.definitions, game.ticker, ["The base game's files in '\(folder.path)' were skipped: \(error.message)"] + strays(in: folder))
        }
        return (definitions, ticker, strays(in: folder))
    }

    // What isn't the game's in `common/`. Before 1.0.600, a spec file put there was read.
    private static func strays(in folder: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted().compactMap { name in
            let isMod = !GameContent.baseGameFolders.contains(name) && FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).appendingPathComponent(manifest).path)
            return isXML(name) || isMod ? "'\(name)' in '\(folder.path)' isn't the base game's, so it's left out. A change of your own goes in the Mods folder" : nil
        }
    }
}
