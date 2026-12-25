import Foundation

/// A mod's `mod.xml`: who the mod is.
public struct ModManifest: Hashable, Sendable {
    public var id: String
    public var name: String
    /// Who made it, if the mod says.
    public var author: String?
    public var description: String?

    /// What a mod's `requires` may name: `scripts`, for one that's no use without its script.
    static let extensions: Set<String> = ["scripts"]

    /// Reads a mod's `mod.xml`, which must name the folder it's in.
    public static func read(xml text: String, folder: String) throws(FormatError) -> ModManifest {
        let ignored = IgnoredParts()
        var fields = try XMLFields.root(XMLTag.parse(text), "mod", extensions: extensions, ignored: ignored)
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
        fields.finish()
        ignored.log("\(folder)/\(SpecFolders.manifest)")
        return ModManifest(id: id, name: name, author: author, description: description)
    }
}

/// A mod's script, as its file has it. The core only reads it, and `citylimits-scripts` runs it.
public struct ModScript: Hashable, Sendable {
    /// The one file it's in, beside the mod's `mod.xml`.
    public static let file = "script.lua"

    /// The mod's id and name.
    public var mod: String
    public var name: String
    public var source: String

    public init(mod: String, name: String, source: String) { (self.mod, self.name, self.source) = (mod, name, source) }
}

/// A mod in the mods folder, whether or not the game plays with it.
public struct InstalledMod: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case on
        /// The player switched it off.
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
}

/// Reads spec files and mods from folders on disk.
public enum SpecFolders {
    public static let maxMods = 64
    public static let maxFiles = 64
    public static let maxDepth = 8
    public static let manifest = "mod.xml"
    /// What 0.5's mods had in its place, and the files 0.5 kept in `common/`.
    static let oldManifest = "mod.json"
    private static let oldBaseFiles = ["zones.json", "power.json", "services.json", "facilities.json", "infrastructure.json", "economy.json", "ordinances.json"]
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
                } else if name.lowercased().hasSuffix(".lua"), !name.hasPrefix("."), path != ModScript.file {
                    coreLog.warning("\(folder.lastPathComponent)/\(path): isn't run. A mod has one script, \(ModScript.file), beside its \(manifest).")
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

    /// Applies every valid mod in a folder, in id order, on top of `start`. A mod with any problem
    /// is skipped whole, and the problems say which and why.
    public static func loadMods(_ folder: URL, onto start: CityDefinitions) -> (definitions: CityDefinitions, problems: [String]) {
        let loaded = installedMods(folder, onto: start, off: [])
        return (loaded.definitions, loaded.problems + skipped(loaded.mods))
    }

    /// Which mods were left out for a mistake, and why, for a log or the ticker.
    static func skipped(_ mods: [InstalledMod]) -> [String] {
        mods.compactMap { mod in
            if case .skipped(let problem) = mod.state { "The mod '\(mod.folder)' was skipped: \(problem)" } else { nil }
        }
    }

    /// What a folder of mods comes to. The scripts are those of the mods that were applied.
    typealias LoadedMods = (definitions: CityDefinitions, ticker: ModTicker, scripts: [ModScript], mods: [InstalledMod], problems: [String])

    /// Every mod in a folder, in id order, and `start` with those applied that have no mistake and
    /// aren't in `off`, which names them by folder. The problems are the folder's own.
    static func installedMods(
        _ folder: URL, onto start: CityDefinitions, ticker startingTicker: ModTicker = ModTicker(), off: Set<String>
    ) -> LoadedMods {
        var (definitions, ticker) = (start, startingTicker)
        var installed: [InstalledMod] = []
        var scripts: [ModScript] = []
        var problems: [String] = []
        guard FileManager.default.fileExists(atPath: folder.path) else { return (definitions, ticker, scripts, installed, problems) }
        var mods: [URL]
        do {
            mods = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
                .sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
        } catch {
            return (definitions, ticker, scripts, installed, ["The mods folder '\(folder.path)' could not be read: \(error.localizedDescription)"])
        }
        if mods.count > maxMods {
            problems.append("The mods folder holds \(mods.count) mods; only the first \(maxMods) by name are read.")
            mods = Array(mods.prefix(maxMods))
        }
        for mod in mods {
            let name = mod.lastPathComponent, scriptFile = mod.appendingPathComponent(ModScript.file)
            let hasScript = FileManager.default.fileExists(atPath: scriptFile.path)
            var info: ModManifest?
            do throws(FormatError) {
                guard !off.contains(name) else {
                    info = try? readManifest(mod)
                    installed.append(InstalledMod(folder: name, info: info, state: .off, hasScript: hasScript))
                    continue
                }
                let manifest = try readManifest(mod)
                info = manifest
                var applied = try applying(mod, to: definitions, ticker)
                let script = hasScript ? ModScript(mod: manifest.id, name: manifest.name, source: try readBounded(scriptFile)) : nil
                // One with nothing but lines for the ticker leaves a city as it is, so no city keeps it.
                if applied.definitions != definitions || applied.ticker == ticker || hasScript {
                    applied.definitions.mods.append(AppliedMod(
                        id: manifest.id, name: manifest.name, version: nil, author: manifest.author,
                        added: ModAdditions(in: applied.definitions).subtracting(ModAdditions(in: definitions))))
                }
                (definitions, ticker) = applied
                if let script { scripts.append(script) }
                installed.append(InstalledMod(folder: name, info: info, state: .on, hasScript: hasScript))
            } catch {
                installed.append(InstalledMod(folder: name, info: info, state: .skipped(error.message), hasScript: hasScript))
            }
        }
        return (definitions, ticker, scripts, installed, problems)
    }

    /// Definitions and a ticker with a folder's spec files on top, and then the words in its tables.
    private static func applying(
        _ folder: URL, to definitions: CityDefinitions, _ ticker: ModTicker
    ) throws(FormatError) -> (definitions: CityDefinitions, ticker: ModTicker) {
        let files = try read(folder), name = folder.lastPathComponent
        var (applied, ticker) = (try definitions.applying(files, folder: folder), ticker)
        for file in files { try ticker.apply(file, folder: name) }
        func text(_ path: String) throws(FormatError) -> String? {
            let file = folder.appendingPathComponent(path)
            return FileManager.default.fileExists(atPath: file.path) ? try readBounded(file) : nil
        }
        for table in ModTable.allCases {
            if let text = try text(table.path) { applied = try applied.worded(by: table, text, folder: name) }
        }
        for table in ModTicker.Table.allCases {
            if let text = try text(table.path) { try ticker.apply(table, text, folder: name) }
        }
        for trigger in ticker.triggers {
            guard let unknown = trigger.conditions.first(where: { !$0.condition.isKnown(to: applied) }) else { continue }
            throw FormatError("news '\(trigger.id)': '\(unknown.condition.rawValue)' isn't about a public service there is.")
        }
        return (applied, ticker)
    }

    private static func readManifest(_ mod: URL) throws(FormatError) -> ModManifest {
        let name = mod.lastPathComponent
        let url = mod.appendingPathComponent(manifest)
        guard FileManager.default.fileExists(atPath: url.path) else {
            guard !FileManager.default.fileExists(atPath: mod.appendingPathComponent(oldManifest).path) else {
                throw FormatError("it's a JSON mod from 0.5, which CityLimits doesn't read any more. A mod is XML now, with a \(manifest).")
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

    /// Writes the base game's spec files into `common/`, once for each build, by the stamp in
    /// `version.txt`. Returns whether it wrote them.
    @discardableResult
    public static func refreshBase(_ folder: URL, build: String) throws(FormatError) -> Bool {
        let stamp = folder.appendingPathComponent(versionStamp)
        if let written = try? String(contentsOf: stamp, encoding: .utf8), written.trimmingWhitespace == build { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for file in CityDefinitions.base.specFiles() + [ModTicker.gamesFile] {
                try file.text.write(to: folder.appendingPathComponent(file.name), atomically: true, encoding: .utf8)
            }
            // The JSON files of the versions before would only repeat the XML ones.
            for name in oldBaseFiles {
                let old = folder.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: old.path) { try FileManager.default.removeItem(at: old) }
            }
            // Last, so a refresh cut short is tried again next time.
            try (build + "\n").write(to: stamp, atomically: true, encoding: .utf8)
        } catch {
            throw FormatError("The base game's files could not be written to '\(folder.path)': \(error.localizedDescription)")
        }
        return true
    }

    /// The base game with its `common/` files applied, not counted as a mod. A problem skips the
    /// whole folder, and the game plays with its own numbers.
    public static func loadBase(_ folder: URL) -> (definitions: CityDefinitions, ticker: ModTicker, problem: String?) {
        do throws(FormatError) {
            let applied = try applying(folder, to: .base, ModTicker())
            return (applied.definitions, applied.ticker, nil)
        } catch {
            return (.base, ModTicker(), "The base game's files in '\(folder.path)' were skipped: \(error.message)")
        }
    }
}
