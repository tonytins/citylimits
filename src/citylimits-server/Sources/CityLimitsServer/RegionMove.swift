import CityLimitsCore
import Foundation

/// A version 1 region, where each city has land of its own. Its cities can't be put
/// side by side, so it moves to new land: everything but the maps goes with it.
extension Region {
    /// Whether a folder holds a region that needs `moveToNewLand` before it opens.
    public static func needsNewLand(_ folder: URL) -> Bool {
        guard let basics = try? Basics(of: folder) else { return false }
        return basics.seed == nil
    }

    /// Moves a region to new land, and returns where the old one is kept. The date,
    /// the host's settings and identity, the players, and each city's name, mayor, funds, taxes,
    /// funding, and ordinances carry over. What was built doesn't, so a city has at least what a
    /// new one starts with. The old region is only renamed, and not before the new one is whole.
    @discardableResult
    public static func moveToNewLand(_ folder: URL, land: RegionLand, definitions: CityDefinitions, warn: @escaping (String) -> Void) throws(FormatError) -> URL {
        let basics = try Basics(of: folder)
        guard basics.seed == nil else { throw FormatError("The cities of \(folder.path) already share a land.") }
        let folder = folder.standardizedFileURL
        let lock = try FolderLock(folder.appendingPathComponent(lockName))
        defer { withExtendedLifetime(lock) {} }
        let name = folder.lastPathComponent
        let beside = folder.deletingLastPathComponent()
        // Still hidden if this is stopped partway, and made again the next time.
        let new = beside.appendingPathComponent(".\(name).new-land")
        if FileManager.default.fileExists(atPath: new.path) { try files { try FileManager.default.removeItem(at: new) } }
        try create(at: new, year: basics.year, land: land)
        do throws(FormatError) {
            try settle(new, from: folder, definitions: definitions, warn: warn)
        } catch {
            try? FileManager.default.removeItem(at: new)
            throw error
        }

        var old = beside.appendingPathComponent("\(name) (old land)")
        var number = 1
        while FileManager.default.fileExists(atPath: old.path) {
            number += 1
            old = beside.appendingPathComponent("\(name) (old land \(number))")
        }
        try files { try FileManager.default.moveItem(at: folder, to: old) }
        do throws(FormatError) {
            try files { try FileManager.default.moveItem(at: new, to: folder) }
        } catch {
            try? FileManager.default.moveItem(at: old, to: folder)
            throw error
        }
        return old
    }

    private static func settle(_ new: URL, from old: URL, definitions: CityDefinitions, warn: @escaping (String) -> Void) throws(FormatError) {
        let region = try Region(opening: new, definitions: definitions, warn: warn)
        let cities = try ownLandCities(old, most: region.land.size.count, definitions: definitions, warn: warn)
        region.step = cities.map(\.city.tickCount).max() ?? region.step
        var quarters: [String: RegionLand.Quarter] = [:]
        for ((id, city), quarter) in zip(cities, region.land.size.quarters) {
            quarters[id] = quarter
            let budget = city.budget
            let orders: [CityCommand] = [
                .setTaxRate(budget.taxRate), .setFunding(roads: budget.roadFunding, fire: budget.fireFunding, police: budget.policeFunding),
                .setDisasters(city.randomDisasters),
            ] + city.ordinances.enacted.map { .setOrdinance($0, enacted: true) }
            try region.found(quarter, name: city.name, funds: max(city.treasury.funds, definitions.economy.startingFunds), orders: orders)
        }

        var book = try HostBook.open(in: old, of: region.land.size)
        for index in book.players.indices { book.players[index].city = book.players[index].city.flatMap { quarters[$0]?.rawValue } }
        if book != HostBook() { try book.keep(in: new) }
        let identity = old.appendingPathComponent(RegionHost.identityName)
        if FileManager.default.fileExists(atPath: identity.path) {
            try files { try FileManager.default.copyItem(at: identity, to: new.appendingPathComponent(RegionHost.identityName)) }
        }
    }

    // The cities of a version 1 region, in the order of their folders' names.
    private static func ownLandCities(_ folder: URL, most: Int, definitions: CityDefinitions, warn: (String) -> Void) throws(FormatError) -> [(id: String, city: CitySimulation)] {
        let folder = folder.appendingPathComponent(citiesName)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        var names: [String] = []
        try files { names = try FileManager.default.contentsOfDirectory(atPath: folder.path) }
        var cities: [(id: String, city: CitySimulation)] = []
        for id in names.sorted() where SpecFormat.isValidId(id) {
            let cityFolder = folder.appendingPathComponent(id)
            guard try CityJournal.holdsCity(cityFolder) else { continue }
            cities.append((id, try CityJournal.open(cityFolder, definitions: definitions, warn: warn).city))
        }
        guard cities.count <= most else { throw FormatError("\(folder.path) holds \(cities.count) cities, and a region has room for \(most).") }
        return cities
    }

    private static func files(_ work: () throws -> Void) throws(FormatError) {
        do { try work() } catch { throw FormatError("The region couldn't be moved: \(error.localizedDescription)") }
    }
}
