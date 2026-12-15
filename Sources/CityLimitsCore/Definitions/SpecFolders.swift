import Foundation

/// A mod's `mod.xml`, or the `mod.json` of one made before XML: who the mod is.
public struct ModManifest: Hashable, Sendable {
    public var id: String
    public var name: String
    public var version: String?
    public var description: String?

    /// Reads a mod's `mod.xml`, which must name the folder it's in.
    public static func read(xml text: String, folder: String) throws(FormatError) -> ModManifest {
        let ignored = IgnoredParts()
        var fields = try XMLFields.root(XMLTag.parse(text), "mod", ignored: ignored)
        let manifest = try read(&fields, folder: folder, version: nil)
        ignored.log("\(folder)/\(SpecFolders.manifest)")
        return manifest
    }

    /// Reads a mod's `mod.json`, which must name the folder it's in.
    public static func read(json text: String, folder: String) throws(FormatError) -> ModManifest {
        var fields = try JSONFields(JSON.parse(text), at: "")
        _ = try FormatVersion.read(&fields, reader: SpecFormat.version)
        let version = try fields.string("version")?.trimmingWhitespace
        if let version, !(1...SpecFormat.maxVersionLength).contains(version.count) {
            throw FormatError("version: needs 1 to \(SpecFormat.maxVersionLength) characters, not \(version.count).")
        }
        return try read(&fields, folder: folder, version: version)
    }

    private static func read<F: FieldSource>(_ fields: inout F, folder: String, version: String?) throws(FormatError) -> ModManifest {
        let id = try fields.requiredString("id")
        guard SpecFormat.isValidId(id), id == folder else {
            throw FormatError("\(fields.at("id")): '\(id)' must be the mod's folder name, '\(folder)', in lowercase letters, digits, and single hyphens.")
        }
        let name = try fields.requiredString("name").trimmingWhitespace
        guard (1...SpecFormat.maxNameLength).contains(name.count) else {
            throw FormatError("\(fields.at("name")): needs 1 to \(SpecFormat.maxNameLength) characters, not \(name.count).")
        }
        let description = try fields.prose("description")?.trimmingWhitespace
        if let description, description.count > SpecFormat.maxDescriptionLength {
            throw FormatError("\(fields.at("description")): needs at most \(SpecFormat.maxDescriptionLength) characters, not \(description.count).")
        }
        try fields.finish(noun: "mod.json has")
        return ModManifest(id: id, name: name, version: version, description: description)
    }
}

/// Reads spec files and mods from folders on disk.
public enum SpecFolders {
    public static let maxMods = 64
    public static let maxFiles = 64
    public static let maxDepth = 8
    public static let manifest = "mod.xml"
    public static let oldManifest = "mod.json"
    public static let versionStamp = "version.txt"

    /// A folder's spec files, however deep, by their paths within it, in path order: every `.xml`
    /// file but the mod's own `mod.xml`, or, with `json`, the JSON files named for what they hold.
    public static func read(_ folder: URL, json: Bool = false) throws(FormatError) -> [SpecFile] {
        var paths: [String] = []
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
                } else if json ? SpecFormat.fileNames.contains(name.lowercased()) : isXML(name) && path != manifest {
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
    /// is skipped whole, and the problems say which and why. A mod with a `mod.xml` is read as XML
    /// alone, so one can keep its JSON files beside it for older versions.
    public static func loadMods(_ folder: URL, onto start: CityDefinitions) -> (definitions: CityDefinitions, problems: [String]) {
        var definitions = start
        var problems: [String] = []
        guard FileManager.default.fileExists(atPath: folder.path) else { return (definitions, problems) }
        var mods: [URL]
        do {
            mods = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
                .sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
        } catch {
            return (definitions, ["The mods folder '\(folder.path)' could not be read: \(error.localizedDescription)"])
        }
        if mods.count > maxMods {
            problems.append("The mods folder holds \(mods.count) mods; only the first \(maxMods) by name are read.")
            mods = Array(mods.prefix(maxMods))
        }
        for mod in mods {
            let name = mod.lastPathComponent
            do throws(FormatError) {
                let (info, files) = try readMod(mod)
                var applied = try definitions.applying(files, folder: mod)
                applied.mods.append(AppliedMod(id: info.id, name: info.name, version: info.version))
                definitions = applied
            } catch {
                problems.append("The mod '\(name)' was skipped: \(error.message)")
            }
        }
        return (definitions, problems)
    }

    private static func readMod(_ mod: URL) throws(FormatError) -> (ModManifest, [SpecFile]) {
        let name = mod.lastPathComponent
        for (file, json) in [(manifest, false), (oldManifest, true)] {
            let url = mod.appendingPathComponent(file)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let text = try readBounded(url)
            let info: ModManifest
            do throws(FormatError) {
                info = json ? try ModManifest.read(json: text, folder: name) : try ModManifest.read(xml: text, folder: name)
            } catch {
                throw FormatError("\(file): \(error.message)")
            }
            return (info, try read(mod, json: json))
        }
        throw FormatError("it has no \(manifest).")
    }

    /// Writes the base game's spec files into `common/`, once for each build, by the stamp in
    /// `version.txt`. Returns whether it wrote them.
    @discardableResult
    public static func refreshBase(_ folder: URL, build: String) throws(FormatError) -> Bool {
        let stamp = folder.appendingPathComponent(versionStamp)
        if let written = try? String(contentsOf: stamp, encoding: .utf8), written.trimmingWhitespace == build { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for file in CityDefinitions.base.specFiles() {
                try file.text.write(to: folder.appendingPathComponent(file.name), atomically: true, encoding: .utf8)
            }
            // The JSON files of the versions before would only repeat the XML ones.
            for name in SpecFormat.fileNames {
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
    public static func loadBase(_ folder: URL) -> (definitions: CityDefinitions, problem: String?) {
        do throws(FormatError) {
            let files = try read(folder)
            return (try CityDefinitions.base.applying(files.isEmpty ? try read(folder, json: true) : files, folder: folder), nil)
        } catch {
            return (.base, "The base game's files in '\(folder.path)' were skipped: \(error.message)")
        }
    }
}
