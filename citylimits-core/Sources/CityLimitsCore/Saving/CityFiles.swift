import Foundation
import Logging

/// A saved city as the Load Game list shows it, read without loading the city.
public struct SavedCitySummary: Hashable, Sendable {
    public var file: URL
    public var name: String
    public var date: GameDate
    public var population: Int
    public var funds: Int
    public var saved: Date
    /// Whether it's a save from 0.5 or early 0.6, listed by its file's name alone, since it can't
    /// be opened.
    public var isOld = false
}

/// The city files, by extension. `.ctyx` is the city file, a Micropolis city with CityLimits'
/// parts after it, and the one the game saves. `.cty` is the Micropolis city alone, and `.ctyf`
/// either's JSON mirror, which isn't opened. A challenge's city is in its `.scn`.
///
/// The 2.0 saves of 0.5 and early 0.6 aren't read any more, but they're known for what they are:
/// a `.ctyx` or a `.cl` that starts with `CLCITY`, and a `.fcl` or a `.ctyf` that isn't a mirror.
public enum CityFiles {
    public static let fileExtension = "ctyx"
    public static let mirrorExtension = "ctyf"
    private static let oldExtensions = ["cl", "fcl"]
    public static let maxListed = 200
    /// The folder beside a city's file that keeps a 2.0 save when the city is saved over it. Load
    /// Game doesn't look in it.
    public static let oldSavesFolder = "Old saves"

    private static let oldMagic = Array("CLCITY".utf8)
    private static let oldSave = FormatError(
        "It was saved by 0.5 or an early 0.6, in a format CityLimits doesn't read any more. Open it in 0.6 and save it there, and it opens here.")

    // MARK: Writing

    /// The city as its file. Throws when the file can't hold it, as for a map of another size,
    /// and during a disaster.
    public static func bytes(_ city: CitySimulation) throws(FormatError) -> [UInt8] { try city.file().encoded() }

    /// The city as Micropolis opens it, and as `.cty` files hold it.
    public static func micropolisBytes(_ city: CitySimulation) throws(FormatError) -> [UInt8] { try CityBody.body(of: city).encoded() }

    /// Everything the city is, as text, at any size. No file is written as it: it tells whether a
    /// city has changed, and puts one back after a test.
    public static func snapshot(_ city: CitySimulation) -> String { city.capture().text() }

    /// The city a snapshot was taken of.
    public static func restore(snapshot: String, definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        try CitySimulation.restore(JSON.parse(snapshot), definitions: definitions)
    }

    static func appendUInt32(_ value: UInt32, to bytes: inout [UInt8]) {
        for shift in stride(from: 24, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: value >> UInt32(shift))) }
    }

    static func readUInt32(_ bytes: [UInt8], _ at: Int) -> UInt32 {
        bytes[at..<(at + 4)].reduce(0) { $0 << 8 | UInt32($1) }
    }

    // MARK: Reading

    static var tooBig: FormatError {
        FormatError("The file is bigger than \(CitySaveFormat.maxBytes / (1024 * 1024)) MB, so it isn't a city CityLimits saved.")
    }

    /// Reads a city from its file. `fileName` is the city's name if the file holds none.
    public static func read(bytes: [UInt8], fileName: String = "", definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        try CitySimulation.open(CityContainer.read(bytes, as: .city), fileName: fileName, definitions: definitions)
    }

    // Whether a city's file is a 2.0 save, by how it starts, or, for JSON, by its not being a mirror.
    private static func isOldSave(_ file: URL, _ bytes: [UInt8]) -> Bool {
        let type = file.pathExtension.lowercased()
        if oldExtensions.contains(type) { return true }
        if type == fileExtension { return bytes.starts(with: oldMagic) }
        guard type == mirrorExtension, let value = try? JSON.parse(String(decoding: bytes, as: UTF8.self)) else { return false }
        return !CityMirror.isMirror(value)
    }

    // MARK: Files

    /// Reads a city from a file, by its extension.
    public static func read(_ file: URL, definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        let bytes = try readBytes(file)
        guard !isOldSave(file, bytes) else { throw oldSave }
        switch file.pathExtension.lowercased() {
        case fileExtension: return try read(bytes: bytes, fileName: file.deletingPathExtension().lastPathComponent, definitions: definitions)
        case mirrorExtension:
            throw FormatError("The file is a city file as JSON, for looking into. 'citylimits convert' makes it a city again.")
        case ChallengeFile.fileExtension:
            return try CitySimulation.open(CityContainer.read(bytes, as: .challenge), fileName: file.deletingPathExtension().lastPathComponent, definitions: definitions)
        case MicropolisImport.fileExtension: return try MicropolisImport.read(bytes, name: file.deletingPathExtension().lastPathComponent)
        default: throw FormatError("\(file.lastPathComponent) isn't a city file.")
        }
    }

    /// Writes a city to a file in the format its extension names. It's written to a temporary
    /// file first, which then takes the file's place, so a failure leaves the save before it.
    /// A 2.0 save it takes the place of, which only an older version can open, is first copied to
    /// `Old saves`, and the copy returned; an autosave's isn't, as the next would replace it anyway.
    @discardableResult
    public static func write(_ city: CitySimulation, to file: URL) throws(FormatError) -> URL? {
        let data: [UInt8]
        switch file.pathExtension.lowercased() {
        case fileExtension: data = try bytes(city)
        case MicropolisImport.fileExtension: data = try micropolisBytes(city)
        default: throw FormatError("\(file.lastPathComponent) isn't a city file.")
        }
        let kept = file.pathExtension.lowercased() == fileExtension && !Autosave.isAutosave(file) ? try keepOldSave(file) : nil
        try replace(file, with: data)
        return kept
    }

    // Copies a 2.0 save about to be replaced, under a name no copy there has. A copy that can't
    // be made stops the save, so the old file is never lost.
    private static func keepOldSave(_ file: URL) throws(FormatError) -> URL? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            let handle = try FileHandle(forReadingFrom: file)
            let start = try handle.read(upToCount: oldMagic.count)
            try handle.close()
            guard let start, start.starts(with: oldMagic) else { return nil }
            let folder = file.deletingLastPathComponent().appendingPathComponent(oldSavesFolder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let stem = file.deletingPathExtension().lastPathComponent
            var copy = folder.appendingPathComponent(file.lastPathComponent)
            var number = 2
            while FileManager.default.fileExists(atPath: copy.path) {
                copy = folder.appendingPathComponent("\(stem) \(number).\(file.pathExtension)")
                number += 1
            }
            try FileManager.default.copyItem(at: file, to: copy)
            return copy
        } catch {
            throw FormatError("\(file.lastPathComponent) wasn't saved, since the old file couldn't be copied to \(oldSavesFolder): \(error.localizedDescription)")
        }
    }

    /// Writes a city or a challenge file as another kind, by the extension of each: a `.ctyx` or a
    /// `.scn`, the JSON mirror of either as a `.ctyf`, or a `.cty`. A `.ctyx`, a `.scn`, or a
    /// mirror is converted as it is, with the parts this version doesn't know; a `.cty` is opened
    /// and saved, and a scenario in XML with the city it starts from. Returns what there is to say
    /// about it. `file` is replaced if it's there, a 2.0 save as `write` replaces one.
    public static func convert(_ source: URL, to file: URL, definitions: CityDefinitions = .base) throws(FormatError) -> [String] {
        let kind = file.pathExtension.lowercased()
        guard [fileExtension, ChallengeFile.fileExtension, mirrorExtension, MicropolisImport.fileExtension].contains(kind) else {
            throw FormatError("\(file.lastPathComponent): a file is converted to a .\(fileExtension), a .\(ChallengeFile.fileExtension), a .\(mirrorExtension), or a .\(MicropolisImport.fileExtension).")
        }
        let (container, notes) = try container(source, definitions)
        switch kind {
        case mirrorExtension:
            try replace(file, with: Array(CityMirror.json(container, shapes: CityBoxes.shapes(of: container.kind)).text().utf8))
        case MicropolisImport.fileExtension:
            try replace(file, with: container.body.encoded())
        case ChallengeFile.fileExtension:
            guard container.kind == .challenge else { throw FormatError("\(source.lastPathComponent) is a city, not a challenge. The scenario editor gives a city goals.") }
            _ = try ScenarioLoader.read(container, file: file)
            try replace(file, with: container.encoded())
        default:
            guard container.kind == .city else { throw FormatError("\(source.lastPathComponent) is a challenge, not a city.") }
            // A mirror may have been changed by hand, so it has to open before it's a city again.
            let opened = try CitySimulation.open(container, fileName: "", definitions: definitions)
            let kept = try keepOldSave(file)
            try replace(file, with: container.encoded())
            return (notes.isEmpty ? opened.notes : notes) + (kept.map { ["The old save is kept as \(oldSavesFolder)/\($0.lastPathComponent)."] } ?? [])
        }
        return notes
    }

    // A file as a container, and what opening it said if it had to be opened to make one.
    private static func container(_ source: URL, _ definitions: CityDefinitions) throws(FormatError) -> (CityContainer, notes: [String]) {
        let type = source.pathExtension.lowercased()
        if type == ScenarioLoader.fileExtension || type == ScenarioLoader.oldFileExtension {
            let scenario = try ScenarioLoader.load(source)
            let opened = try ScenarioRunner.open(scenario)
            return (try ChallengeFile.container(scenario, city: opened.city), opened.notes)
        }
        let data = try readBytes(source)
        if type == ChallengeFile.fileExtension { return (try CityContainer.read(data, as: .challenge), []) }
        guard !isOldSave(source, data) else { throw oldSave }
        if type == fileExtension { return (try CityContainer.read(data, as: .city), []) }
        if type == mirrorExtension {
            return (try CityMirror.file(JSON.parse(String(decoding: data, as: UTF8.self)), shapes: CityBoxes.shapes(of: .challenge)), [])
        }
        let loaded = try read(source, definitions: definitions)
        return (try loaded.city.file(), loaded.notes)
    }

    /// Writes bytes to a temporary file beside `file`, which then takes its place in one step, so
    /// a failure leaves what was there before, a power cut's included. The folder is made if it's
    /// missing.
    public static func replace(_ file: URL, with bytes: [UInt8]) throws(FormatError) {
        let temporary = file.appendingPathExtension("tmp")
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(bytes).write(to: temporary)
            // On the disk before it takes the file's place, or a power cut could leave it empty.
            let handle = try FileHandle(forUpdating: temporary)
            defer { try? handle.close() }
            try handle.synchronize()
            // rename replaces the file in one step; FileManager's replaceItemAt fails on Linux.
            guard rename(temporary.path, file.path) == 0 else {
                throw FormatError(String(cString: strerror(errno)))
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            let reason = (error as? FormatError)?.message ?? error.localizedDescription
            throw FormatError("\(file.lastPathComponent) couldn't be saved: \(reason)")
        }
    }

    static func readBytes(_ file: URL, limit: Int = CitySaveFormat.maxBytes) throws(FormatError) -> [UInt8] {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            if let size = attributes[.size] as? Int, size > limit {
                throw FormatError("\(file.lastPathComponent) is bigger than \(limit / (1024 * 1024)) MB, so it isn't a city CityLimits saved.")
            }
            return Array(try Data(contentsOf: file))
        } catch let error as FormatError {
            throw error
        } catch {
            guard FileManager.default.fileExists(atPath: file.path) else { throw FormatError("There's no city at \(file.path).") }
            throw FormatError("\(file.path) couldn't be read: \(error.localizedDescription)")
        }
    }

    /// The file a city is saved under: its name, with characters a file name can't hold as
    /// underscores. Returns nil for a name a city can't have.
    public static func fileName(for cityName: String, extension: String = fileExtension) -> String? {
        guard CitySimulation.isValidName(cityName) else { return nil }
        let invalid = Set("<>:\"/\\|?*")
        var safe = String(cityName.trimmingWhitespace.map { invalid.contains($0) || $0.isASCII && $0.asciiValue! < 0x20 ? "_" : $0 })
        // Windows refuses a name ending in a dot or a space, and a few device names outright.
        while let last = safe.last, last == "." || last == " " { safe.removeLast() }
        let stem = safe.split(separator: ".").first.map { $0.uppercased() } ?? ""
        let reserved = ["CON", "PRN", "AUX", "NUL"].contains(stem)
            || (stem.count == 4 && (stem.hasPrefix("COM") || stem.hasPrefix("LPT")) && stem.last!.isNumber)
        if safe.isEmpty || reserved { safe = "_" + safe }
        return "\(safe).\(`extension`)"
    }

    /// The cities in a folder, newest first, as the Load Game list shows them. A file that can't
    /// be read isn't listed, unless it's an old save, which a player would miss.
    public static func list(_ folder: URL) -> [SavedCitySummary] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return []
        }
        let cities = files
            .filter { ([fileExtension, mirrorExtension, MicropolisImport.fileExtension] + oldExtensions).contains($0.pathExtension.lowercased()) }
            .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .prefix(maxListed)
        return cities.compactMap { file, saved in summary(file, saved: saved) }
    }

    private static func summary(_ file: URL, saved: Date) -> SavedCitySummary? {
        let bytes: [UInt8]
        do throws(FormatError) {
            bytes = try readBytes(file)
        } catch {
            coreLog.warning("Load Game leaves out \(file.lastPathComponent): \(error.message)")
            return nil
        }
        do throws(FormatError) {
            return try summary(file, bytes, saved: saved)
        } catch {
            coreLog.warning("Load Game leaves out \(file.lastPathComponent): \(error.message)")
            return nil
        }
    }

    private static func summary(_ file: URL, _ bytes: [UInt8], saved: Date) throws(FormatError) -> SavedCitySummary {
        let fileName = file.deletingPathExtension().lastPathComponent
        guard !isOldSave(file, bytes) else {
            return SavedCitySummary(file: file, name: fileName, date: CityCalendar.date(at: 0), population: 0, funds: 0, saved: saved, isOld: true)
        }
        if file.pathExtension.lowercased() == MicropolisImport.fileExtension {
            // An import is listed by what it would open as, which means importing it.
            let city = try MicropolisImport.read(bytes, name: fileName).city
            return SavedCitySummary(file: file, name: city.name, date: city.date, population: city.census.cityPopulation, funds: city.treasury.funds, saved: saved)
        }
        guard file.pathExtension.lowercased() == fileExtension else {
            throw FormatError("it's a city file as JSON, for looking into.")
        }
        let found = try CitySimulation.summary(CityContainer.read(bytes, as: .city), fileName: fileName)
        return SavedCitySummary(file: file, name: found.name, date: CityCalendar.date(at: found.cityTime), population: found.population, funds: found.funds, saved: saved)
    }
}
