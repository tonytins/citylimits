import CityLimitsCore
import Foundation

/// A city's folder in a region: its last save, and the log of what happened to it since. The two
/// share a number that goes up with each save, as in `3.ctyx` and `3.log`. A save's log is there
/// before the save is, so stopping at any point leaves a pair to open.
final class CityJournal {
    private static let logExtension = "log"
    /// More than a log comes to between saves, so a damaged one isn't read for good.
    private static let maxLogBytes = 64 * 1024 * 1024
    // What only scripts that remember a lot come to.
    private static let longLogBytes = 8 * 1024 * 1024

    let folder: URL
    /// The step the last save was made at.
    private(set) var savedStep: Int
    /// Which save it is, from 1.
    private(set) var number: Int
    private var log: FileHandle

    private init(folder: URL, number: Int, savedStep: Int, log: FileHandle) {
        (self.folder, self.number, self.savedStep, self.log) = (folder, number, savedStep, log)
    }

    deinit { try? log.close() }

    private static func file(_ number: Int, _ type: String, in folder: URL) -> URL {
        folder.appendingPathComponent("\(number).\(type)")
    }

    // The numbers of the files of a type, lowest first.
    private static func numbers(_ type: String, in folder: URL) throws(FormatError) -> [Int] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: folder.path)
                .filter { $0.hasSuffix(".\(type)") }.compactMap { Int($0.dropLast(type.count + 1)) }.sorted()
        } catch {
            throw FormatError("\(folder.path) couldn't be read: \(error.localizedDescription)")
        }
    }

    /// Whether the folder holds a city, and not what's left of a founding that was interrupted.
    static func holdsCity(_ folder: URL) throws(FormatError) -> Bool {
        try !numbers(CityFiles.fileExtension, in: folder).isEmpty
    }

    /// The step a city got to, from the end of its log, without opening the city. Nil when its
    /// folder holds none that can be read.
    static func lastStep(_ folder: URL) -> Int? {
        guard let number = try? numbers(CityFiles.fileExtension, in: folder).last, let log = try? Data(contentsOf: file(number, logExtension, in: folder)) else { return nil }
        // A line without its end was cut short.
        guard let whole = log.lastIndex(of: UInt8(ascii: "\n")), let line = log[..<whole].split(separator: UInt8(ascii: "\n")).last else { return nil }
        return Int(String(decoding: line.prefix { $0 != UInt8(ascii: " ") }, as: UTF8.self))
    }

    /// Makes the city in a copied folder one of its own. Its log goes on from the same save, as an
    /// id is no part of what a checksum covers.
    static func renewID(_ folder: URL, definitions: CityDefinitions) throws(FormatError) {
        guard let number = try numbers(CityFiles.fileExtension, in: folder).last else { return }
        let save = file(number, CityFiles.fileExtension, in: folder)
        let city = try CityFiles.read(save, definitions: definitions).city
        city.renewID()
        try CityFiles.replace(save, with: try CityFiles.bytes(city))
    }

    // MARK: Writing

    /// Starts a city's folder with its first save.
    static func start(_ city: CitySimulation, in folder: URL) throws(FormatError) -> CityJournal {
        let log = try write(city, as: 1, in: folder)
        return CityJournal(folder: folder, number: 1, savedStep: city.tickCount, log: log)
    }

    /// Saves the city and starts a new log after it. Throws with the last pair still in use.
    func save(_ city: CitySimulation) throws(FormatError) {
        let next = try Self.write(city, as: number + 1, in: folder)
        try? log.close()
        (log, number, savedStep) = (next, number + 1, city.tickCount)
        removeOlder()
    }

    // Writes a new pair, the log first, and returns the log open at its end.
    private static func write(_ city: CitySimulation, as number: Int, in folder: URL) throws(FormatError) -> FileHandle {
        let bytes = try CityFiles.bytes(city)
        // The log will be replayed on what the save opens as, so it has to be the city that runs.
        guard try CityFiles.read(bytes: bytes, definitions: city.definitions).city.checksum() == city.checksum() else {
            throw FormatError("The save wouldn't open as the same city.")
        }
        let logFile = file(number, logExtension, in: folder)
        try CityFiles.replace(logFile, with: Array(CommandLog(of: city).text().utf8))
        let log = try openAtEnd(logFile)
        try CityFiles.replace(file(number, CityFiles.fileExtension, in: folder), with: bytes)
        return log
    }

    private static func openAtEnd(_ file: URL) throws(FormatError) -> FileHandle {
        do {
            let handle = try FileHandle(forUpdating: file)
            try handle.seekToEnd()
            return handle
        } catch {
            throw FormatError("\(file.path) couldn't be opened: \(error.localizedDescription)")
        }
    }

    // A pair left behind does no harm, as the newest is the one opened.
    private func removeOlder() {
        for type in [CityFiles.fileExtension, Self.logExtension] {
            for old in (try? Self.numbers(type, in: folder)) ?? [] where old < number {
                try? FileManager.default.removeItem(at: Self.file(old, type, in: folder))
            }
        }
    }

    /// Whether the log is so long that the city should be saved, however little time has gone by.
    var isLong: Bool { (try? log.offset()) ?? 0 > Self.longLogBytes }

    /// Adds a command the city took, and waits for it to be on the disk unless it's one that would
    /// be given again anyway.
    func add(_ command: CityCommand, at step: Int, synchronize: Bool = true) throws(FormatError) {
        try add([.command(command)], at: step, synchronize: synchronize)
    }

    /// Adds what happened at one step in one go, so stopping leaves all of it or none.
    func add(_ entries: [CommandLog.Entry], at step: Int, synchronize: Bool) throws(FormatError) {
        try append(entries.map { CommandLog.line($0, at: step) }.joined(separator: "\n"), synchronize: synchronize)
    }

    /// Adds the city's checksum, which also says how far it ran, and returns it.
    @discardableResult
    func mark(_ city: CitySimulation) throws(FormatError) -> UInt64 {
        let checksum = city.checksum()
        try append(CommandLog.line(.checksum(checksum), at: city.tickCount), synchronize: false)
        return checksum
    }

    private func append(_ line: String, synchronize: Bool) throws(FormatError) {
        do {
            try log.write(contentsOf: Data((line + "\n").utf8))
            if synchronize { try log.synchronize() }
        } catch {
            throw FormatError("\(Self.file(number, Self.logExtension, in: folder).path) couldn't be written: \(error.localizedDescription)")
        }
    }

    // MARK: Reading

    /// The last save and the log, as they are on the disk, without what scripts remember in the log.
    func contents() throws(FormatError) -> (save: Data, log: Data) {
        do {
            return (
                try Data(contentsOf: Self.file(number, CityFiles.fileExtension, in: folder)),
                CommandLog.withoutMemories(try Data(contentsOf: Self.file(number, Self.logExtension, in: folder))))
        } catch {
            throw FormatError("\(folder.path) couldn't be read: \(error.localizedDescription)")
        }
    }

    /// Opens a city as it was when its folder was last written, however the server stopped.
    static func open(_ folder: URL, definitions: CityDefinitions, warn: (String) -> Void) throws(FormatError) -> (journal: CityJournal, city: CitySimulation) {
        guard let number = try numbers(CityFiles.fileExtension, in: folder).last else { throw FormatError("There's no city in \(folder.path).") }
        let save = file(number, CityFiles.fileExtension, in: folder)
        let loaded: LoadedCity
        do throws(FormatError) {
            loaded = try CityFiles.read(save, definitions: definitions)
        } catch {
            throw FormatError("\(save.path): \(error.message)")
        }
        for note in loaded.notes { warn("\(folder.lastPathComponent): \(note)") }

        let logFile = file(number, logExtension, in: folder)
        guard FileManager.default.fileExists(atPath: logFile.path) else {
            warn("\(folder.lastPathComponent): \(logFile.lastPathComponent) is missing, so the city opens from its last save, with every disaster on.")
            return (CityJournal(folder: folder, number: number, savedStep: loaded.city.tickCount, log: try write(loaded.city, as: number, in: folder)), loaded.city)
        }
        let savedStep = loaded.city.tickCount
        let log = try openAtEnd(logFile)
        do {
            guard try log.offset() <= UInt64(maxLogBytes) else { throw FormatError("It's bigger than \(maxLogBytes / (1024 * 1024)) MB.") }
            try log.seek(toOffset: 0)
            let bytes = try log.readToEnd() ?? Data()
            // Stopping partway through a line leaves it without its end. It was never answered.
            let whole = bytes.lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? 0
            if whole < bytes.count { try log.truncate(atOffset: UInt64(whole)) }
            try log.seekToEnd()
            guard let text = String(validating: bytes[..<whole], as: UTF8.self) else { throw FormatError("It isn't text.") }
            let played = try CommandLog(text: text)
            // The region's rules were changed since it was saved, which its checksum covers.
            if played.isFresh, played.startStep == savedStep, played.startChecksum != loaded.city.checksum() {
                for case (_, .command(let command)) in played.entries { loaded.city.perform(command) }
                try? log.close()
                return (CityJournal(folder: folder, number: number, savedStep: savedStep, log: try write(loaded.city, as: number, in: folder)), loaded.city)
            }
            try played.replay(on: loaded.city)
        } catch {
            let reason = (error as? FormatError)?.message ?? error.localizedDescription
            throw FormatError(
                "\(logFile.path) can't be replayed: \(reason) Another version of City Limits, or other mods, may have written it. Move it away to open the city from its last save, without what came after.")
        }
        let journal = CityJournal(folder: folder, number: number, savedStep: savedStep, log: log)
        journal.removeOlder()
        return (journal, loaded.city)
    }
}
