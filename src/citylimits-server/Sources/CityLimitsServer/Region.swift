import CityLimitsCore
import CityLimitsNetwork
import CityLimitsScripts
import Foundation

/// A city in a region, in its quarter of the land.
public struct RegionCity {
    public let quarter: RegionLand.Quarter
    public let city: CitySimulation
    let journal: CityJournal

    /// What the city is called by, and its folder: its quarter.
    public var id: String { quarter.rawValue }

    /// The step the city's last save was made at.
    public var savedStep: Int { journal.savedStep }
}

/// A region: cities that share one land, kept in a folder. They run on one clock, or, for someone
/// who plays it alone, one at a time, each with a date of its own. Every command a
/// city takes is on the disk before `perform` returns, and the steps between need no writing down,
/// as the city runs them again the same way. So a region opens as it was, however it stopped, or at
/// worst with the last steps nobody did anything in to run again.
public final class Region {
    /// The most steps one `run` takes.
    public static let maxSteps = CommandLog.maxSteps
    static let formatName = "citylimits-region"
    static let formatVersion = 4
    static let fileName = "region.json"
    static let landName = "land.txt"
    static let lockName = "lock"
    static let citiesName = "cities"

    public let folder: URL
    /// Which region this is, whatever its folder is called. A copy has one of its own.
    public let id: UUID
    /// Whether each city has its own date, and runs while the others wait, as in a region from before
    /// 0.9.703 that was played alone. It's only opened so to bring its cities together or change its rules.
    public let isAlone: Bool
    /// The year the region began in.
    public let year: Int
    /// The land the cities share.
    public let land: RegionLand
    /// The region's cities, in the order of their quarters.
    public private(set) var cities: [RegionCity] = []
    /// The step every city is at, counted from 1900, or the furthest any is when each has its own.
    public internal(set) var step: Int

    /// What the region is called: its folder's name, as far as it can be a name.
    public var name: String {
        let name = String(folder.lastPathComponent.prefix(CitySimulation.maxNameLength)).trimmingCharacters(in: .whitespacesAndNewlines)
        return CitySimulation.isValidName(name) ? name : "Region"
    }

    let definitions: CityDefinitions
    /// Its rules as a file, for its players to read.
    let rules: String
    private let art: ArtCache
    private let artNames: Set<String>
    private let warn: (String) -> Void
    private let lock: FolderLock
    // Why nothing more can be written, once something couldn't be.
    private(set) var failure: FormatError?
    /// Told a city's checksum every month, as it's written down.
    var onChecksum: ((_ id: String, _ step: Int, _ checksum: UInt64) -> Void)?
    /// Told what a city has heard of the others.
    var onTold: ((_ id: String, _ step: Int, _ command: CityCommand) -> Void)?
    /// Told what comes of the cities' scripts, and first of what came of them as the region opened.
    var onScripts: ((_ id: String, _ news: CityScripts.News) -> Void)? {
        didSet {
            guard let onScripts else { return }
            for (id, news) in untoldNews { onScripts(id, news) }
            untoldNews = []
        }
    }
    private var untoldNews: [(id: String, news: CityScripts.News)] = []
    private static let mostUntoldNews = 500

    // Each city's mods' scripts, by its quarter.
    private var scripts: [RegionLand.Quarter: CityScripts] = [:]
    // What a city's scripts have done since it was last written down.
    private var scripted: [CommandLog.Entry] = []
    // What scripts did that the city next door has yet to hear of.
    private var untoldOrders: [(command: CityCommand, city: RegionCity)] = []

    public var date: GameDate { CityCalendar.date(at: step / CityCalendar.stepsPerCount) }

    // MARK: Opening

    /// Starts a region with no cities, on land that stays as it is, in a folder that isn't a region yet.
    public static func create(at folder: URL, year: Int = CityCalendar.startYear, land: RegionLand) throws(FormatError) {
        try JSONFields.check(year, in: CityCalendar.startYear...CityCalendar.latestStartYear, at: "year")
        let file = folder.appendingPathComponent(fileName)
        guard !FileManager.default.fileExists(atPath: file.path) else { throw FormatError("There's already a region at \(folder.path).") }
        // First, so that there's no region without its land.
        try CityFiles.replace(folder.appendingPathComponent(landName), with: Array(land.text.utf8))
        try Basics(id: UUID(), year: year, size: land.size, seed: land.seed, keepsLand: true, hasOwnDates: false).write(to: folder)
    }

    /// The folders of the regions kept in a folder, in the order of their names.
    public static func folders(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        // One that begins with a dot is still being made.
        return names.filter { !$0.hasPrefix(".") }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map(folder.appendingPathComponent).filter {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent(fileName).path)
        }
    }

    /// Opens a region, with its cities as they were when it stopped. It runs on the rules it keeps,
    /// and one that has none yet takes `definitions` as its own. `warn` hears what its host
    /// should know, such as a mod that's missing. `isAlone` opens it with each city at its own date;
    /// otherwise cities that have been apart are refused, as they need `bringTogether` first.
    public init(opening folder: URL, definitions: CityDefinitions, isAlone: Bool = false, warn: @escaping (String) -> Void) throws(FormatError) {
        var basics = try Basics(of: folder)
        guard let seed = basics.seed else { throw FormatError("\(folder.path) is from before cities shared a land. It needs new land to open.") }
        year = basics.year
        land = basics.keepsLand ? try Self.keptLand(in: folder, seed: seed, size: basics.size) : RegionLand(seed: seed)
        lock = try FolderLock(folder.appendingPathComponent(Self.lockName))
        var rules = try RegionRules.kept(in: folder, warn: warn)
        let taken = rules == nil ? RegionRules(of: definitions, warn: warn) : nil
        if let taken { rules = (taken.text, try taken.definitions(in: folder)) }
        let definitions = rules?.definitions ?? definitions
        self.rules = rules?.text ?? ""
        art = ArtCache(ofRegion: folder)
        artNames = Set(definitions.art.map { URL(fileURLWithPath: $0.path).lastPathComponent })
        (self.folder, self.definitions, self.isAlone, self.warn) = (folder, definitions, isAlone, warn)
        let givenID = basics.id ?? UUID()
        id = givenID
        let hadOwnDates = basics.hasOwnDates
        (basics.id, basics.hasOwnDates) = (givenID, hadOwnDates || isAlone)
        if try basics != Basics(of: folder) { try basics.write(to: folder) }
        step = (year - CityCalendar.startYear) * CityCalendar.stepsPerYear

        for quarter in land.size.quarters {
            let cityFolder = citiesFolder.appendingPathComponent(quarter.rawValue)
            guard FileManager.default.fileExists(atPath: cityFolder.path) else { continue }
            guard try CityJournal.holdsCity(cityFolder) else {
                warn("\(quarter.rawValue): its folder holds no save, so it's left out.")
                continue
            }
            let (journal, city) = try CityJournal.open(cityFolder, definitions: definitions, warn: warn)
            cities.append(RegionCity(quarter: quarter, city: city, journal: journal))
        }
        // Only now, as the cities of an older region may have been played with other mods.
        try taken?.keep(in: folder)
        // The clock is as far as any city got, and the others run up to it.
        step = cities.map(\.city.tickCount).max() ?? step
        guard !isAlone else {
            for city in cities {
                try tellNextDoor(city)
                try settle(city)
            }
            return
        }
        if hadOwnDates, cities.contains(where: { $0.city.tickCount != step }) { throw FormatError("The region's cities are at different dates, and have to be brought together before they share a clock.") }
        // Before they catch up, so the scripts hear again what a region that was killed hadn't written down.
        for city in cities { runScripts(of: city) }
        for city in cities where city.city.tickCount < step {
            city.city.run(steps: step - city.city.tickCount)
            if let failure { throw failure }
            try city.journal.mark(city.city)
        }
        for city in cities { try settle(city) }
        try tellOthersOfScripts()
    }

    private static func keptLand(in folder: URL, seed: Int32, size: RegionLand.Size) throws(FormatError) -> RegionLand {
        let file = folder.appendingPathComponent(landName)
        guard let data = try? Data(contentsOf: file) else { throw FormatError("\(file.path) is missing or can't be read, and the region needs its land.") }
        do throws(FormatError) {
            return try RegionLand(seed: seed, size: size, text: String(decoding: data, as: UTF8.self))
        } catch {
            throw FormatError("\(file.path): \(error.message)")
        }
    }

    /// Has a region run on other definitions from now on. Its cities are saved first, under the
    /// rules they were played by, so it can't be done while one can't be saved, as in a disaster.
    /// `installed` is what a region takes if it keeps no rules yet.
    /// Returns what of the new mods was left out, which `warn` hears too.
    @discardableResult
    public static func changeRules(of folder: URL, to definitions: CityDefinitions, installed: CityDefinitions, warn: @escaping (String) -> Void) throws(FormatError) -> [String] {
        let region = try Region(opening: folder, definitions: installed, isAlone: Basics(of: folder).hasOwnDates, warn: warn)
        defer { withExtendedLifetime(region) {} }
        let unsaved = try region.save()
        guard unsaved.isEmpty else {
            throw FormatError("The region's mods can't change until \(unsaved.joined(separator: " and ")) can be saved, once any disaster there is over.")
        }
        var leftOut: [String] = []
        let rules = RegionRules(of: definitions) { leftOut.append($0) }
        leftOut.forEach(warn)
        try rules.keep(in: folder)
        return leftOut
    }

    /// What `region.json` says.
    struct Basics: Equatable {
        /// Nil in one from before 0.7.133.
        var id: UUID?
        let year: Int
        /// How many cities it has room for, which was always four before version 4.
        let size: RegionLand.Size
        /// What the land grows from, or nil in version 1, where each city had land of its own.
        let seed: Int32?
        /// Whether the land is in a file beside it. Before version 3 it was grown from the seed each time.
        let keepsLand: Bool
        /// Whether it has been played alone since its cities last shared a date.
        var hasOwnDates: Bool

        init(id: UUID?, year: Int, size: RegionLand.Size, seed: Int32?, keepsLand: Bool, hasOwnDates: Bool) {
            (self.id, self.year, self.size, self.seed, self.keepsLand, self.hasOwnDates) = (id, year, size, seed, keepsLand, hasOwnDates)
        }

        // A region stays at the first version that can hold it, so the CityLimits it was made in opens it.
        private var version: Int { seed == nil ? 1 : !keepsLand ? 2 : size == .four ? 3 : 4 }

        func write(to folder: URL) throws(FormatError) {
            var fields: [(key: String, value: JSON)] = [("format", .string(Region.formatName)), ("version", .int(version))]
            if let id { fields.append(("id", .string(id.uuidString.lowercased()))) }
            fields.append(("year", .int(year)))
            if version >= 4 { fields.append(("cities", .int(size.count))) }
            if let seed { fields.append(("seed", .int(Int(seed)))) }
            if hasOwnDates { fields.append(("ownDates", .bool(true))) }
            try CityFiles.replace(folder.appendingPathComponent(Region.fileName), with: Array(JSON.object(fields).text().utf8))
        }

        init(of folder: URL) throws(FormatError) {
            let file = folder.appendingPathComponent(Region.fileName)
            guard let data = try? Data(contentsOf: file) else { throw FormatError("There's no region at \(folder.path).") }
            do throws(FormatError) {
                var fields = try JSONFields(JSON.parse(String(decoding: data, as: UTF8.self)), at: "")
                guard try fields.string("format") == Region.formatName else { throw FormatError("It isn't a City Limits region.") }
                let version = try fields.requiredInt("version", in: 1...Int.max)
                guard version <= Region.formatVersion else {
                    throw FormatError("It's a version \(version) region, and this City Limits reads up to version \(Region.formatVersion). Open it in a newer one.")
                }
                year = try fields.requiredInt("year", in: CityCalendar.startYear...CityCalendar.latestStartYear)
                if version >= 4 {
                    let count = try fields.requiredInt("cities")
                    guard let size = RegionLand.Size(rawValue: count) else { throw FormatError("cities: a region has room for 4 or 9, not \(count).") }
                    self.size = size
                } else {
                    size = .four
                }
                keepsLand = version >= 3
                seed = version == 1 ? nil : Int32(try fields.requiredInt("seed", in: Int(Int32.min)...Int(Int32.max)))
                id = try fields.string("id").map { text throws(FormatError) in
                    guard let id = UUID(uuidString: text) else { throw FormatError("id: isn't a UUID.") }
                    return id
                }
                hasOwnDates = try fields.bool("ownDates") ?? false
            } catch {
                throw FormatError("\(file.path): \(error.message)")
            }
        }
    }

    private var citiesFolder: URL { folder.appendingPathComponent(Self.citiesName) }

    /// An art file its rules name, or nil for any other, and for one that's gone or damaged.
    func art(_ name: String) -> Data? {
        guard artNames.contains(name) else { return nil }
        let data = art.read(name)
        if data == nil { warn("art/\(name) is missing or damaged, so its zones look like their core zones.") }
        return data
    }

    // MARK: Playing

    /// The city with an id.
    public func city(_ id: String) throws(FormatError) -> RegionCity {
        guard let city = cities.first(where: { $0.id == id }) else { throw FormatError("There's no city '\(id)' in the region.") }
        return city
    }

    /// Founds a city in a quarter nobody has. It begins in January of the region's year and
    /// catches up to the clock, with nothing on it yet and no disasters until it has.
    public func found(_ quarter: RegionLand.Quarter, name: String) throws(FormatError) { try found(quarter, name: name, funds: nil, orders: []) }

    // `orders` are what's settled about it before anyone plays it.
    func found(_ quarter: RegionLand.Quarter, name: String, funds: Int?, orders: [CityCommand]) throws(FormatError) {
        if let failure { throw failure }
        guard land.size.quarters.contains(quarter) else { throw FormatError("The region's \(land.size.count) quarters have no \(quarter.rawValue).") }
        if let city = cities.first(where: { $0.quarter == quarter }) { throw FormatError("The \(quarter.rawValue) quarter is \(city.city.name)'s.") }
        guard CitySimulation.isValidName(name) else {
            throw FormatError("A city's name is 1 to \(CitySimulation.maxNameLength) characters, with no control characters.")
        }
        let founded = date.year
        guard founded <= CityCalendar.latestStartYear else { throw FormatError("No city can be founded after \(CityCalendar.latestStartYear).") }
        let city = CitySimulation(map: land.map(of: quarter), seed: land.seed(of: quarter), funds: funds, definitions: definitions, startYear: founded)
        city.perform(.rename(name))
        let disasters = city.randomDisasters
        city.perform(.setDisasters([]))
        city.run(steps: step - city.tickCount)
        city.perform(.setDisasters(disasters))
        for order in orders { city.perform(order) }
        let journal = try CityJournal.start(city, in: citiesFolder.appendingPathComponent(quarter.rawValue))
        let place = cities.firstIndex { $0.quarter.number > quarter.number } ?? cities.endIndex
        cities.insert(RegionCity(quarter: quarter, city: city, journal: journal), at: place)
        runScripts(of: cities[place])
    }

    /// Has a city do what its player asked, at the step it's at. `taken` hears of it once the city
    /// has, before the cities next door hear of it.
    public func perform(_ command: CityCommand, in id: String, taken: () -> Void = {}) throws(FormatError) -> CommandResult {
        if let failure { throw failure }
        let city = try city(id)
        let result = city.city.perform(command)
        if result.wasTaken {
            try writing { () throws(FormatError) in try city.journal.add(command, at: city.city.tickCount) }
            taken()
            try tellOthers(of: command, by: city)
        }
        scripts[city.quarter]?.catchUp()
        if let failure { throw failure }
        try tellOthersOfScripts()
        if city.journal.isLong, !city.city.holdsSaving { save(city) }
        return result
    }

    /// Runs every city a number of steps. Each writes down its checksum every month, and is saved
    /// every year, or once it's calm again after that. Each month begins with what the cities next
    /// door are like. `mark` writes down where a run ended.
    public func run(steps: Int) throws(FormatError) {
        if let failure { throw failure }
        try JSONFields.check(steps, in: 0...Self.maxSteps, at: "steps")
        guard !cities.isEmpty else { throw FormatError("The region has no cities to run.") }
        guard !isAlone else { throw FormatError("The region's cities run one at a time.") }
        try run(cities, from: step, steps: steps)
    }

    /// Runs one city of a region whose cities have dates of their own, while the others wait.
    func run(steps: Int, in id: String) throws(FormatError) {
        if let failure { throw failure }
        try JSONFields.check(steps, in: 0...Self.maxSteps, at: "steps")
        guard isAlone else { throw FormatError("The region's cities run together.") }
        let city = try city(id)
        try run([city], from: city.city.tickCount, steps: steps)
    }

    // Runs cities that are all at `start`.
    private func run(_ cities: [RegionCity], from start: Int, steps: Int) throws(FormatError) {
        var now = start
        let end = start + steps
        while now < end {
            // At the month's start and not its end, so a region stopped before they'd all heard tells
            // the rest when it goes on.
            if now.isMultiple(of: CityCalendar.stepsPerMonth) {
                for city in cities {
                    try tellNextDoor(city)
                    try settle(city)
                }
                for city in cities { try bill(city) }
            }
            let month = (now / CityCalendar.stepsPerMonth + 1) * CityCalendar.stepsPerMonth
            let next = min(month, end)
            for city in cities {
                city.city.run(steps: next - now)
                if let failure { throw failure }
                guard next == month else { continue }
                try mark(city)
                if next - city.savedStep >= CityCalendar.stepsPerYear || city.journal.isLong, !city.city.holdsSaving { save(city) }
            }
            now = next
            step = max(step, now)
            // Only now, as some of the cities were behind the one whose script it was.
            try tellOthersOfScripts()
        }
    }

    // MARK: Scripts

    private func runScripts(of city: RegionCity) {
        scripts[city.quarter] = CityScripts(of: city.city) { [unowned self] news in hear(news, from: city) }
    }

    /// What each mod's window shows in a city, by the mod's id.
    func modWindows(in quarter: RegionLand.Quarter) -> [String: ModSheet] { scripts[quarter]?.windows ?? [:] }

    /// Presses a button in a mod's window in a city, at the step it's at. False when there's none to press.
    func press(_ button: String, of mod: String, in id: String) throws(FormatError) -> Bool {
        if let failure { throw failure }
        let wasPressed = scripts[try city(id).quarter]?.press(button, of: mod) == true
        if let failure { throw failure }
        try tellOthersOfScripts()
        return wasPressed
    }

    private func hear(_ news: CityScripts.News, from city: RegionCity) {
        switch news {
        case .ordered(_, let command): scripted.append(.command(command))
        case .remembers(let mod, let memory): return scripted.append(.memory(mod: mod.id, memory))
        case .answered: return writeDownScripts(of: city)
        case .stopped(let mod, let reason): warn("\(city.id): \(mod.name)'s script was stopped: \(reason)")
        // Whoever comes in is sent the windows there are, and nobody was here for the headlines.
        case .headline, .window: if onScripts == nil { return }
        case .said, .asked: break
        }
        if let onScripts { onScripts(city.id, news) } else if untoldNews.count < Self.mostUntoldNews { untoldNews.append((city.id, news)) }
    }

    // The city's log has all of what its scripts did at once, and then its players hear of the commands.
    private func writeDownScripts(of city: RegionCity) {
        let entries = scripted
        scripted = []
        guard !entries.isEmpty, failure == nil else { return }
        let commands = entries.compactMap { if case .command(let command) = $0 { command } else { nil } }
        let toTell = commands.filter(Self.concernsOthers)
        let step = city.city.tickCount
        do throws(FormatError) {
            // As a player's, what the city next door will hear of is on the disk first.
            try writing { () throws(FormatError) in try city.journal.add(entries, at: step, synchronize: !toTell.isEmpty) }
        } catch {
            // `failure` stops the region once the city is out of its step.
            return
        }
        untoldOrders += toTell.map { ($0, city) }
        for command in commands { onTold?(city.id, step, command) }
    }

    private func tellOthersOfScripts() throws(FormatError) {
        let orders = untoldOrders
        untoldOrders = []
        // The scripts there hear of it after their city's next step, so two that answer each other can't
        // hold the clock up.
        for (command, city) in orders { try tellOthers(of: command, by: city) }
    }

    private static func concernsOthers(_ command: CityCommand) -> Bool {
        switch command {
        case .sendMoney, .breakDeal, .power: true
        default: false
        }
    }

    // MARK: The cities next door

    // Tells a city how the ones beside it are now, where that has changed.
    private func tellNextDoor(_ city: RegionCity) throws(FormatError) {
        for side in Side.allCases {
            let other = neighbour(of: city, to: side)?.city
            let now = other.map { other in
                CityNextDoor(name: other.name, people: max(0, other.census.cityPopulation), joined: CityNeighbours.joined(city.city.map, side, other.map))
            }
            guard city.city.neighbours.nextDoor[side] != now else { continue }
            try tell(city, .setNextDoor(side, now))
        }
    }

    // What a city did is on the disk before the one next door hears of it, so a region stopped between
    // the two settles it when it opens.
    private func tellOthers(of command: CityCommand, by city: RegionCity) throws(FormatError) {
        switch command {
        case .sendMoney(let side, _), .breakDeal(let side):
            guard let other = neighbour(of: city, to: side) else { return }
            try settle(other)
        case .power(let side, let asked):
            guard let other = neighbour(of: city, to: side) else { return }
            if asked == .decline { try tell(other, .power(side.opposite, .declined)) }
            try settle(other)
        default:
            return
        }
    }

    private func settle(_ city: RegionCity) throws(FormatError) {
        try deliverMoney(to: city)
        for side in Side.allCases {
            if let other = neighbour(of: city, to: side) { try settlePower(of: city, side, with: other) }
        }
    }

    // Tells each of two cities what the other knows and it doesn't: that a contract was agreed or
    // broken, what's offered, and what the buyer got and paid.
    private func settlePower(of city: RegionCity, _ side: Side, with other: RegionCity) throws(FormatError) {
        let ends = [(city, side, other), (other, side.opposite, city)]
        func power(_ city: RegionCity, _ side: Side) -> PowerDealings { city.city.neighbours.power[side] ?? PowerDealings() }
        for (here, side, there) in ends {
            let (known, told) = (power(here, side), power(there, side.opposite))
            if known.agreed > told.agreed {
                try tell(there, .power(side.opposite, known.contract.map { .agreed($0.number, $0.terms.mirrored) } ?? .broken(known.agreed)))
            }
            if known.broken > told.broken { try tell(there, .power(side.opposite, .broken(known.broken))) }
        }
        for (here, side, there) in ends {
            let offered = power(here, side).offered?.mirrored
            if power(there, side.opposite).asked != offered { try tell(there, .power(side.opposite, .asked(offered))) }
            if let sold = power(here, side).contract, sold.terms.kind == .citySells, let bought = power(there, side.opposite).contract,
                bought.number == sold.number, (bought.delivered, bought.paid) != (sold.delivered, sold.paid)
            {
                try tell(here, .power(side, .supply(tiles: bought.delivered, paid: bought.paid)))
            }
        }
    }

    // Bills the buyer for the month that's beginning in each of a city's contracts. Of two cities at
    // dates of their own, the first to reach a month of the contract brings its bill.
    private func bill(_ city: RegionCity) throws(FormatError) {
        for side in Side.allCases {
            guard let contract = city.city.neighbours.power[side]?.contract, let other = neighbour(of: city, to: side),
                let theirs = other.city.neighbours.power[side.opposite]?.contract, theirs.number == contract.number
            else { continue }
            let buys = contract.terms.kind == .cityBuys
            let (buyer, bought, buyerSide) = buys ? (city, contract, side) : (other, theirs, side.opposite)
            let seller = buys ? other : city
            let since = city.city.tickCount - contract.startStep
            let month = since / CityCalendar.stepsPerMonth
            guard since >= 0, month >= bought.months, month < contract.terms.years * 12 else { continue }
            let meets = CityNeighbours.joined(buyer.city.map, buyerSide, seller.city.map).contains(.power)
            let tiles = meets ? min(contract.terms.power, seller.city.spareToSell(on: buyerSide.opposite)) : 0
            // On the disk before the seller is paid.
            try tell(buyer, .power(buyerSide, .bill(month: month, tiles: tiles)), synchronize: true)
            try settlePower(of: city, side, with: other)
        }
    }

    // Gives a city what the ones beside it have sent and it hasn't had, such as while it waited.
    // What its treasury has no room for is tried again each month.
    private func deliverMoney(to city: RegionCity) throws(FormatError) {
        for side in Side.allCases {
            guard let other = neighbour(of: city, to: side) else { continue }
            let sent = other.city.neighbours.money[side.opposite]?.sent ?? 0
            if sent != city.city.neighbours.money[side]?.received ?? 0 { try tell(city, .receiveMoney(side, total: sent)) }
        }
    }

    private func neighbour(of city: RegionCity, to side: Side) -> RegionCity? {
        land.size.quarter(beside: city.quarter, on: side).flatMap { quarter in cities.first { $0.quarter == quarter } }
    }

    // Most of it is worked out from the cities again if it's lost, so it needn't be on the disk at once.
    private func tell(_ city: RegionCity, _ command: CityCommand, synchronize: Bool = false) throws(FormatError) {
        guard city.city.perform(command).wasTaken else { return }
        try writing { () throws(FormatError) in try city.journal.add(command, at: city.city.tickCount, synchronize: synchronize) }
        onTold?(city.id, city.city.tickCount, command)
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
        // What they've yet to hear wouldn't be in a save.
        for city in cities { scripts[city.quarter]?.catchUp() }
        if let failure { throw failure }
        try tellOthersOfScripts()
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
final class FolderLock {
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
