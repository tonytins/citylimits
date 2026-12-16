import CityLimitsCore
import Foundation

/// A city in a region, under the id its folder is named by.
public struct RegionCity {
    public let id: String
    public let city: CitySimulation
    let journal: CityJournal

    /// The step the city's last save was made at.
    public var savedStep: Int { journal.savedStep }
}

/// A region: cities that run on one clock, kept in a folder. Every command a city takes is on the
/// disk before `perform` returns, and the steps between need no writing down, as the city runs
/// them again the same way. So a region opens as it was, however it stopped, or at worst with the
/// last steps nobody did anything in to run again.
public final class Region {
    public static let maxCities = 4
    /// The most steps one `run` takes.
    public static let maxSteps = CommandLog.maxSteps
    static let formatName = "citylimits-region"
    static let formatVersion = 1
    private static let fileName = "region.json"
    private static let lockName = "lock"
    private static let citiesName = "cities"

    public let folder: URL
    /// The year the region began in.
    public let year: Int
    /// The region's cities, in the order of their ids.
    public private(set) var cities: [RegionCity] = []
    /// The step every city is at, counted from 1900.
    public private(set) var step: Int

    let definitions: CityDefinitions
    private let warn: (String) -> Void
    private let lock: FolderLock
    // Why nothing more can be written, once something couldn't be.
    private(set) var failure: FormatError?
    /// Told a city's checksum every month, as it's written down.
    var onChecksum: ((_ id: String, _ step: Int, _ checksum: UInt64) -> Void)?

    public var date: GameDate { CityCalendar.date(at: step / CityCalendar.stepsPerCount) }

    // MARK: Opening

    /// Starts a region with no cities in a folder that isn't a region yet.
    public static func create(at folder: URL, year: Int = CityCalendar.startYear) throws(FormatError) {
        try JSONFields.check(year, in: CityCalendar.startYear...CityCalendar.latestStartYear, at: "year")
        let file = folder.appendingPathComponent(fileName)
        guard !FileManager.default.fileExists(atPath: file.path) else { throw FormatError("There's already a region at \(folder.path).") }
        let contents = JSON.object([("format", .string(formatName)), ("version", .int(formatVersion)), ("year", .int(year))])
        try CityFiles.replace(file, with: Array(contents.text().utf8))
    }

    /// The folders of the regions kept in a folder, in the order of their names.
    public static func folders(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map(folder.appendingPathComponent).filter {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent(fileName).path)
        }
    }

    /// Opens a region, with its cities as they were when it stopped. `warn` hears what its host
    /// should know, such as a mod that's missing.
    public init(opening folder: URL, definitions: CityDefinitions, warn: @escaping (String) -> Void) throws(FormatError) {
        let file = folder.appendingPathComponent(Self.fileName)
        guard let data = try? Data(contentsOf: file) else { throw FormatError("There's no region at \(folder.path).") }
        do throws(FormatError) {
            var fields = try JSONFields(JSON.parse(String(decoding: data, as: UTF8.self)), at: "")
            guard try fields.string("format") == Self.formatName else { throw FormatError("It isn't a CityLimits region.") }
            let version = try fields.requiredInt("version", in: 1...Int.max)
            guard version == Self.formatVersion else {
                throw FormatError("It's a version \(version) region, and this CityLimits reads version \(Self.formatVersion). Open it in a newer one.")
            }
            year = try fields.requiredInt("year", in: CityCalendar.startYear...CityCalendar.latestStartYear)
        } catch {
            throw FormatError("\(file.path): \(error.message)")
        }
        lock = try FolderLock(folder.appendingPathComponent(Self.lockName))
        (self.folder, self.definitions, self.warn) = (folder, definitions, warn)
        step = (year - CityCalendar.startYear) * CityCalendar.stepsPerYear

        let names = (try? FileManager.default.contentsOfDirectory(atPath: citiesFolder.path)) ?? []
        for id in names.sorted() where SpecFormat.isValidId(id) {
            let cityFolder = citiesFolder.appendingPathComponent(id)
            guard try CityJournal.holdsCity(cityFolder) else {
                warn("\(id): its folder holds no save, so it's left out.")
                continue
            }
            let (journal, city) = try CityJournal.open(cityFolder, definitions: definitions, warn: warn)
            cities.append(RegionCity(id: id, city: city, journal: journal))
        }
        guard cities.count <= Self.maxCities else { throw FormatError("\(folder.path) holds \(cities.count) cities, and a region has at most \(Self.maxCities).") }
        // The clock is as far as any city got, and the others run up to it.
        step = cities.map(\.city.tickCount).max() ?? step
        for city in cities where city.city.tickCount < step {
            city.city.run(steps: step - city.city.tickCount)
            try city.journal.mark(city.city)
        }
    }

    private var citiesFolder: URL { folder.appendingPathComponent(Self.citiesName) }

    // MARK: Playing

    /// The city with an id.
    public func city(_ id: String) throws(FormatError) -> RegionCity {
        guard let city = cities.first(where: { $0.id == id }) else { throw FormatError("There's no city '\(id)' in the region.") }
        return city
    }

    /// Founds a city on new land. It begins in January of the region's year and catches up to the
    /// clock, with nothing on it yet and no disasters until it has.
    public func found(_ id: String, name: String, seed: Int32) throws(FormatError) {
        if let failure { throw failure }
        guard SpecFormat.isValidId(id) else { throw FormatError("'\(id)' isn't a city's id, which is lowercase letters, digits, and single hyphens.") }
        guard !cities.contains(where: { $0.id == id }) else { throw FormatError("There's already a city '\(id)' in the region.") }
        guard cities.count < Self.maxCities else { throw FormatError("The region is full, with \(Self.maxCities) cities.") }
        guard CitySimulation.isValidName(name) else {
            throw FormatError("A city's name is 1 to \(CitySimulation.maxNameLength) characters, with no control characters.")
        }
        guard date.year <= CityCalendar.latestStartYear else { throw FormatError("No city can be founded after \(CityCalendar.latestStartYear).") }
        let city = CitySimulation(map: TerrainGenerator.generate(seed: seed), seed: seed, definitions: definitions, startYear: date.year)
        city.perform(.rename(name))
        let disasters = city.randomDisasters
        city.perform(.setDisasters([]))
        city.run(steps: step - city.tickCount)
        city.perform(.setDisasters(disasters))
        let journal = try CityJournal.start(city, in: citiesFolder.appendingPathComponent(id))
        cities.append(RegionCity(id: id, city: city, journal: journal))
        cities.sort { $0.id < $1.id }
    }

    /// An id for a new city that no other has, after its name as far as that goes.
    func freeID(for name: String) -> String {
        let parts = name.lowercased().unicodeScalars.split { !("a"..."z").contains($0) && !("0"..."9").contains($0) }
        let start = parts.isEmpty ? "city" : parts.map { String($0) }.joined(separator: "-")
        var (id, number) = (start, 1)
        while cities.contains(where: { $0.id == id }) {
            number += 1
            id = "\(start)-\(number)"
        }
        return id
    }

    /// Has a city do what its player asked, at the step the clock is at.
    public func perform(_ command: CityCommand, in id: String) throws(FormatError) -> CommandResult {
        if let failure { throw failure }
        let city = try city(id)
        let result = city.city.perform(command)
        if result.wasTaken {
            try writing { () throws(FormatError) in try city.journal.add(command, at: step) }
        }
        return result
    }

    /// Runs every city a number of steps. Each writes down its checksum every month, and is saved
    /// every year, or once it's calm again after that. `mark` writes down where a run ended.
    public func run(steps: Int) throws(FormatError) {
        if let failure { throw failure }
        try JSONFields.check(steps, in: 0...Self.maxSteps, at: "steps")
        guard !cities.isEmpty else { throw FormatError("The region has no cities to run.") }
        let end = step + steps
        while step < end {
            let month = (step / CityCalendar.stepsPerMonth + 1) * CityCalendar.stepsPerMonth
            let next = min(month, end)
            for city in cities {
                city.city.run(steps: next - step)
                guard next == month else { continue }
                try mark(city)
                if next - city.savedStep >= CityCalendar.stepsPerYear, !city.city.holdsSaving { save(city) }
            }
            step = next
        }
    }

    /// Writes down how far the cities have run, between the marks of each month.
    public func mark() throws(FormatError) {
        if let failure { throw failure }
        for city in cities { try mark(city) }
    }

    private func mark(_ city: RegionCity) throws(FormatError) {
        var checksum: UInt64 = 0
        try writing { () throws(FormatError) in checksum = try city.journal.mark(city.city) }
        onChecksum?(city.id, city.city.tickCount, checksum)
    }

    /// A city as a player joins it: its last save, and the log of what happened since.
    func contents(of id: String) throws(FormatError) -> (save: Data, log: Data) { try city(id).journal.contents() }

    /// Saves every city that isn't in a disaster, and returns the ids of the ones that weren't
    /// saved. Those keep their last save and their log, which open as the same city.
    @discardableResult
    public func save() throws(FormatError) -> [String] {
        if let failure { throw failure }
        var unsaved: [String] = []
        for city in cities where city.city.holdsSaving || !save(city) {
            try mark(city)
            unsaved.append(city.id)
        }
        return unsaved
    }

    // A save that fails leaves the last one and its log in use, so the city is still kept.
    @discardableResult
    private func save(_ city: RegionCity) -> Bool {
        do throws(FormatError) {
            try city.journal.save(city.city)
            return true
        } catch {
            warn("\(city.id) wasn't saved, and keeps its last save and its log: \(error.message)")
            return false
        }
    }

    // A log with something missing can't be added to, so nothing more happens in the region once
    // one can't be written. Opened again, it's as it was before that.
    private func writing(_ write: () throws(FormatError) -> Void) throws(FormatError) {
        do throws(FormatError) {
            try write()
        } catch {
            let stopped = FormatError("The region has stopped, to be opened again once it can be written: \(error.message)")
            failure = stopped
            throw stopped
        }
    }
}

/// Keeps a second server out of a folder. The system lets go of it however the program ends.
private final class FolderLock {
    private let descriptor: Int32

    init(_ file: URL) throws(FormatError) {
        descriptor = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw FormatError("\(file.path) couldn't be opened: \(String(cString: strerror(errno)))") }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let reason = errno
            close(descriptor)
            throw FormatError(reason == EWOULDBLOCK ? "Another server has the region open." : "\(file.path) couldn't be locked: \(String(cString: strerror(reason)))")
        }
    }

    deinit { close(descriptor) }
}
