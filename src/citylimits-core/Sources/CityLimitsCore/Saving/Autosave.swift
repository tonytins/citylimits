import Foundation

/// When a city autosaves and where to: every 15 minutes it's open, into one of up to two files
/// beside the city's own, the oldest taking the next save.
public struct Autosave: Sendable {
    public static let intervalSeconds = 15.0 * 60
    /// The most autosaves of cities with one name, whichever city's they are.
    static let mostNamed = 50
    private static let marker = " (autosave"

    /// Seconds the city has been open since the last autosave was due.
    public private(set) var openSeconds = 0.0

    public init() {}

    /// Counts a frame's time, and says when an autosave is due. Paused time counts, since a paused
    /// city can be built on, but not time with a window holding it; a time that isn't a number of
    /// seconds is ignored.
    public mutating func advance(_ seconds: Double, held: Bool) -> Bool {
        guard !held, seconds.isFinite, seconds >= 0 else { return false }
        openSeconds += seconds
        guard openSeconds >= Self.intervalSeconds else { return false }
        openSeconds = 0
        return true
    }

    /// An autosave's file name: the city's own, marked as an autosave, and numbered from the
    /// second. Returns nil for a name a city can't have, or a slot that doesn't exist.
    public static func fileName(for cityName: String, slot: Int, extension: String = CityFiles.fileExtension) -> String? {
        guard (1...mostNamed).contains(slot),
            let own = CityFiles.fileName(for: cityName, extension: `extension`)
        else { return nil }
        let stem = String(own.dropLast(`extension`.count + 1))
        return "\(stem)\(marker)\(slot == 1 ? ")" : " \(slot))").\(`extension`)"
    }

    /// Where a city's next autosave goes: a name that's free until the city has as many as `slots`,
    /// and then its oldest. A file that another city wrote, or that can't be read to tell, is left
    /// alone, whatever the two are called. Throws when no name is left.
    public static func nextFile(in folder: URL, for city: CitySimulation, slots: Int) throws(FormatError) -> URL {
        var own: [URL] = []
        var free: URL?
        for slot in 1...mostNamed {
            guard let name = fileName(for: city.name, slot: slot) else { continue }
            let file = folder.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: file.path) {
                free = free ?? file
            } else if CityFiles.isCity(city, in: file) {
                own.append(file)
            }
        }
        func modified(_ file: URL) -> Date {
            (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        if own.count >= max(1, slots), let oldest = own.min(by: { modified($0) < modified($1) }) { return oldest }
        guard let free else { throw FormatError("\(mostNamed) other cities called \(city.name) have autosaves.") }
        return free
    }

    public static func isAutosave(_ file: URL) -> Bool {
        file.deletingPathExtension().lastPathComponent.contains(marker)
    }

    /// The city's own file an autosave stands beside.
    public static func cityFile(for autosave: URL) -> URL {
        let name = autosave.deletingPathExtension().lastPathComponent
        let stem = name.range(of: marker, options: .backwards).map { String(name[..<$0.lowerBound]) } ?? name
        return autosave.deletingLastPathComponent().appendingPathComponent(stem).appendingPathExtension(autosave.pathExtension)
    }
}

extension CitySimulation {
    /// Whether saving is held off: while a disaster is under way, or anything burns, a save would
    /// keep the city mid-disaster, so neither the player nor the autosave saves until it's over.
    public var holdsSaving: Bool { !disastersUnderWay.isEmpty }
}
