import CityLimitsCore
import CityLimitsNetwork
import Foundation

/// A region that's played alone has its cities at dates of their own, and one whose players share
/// it has one clock. Going from the first to the second, the cities that are behind catch up.
extension Region {
    /// How far apart a region's cities are, if they have to catch up before they share a clock. It
    /// looks at the files alone, so it's quick, and nil for a folder that can't be read.
    public static func datesApart(_ folder: URL) -> ClosedRange<Int>? {
        guard let basics = try? Basics(of: folder), basics.hasOwnDates else { return nil }
        let cities = folder.appendingPathComponent(citiesName)
        let steps = basics.size.quarters.compactMap { CityJournal.lastStep(cities.appendingPathComponent($0.rawValue)) }
        guard let first = steps.min(), let last = steps.max(), first < last else { return nil }
        return first...last
    }

    /// Runs the cities that are behind up to the one furthest along, with no disasters, and
    /// returns where the region is kept as it was. The copy is a region of its own, with an id and a
    /// host's key of its own, so the two can't be taken for each other and both can be played.
    /// Stopped partway, the region still has its cities, some of them further along.
    @discardableResult
    public static func bringTogether(_ folder: URL, definitions: CityDefinitions, warn: @escaping (String) -> Void) throws(FormatError) -> URL {
        let folder = folder.standardizedFileURL
        guard datesApart(folder) != nil else { throw FormatError("The cities of \(folder.path) aren't at different dates.") }
        let copy = try copyApart(folder, definitions: definitions)
        let region = try Region(opening: folder, definitions: definitions, isAlone: true, warn: warn)
        for city in region.cities where city.city.tickCount < region.step {
            if !city.city.randomDisasters.isEmpty { _ = try region.perform(.setDisasters([]), in: city.id) }
            while city.city.tickCount < region.step {
                try region.run(steps: min(region.step - city.city.tickCount, CityCalendar.stepsPerYear), in: city.id)
            }
        }
        try region.save()
        var basics = try Basics(of: folder)
        basics.hasOwnDates = false
        try basics.write(to: folder)
        return copy
    }

    // Copies a region beside itself, under a name nothing there has.
    private static func copyApart(_ folder: URL, definitions: CityDefinitions) throws(FormatError) -> URL {
        let lock = try FolderLock(folder.appendingPathComponent(lockName))
        defer { withExtendedLifetime(lock) {} }
        let (name, beside, manager) = (folder.lastPathComponent, folder.deletingLastPathComponent(), FileManager.default)
        // Still hidden if this is stopped partway, and made again the next time.
        let new = beside.appendingPathComponent(".\(name).offline")
        do {
            if manager.fileExists(atPath: new.path) { try manager.removeItem(at: new) }
            try manager.copyItem(at: folder, to: new)
            for left in [lockName, RegionHost.identityName] where manager.fileExists(atPath: new.appendingPathComponent(left).path) {
                try manager.removeItem(at: new.appendingPathComponent(left))
            }
            var basics = try Basics(of: new)
            basics.id = UUID()
            try basics.write(to: new)
            // Its invites were to the other one.
            var book = try HostBook.open(in: new, of: basics.size)
            book.invitations = []
            if book != HostBook() { try book.keep(in: new) }
            let definitions = try RegionRules.kept(in: folder)?.definitions ?? definitions
            for quarter in basics.size.quarters {
                let city = new.appendingPathComponent(citiesName).appendingPathComponent(quarter.rawValue)
                if manager.fileExists(atPath: city.path) { try CityJournal.renewID(city, definitions: definitions) }
            }
            var copy = beside.appendingPathComponent("\(name) (offline)")
            var number = 1
            while manager.fileExists(atPath: copy.path) {
                number += 1
                copy = beside.appendingPathComponent("\(name) (offline \(number))")
            }
            try manager.moveItem(at: new, to: copy)
            return copy
        } catch {
            try? manager.removeItem(at: new)
            throw FormatError("The region couldn't be copied, so it's as it was: \((error as? FormatError)?.message ?? error.localizedDescription)")
        }
    }
}
