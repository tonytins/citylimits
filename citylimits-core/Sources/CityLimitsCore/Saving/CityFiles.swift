import CityLimitsFiles
import Foundation

/// A saved city as the Load Game list shows it, read without loading the city.
public struct SavedCitySummary: Hashable, Sendable {
    public var file: URL
    public var name: String
    public var date: GameDate
    public var population: Int
    public var funds: Int
    public var saved: Date
    /// Whether it's listed by its file's name alone, as it can't be read. Reading it says why.
    public var isUnreadable = false
    /// Whether it came with the game.
    public var isBuiltIn = false
}

/// The city files, by extension. `.ctyx` is the city file, a Micropolis city with CityLimits'
/// parts after it, and the one the game saves. `.cty` is the Micropolis city alone, and `.ctyf`
/// either's JSON mirror, which isn't opened. A challenge's city is in its `.scn`.
public enum CityFiles {
    public static let fileExtension = "ctyx"
    public static let maxListed = 200
    /// More than any city's file comes to, so a bigger one isn't read.
    public static let maxBytes = CityContainer.maxBytes
    /// The folder beside a city's file that keeps what was there when a city is saved over
    /// one that can't be read. Load Game doesn't look in it.
    public static let oldSavesFolder = "Old saves"

    /// The cities that come with the game. They're read and never written: a city opened from one is
    /// the player's own from then on, and saved with theirs.
    public static let builtInFolder = (Bundle.module.resourceURL ?? Bundle.module.bundleURL).appendingPathComponent("Cities")

    // MARK: Writing

    /// The city as its file. Throws when the file can't hold it, as for a map of another size,
    /// and during a disaster.
    public static func bytes(_ city: CitySimulation) throws(FormatError) -> [UInt8] { try city.file().encoded() }

    /// The city as Micropolis opens it, and as `.cty` files hold it.
    public static func micropolisBytes(_ city: CitySimulation) throws(FormatError) -> [UInt8] { try CityBody.micropolis(city).encoded() }

    // MARK: Reading

    /// Reads a city from its file. `fileName` is the city's name if the file holds none.
    public static func read(bytes: [UInt8], fileName: String = "", definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        try CitySimulation.open(CityContainer.read(bytes, as: .city), fileName: fileName, definitions: definitions)
    }

    // MARK: Files

    /// Whether a file holds this city, as it is now or was, by its id. False for a file that isn't
    /// there or can't be read, and for one from before cities had ids.
    public static func isCity(_ city: CitySimulation, in file: URL) -> Bool {
        guard let container = try? CityContainer.read(DiskFile.read(file), as: .city), let contents = try? CityBoxes.read(container),
            case .string(let id)? = contents.values["city"]?.field("id")
        else { return false }
        return UUID(uuidString: id) == city.id
    }

    /// Reads a city from a file, by its extension.
    public static func read(_ file: URL, definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        let type = file.pathExtension.lowercased()
        guard !CityContainer.olderExtensions.contains(type) else { throw CityContainer.older }
        let bytes = try DiskFile.read(file)
        switch type {
        case fileExtension: return try read(bytes: bytes, fileName: file.deletingPathExtension().lastPathComponent, definitions: definitions)
        case CityMirror.fileExtension:
            throw FormatError("The file is a city file as JSON, for looking into. 'citylimits-converter' makes it a city again.")
        case ChallengeFile.fileExtension:
            return try CitySimulation.open(CityContainer.read(bytes, as: .challenge), fileName: file.deletingPathExtension().lastPathComponent, definitions: definitions)
        case MicropolisImport.fileExtension:
            return try MicropolisImport.read(bytes, name: file.deletingPathExtension().lastPathComponent, definitions: definitions)
        default: throw FormatError("\(file.lastPathComponent) isn't a city file.")
        }
    }

    /// Writes a city to a file in the format its extension names. It's written to a temporary
    /// file first, which then takes the file's place, so a failure leaves the save before it.
    /// A file it takes the place of that can't be read here, which another version may open, is
    /// first copied to `Old saves`, and the copy returned. An autosave's is only when it's from
    /// before this version, as the next would replace any other anyway.
    @discardableResult
    public static func write(_ city: CitySimulation, to file: URL) throws(FormatError) -> URL? {
        switch file.pathExtension.lowercased() {
        case fileExtension: return try replaceKeeping(file, with: bytes(city))
        case MicropolisImport.fileExtension: try replace(file, with: micropolisBytes(city))
        default: throw FormatError("\(file.lastPathComponent) isn't a city file.")
        }
        return nil
    }

    /// Replaces a city's or a challenge's file, first copying one there that can't be read here.
    static func replaceKeeping(_ file: URL, with bytes: [UInt8]) throws(FormatError) -> URL? {
        let kept = try isWorthKeeping(file) ? keep(file) : nil
        try replace(file, with: bytes)
        return kept
    }

    private static func isWorthKeeping(_ file: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        if Autosave.isAutosave(file) { return (try? CityContainer.isEarly(DiskFile.read(file))) ?? false }
        if file.pathExtension.lowercased() == ChallengeFile.fileExtension { return (try? ScenarioLoader.load(file)) == nil }
        return (try? readable(file, saved: .now)) == nil
    }

    // Copies a file before it's replaced, under a name no copy there has. A copy that can't be made
    // stops the save, so the file is never lost.
    private static func keep(_ file: URL) throws(FormatError) -> URL {
        let folder = file.deletingLastPathComponent().appendingPathComponent(oldSavesFolder)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try copy(file, to: folder, as: file.deletingPathExtension().lastPathComponent)
        } catch {
            throw FormatError("\(file.lastPathComponent) wasn't saved, since the old file couldn't be copied to \(oldSavesFolder): \(error.localizedDescription)")
        }
    }

    /// Copies a file into a folder under a name, with a number after it when that's taken.
    static func copy(_ file: URL, to folder: URL, as stem: String) throws -> URL {
        var copy = folder.appendingPathComponent("\(stem).\(file.pathExtension)")
        var number = 2
        while FileManager.default.fileExists(atPath: copy.path) {
            copy = folder.appendingPathComponent("\(stem) \(number).\(file.pathExtension)")
            number += 1
        }
        try FileManager.default.copyItem(at: file, to: copy)
        return copy
    }

    /// Writes a file whole or not at all, as `DiskFile` does.
    public static func replace(_ file: URL, with bytes: [UInt8]) throws(FormatError) { try DiskFile.replace(file, with: bytes) }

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
    /// be read is listed by its name, since a player would miss it. The built-in ones are marked.
    public static func list(_ folder: URL) -> [SavedCitySummary] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return []
        }
        let cities = files
            .filter { ([fileExtension, MicropolisImport.fileExtension] + CityContainer.olderExtensions).contains($0.pathExtension.lowercased()) }
            .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
        if cities.count > maxListed { coreLog.warning("\(folder.path) has \(cities.count) cities, and only the newest \(maxListed) are listed") }
        let isBuiltIn = folder == builtInFolder
        return cities.prefix(maxListed).map { file, saved in
            var city = summary(file, saved: saved)
            city.isBuiltIn = isBuiltIn
            return city
        }
    }

    private static func summary(_ file: URL, saved: Date) -> SavedCitySummary {
        do throws(FormatError) {
            return try readable(file, saved: saved)
        } catch {
            return SavedCitySummary(
                file: file, name: file.deletingPathExtension().lastPathComponent, date: CityCalendar.date(at: 0), population: 0, funds: 0,
                saved: saved, isUnreadable: true)
        }
    }

    private static func readable(_ file: URL, saved: Date) throws(FormatError) -> SavedCitySummary {
        guard !CityContainer.olderExtensions.contains(file.pathExtension.lowercased()) else { throw CityContainer.older }
        let fileName = file.deletingPathExtension().lastPathComponent
        let bytes = try DiskFile.read(file)
        if file.pathExtension.lowercased() == MicropolisImport.fileExtension {
            // An import is listed by what it would open as, which means importing it.
            let city = try MicropolisImport.read(bytes, name: fileName).city
            return SavedCitySummary(file: file, name: city.name, date: city.date, population: city.census.cityPopulation, funds: city.treasury.funds, saved: saved)
        }
        let found = try CitySimulation.summary(CityContainer.read(bytes, as: .city), fileName: fileName)
        return SavedCitySummary(file: file, name: found.name, date: CityCalendar.date(at: found.cityTime), population: found.population, funds: found.funds, saved: saved)
    }
}
