import CityLimitsFiles

/// Puts what a file's boxes say on a city that has just been made, as `CityWriting.swift` wrote it.
/// A box's fields are all there and of their kinds by now, so what's checked here is what they say:
/// each is refused on the first thing that can't be so.
extension CitySimulation {
    /// Opens a city from its parts, the boxes' by their names. A part that isn't there is as in a
    /// city just opened from Micropolis. `fileName` is the city's name when it has none, and `seed`
    /// its seed.
    static func open(
        _ body: CityBody, _ parts: [String: JSON], fileName: String, seed: Int32 = 0, definitions: CityDefinitions
    ) throws(FormatError) -> LoadedCity {
        func fields(_ part: String) throws(FormatError) -> JSONFields? {
            guard let value = parts[part] else { return nil }
            return try JSONFields(value, at: part)
        }
        var name = cityName(fileName), seed = seed, founded = CityCalendar.startYear, mayor: String?
        // The mods it was played with, which may differ from the ones it opens with.
        var playedWith: [AppliedMod] = []
        if var city = try fields("city") {
            name = try city.requiredString("name")
            guard isValidName(name) else { throw FormatError("city.name: needs 1 to \(maxNameLength) characters and no control characters.") }
            seed = Int32(try city.requiredInt("seed", in: Int(Int32.min)...Int(Int32.max)))
            founded = try city.requiredInt("founded")
            playedWith = try city.readMods()
            mayor = try city.string("mayor")
            guard mayor == nil || isValidName(mayor) else { throw FormatError("city.mayor: needs 1 to \(maxNameLength) characters and no control characters.") }
        }
        var notes: [String] = []

        // A challenge being played has nothing locked but what it or a mod locks, as when it began.
        let definitions = parts["challenge"] == nil ? definitions : definitions.withoutGameLocks

        let tiles = try MicropolisTiles.read(body.map, width: body.width, height: body.height)
        if var zoneTypes = try fields("zoneTypes") { notes += try zoneTypes.applyZoneTypes(to: tiles.map, definitions) }
        var refusedDeals: [String] = []
        if var buildings = try fields("buildings") {
            try buildings.applyBuildings(to: tiles.map, words: body.map)
            refusedDeals = try buildings.refusedDeals()
        }
        try checkZones(tiles.map, definitions)

        let city = CitySimulation(map: tiles.map, seed: seed, funds: 0, definitions: definitions)
        (city.name, city.mayor) = (name.trimmingWhitespace, mayor?.trimmingWhitespace)
        city.traffic.levels = tiles.traffic
        city.hazards.restore(tiles.hazards)
        body.lay(on: city)
        var resume = try fields("resume")
        try resume?.restoreClock(city)
        city.foundedYear = try JSONFields.check(founded, in: CityCalendar.startYear...max(CityCalendar.startYear, city.date.year), at: "city.founded")

        city.mostPeople = nil
        if var budget = try fields("budget") { try budget.restoreBudget(city) }
        for id in refusedDeals { _ = city.ordinances.quiet(id) }
        city.applyEffects()
        let leveled = city.ordinances.withoutTheirLevels
        if !leveled.isEmpty {
            notes.append("Its ordinances \(leveled.joined(separator: ", ")) were at levels the installed mods don't have, so they're at their first until the mods are back.")
        }
        if var neighbours = try fields("neighbours") { try neighbours.restoreNeighbours(city) }
        if var rating = try fields("rating") { city.rating = try rating.readRating() }
        if var challenge = try fields("challenge") { city.challenge = try Challenge.restore(&challenge) }
        if var unlocks = try fields("unlocks") { city.unlocks = try unlocks.readUnlocks() }
        city.earnWhatStands()
        if var mods = try fields("usedMods") { (city.keptMods, city.scriptMemories, city.modQuestions) = try mods.readUsedMods() }
        if resume == nil { city.tracePowerNow() }
        try resume?.restoreRunning(city)
        notes = modNotes(city, playedWith) + notes
        return LoadedCity(city: city, notes: notes)
    }

    static func cityName(_ fileName: String) -> String {
        let name = String(fileName.trimmingWhitespace.prefix(maxNameLength)).trimmingWhitespace
        return isValidName(name) ? name : "Micropolis city"
    }

    // Which mods aren't what they were, and what that means for the city.
    private static func modNotes(_ city: CitySimulation, _ playedWith: [AppliedMod]) -> [String] {
        let installed = city.definitions.mods, leftovers = city.leftovers
        var notes: [String] = []
        // A mod that's only missing is told of by what it left, if it left anything.
        let told = Set(leftovers.map(\.id)), before = Set(playedWith.map(\.id)), now = Set(installed.map(\.id))
        if !before.symmetricDifference(now).subtracting(told).isEmpty {
            notes.append("It was played with \(describe(playedWith)), and opens with \(describe(installed)), so it may play differently.")
        }
        for mod in leftovers {
            let name = mod.name ?? "A mod"
            notes.append(now.contains(mod.id) ? "\(name) no longer has everything this city uses" : "\(name) isn't installed")
        }
        return notes
    }

    private static func describe(_ mods: [AppliedMod]) -> String {
        mods.isEmpty ? "no mods" : mods.map { mod in mod.version.map { "\(mod.name) \($0)" } ?? mod.name }.joined(separator: ", ")
    }

    // A zone's building can't be a level or a land-value class its spec doesn't have.
    private static func checkZones(_ map: TileMap, _ definitions: CityDefinitions) throws(FormatError) {
        for y in 0..<map.height {
            for x in 0..<map.width where map[x, y].isZoneCenter {
                let state = map[x, y]
                let spec = definitions.zone(of: state, on: map)
                if state.development > spec.levels || state.valueClass >= max(spec.valueClasses, 1) {
                    throw FormatError("map: the \(spec.name) at \(x), \(y) is level \(state.development), class \(state.valueClass); its spec has \(spec.levels) levels and \(spec.valueClasses) classes.")
                }
            }
        }
    }
}

private extension JSONFields {
    /// A list of whole numbers that must be exactly as long as the part it fills.
    mutating func exactInts(_ key: String, count: Int, in range: ClosedRange<Int> = Int.min...Int.max) throws(FormatError) -> [Int] {
        let values = try ints(key, in: range) ?? []
        guard values.count == count else { throw FormatError("\(at(key)): needs \(count) numbers, not \(values.count).") }
        return values
    }

    /// A count of something, which fits the 32 bits a file has for one.
    mutating func requiredCount(_ key: String) throws(FormatError) -> Int { try requiredInt(key, in: 0...Int(Int32.max)) }

    mutating func readMods() throws(FormatError) -> [AppliedMod] {
        var mods: [AppliedMod] = []
        for (index, item) in try requiredArray("mods").enumerated() {
            var mod = try JSONFields(item, at: "city.mods[\(index)]")
            let id = try mod.string("id")?.trimmingWhitespace ?? "", name = try mod.string("name")?.trimmingWhitespace ?? ""
            guard !id.isEmpty, !name.isEmpty else { throw FormatError("\(mod.path): needs an id and a name.") }
            mods.append(AppliedMod(id: id, name: name, version: try mod.string("version")))
        }
        return mods
    }

    mutating func readUsedMods() throws(FormatError) -> (mods: [CityMod], memories: [String: String], questions: [ModQuestion]) {
        let items = try requiredArray("mods")
        guard items.count <= Self.mostSavedMods else { throw FormatError("\(at("mods")): lists \(items.count) mods; the most is \(Self.mostSavedMods).") }
        var mods: [CityMod] = [], memories: [String: String] = [:], questions: [ModQuestion] = []
        for (index, item) in items.enumerated() {
            var fields = try JSONFields(item, at: "\(at("mods"))[\(index)]")
            let id = try fields.requiredString("id"), name = try fields.requiredString("name").trimmingWhitespace
            guard SpecFormat.isValidId(id), !mods.contains(where: { $0.id == id }) else {
                throw FormatError("\(fields.at("id")): '\(id)' can't name a mod, or is there twice.")
            }
            guard (1...SpecFormat.maxNameLength).contains(name.count) else {
                throw FormatError("\(fields.at("name")): needs 1 to \(SpecFormat.maxNameLength) characters.")
            }
            // Missing in a city from 1.0.500.
            memories[id] = try fields.string("memory")
            questions += try Self.questions(of: id, in: &fields)
            mods.append(CityMod(
                id: id, name: name, version: try fields.string("version"),
                added: ModAdditions(
                    zoneTypes: Set(try fields.strings("zoneTypes") ?? []), buildings: Set(try fields.strings("buildings") ?? []),
                    ordinances: Set(try fields.strings("ordinances") ?? []), publicServices: Set(try fields.strings("publicServices") ?? []))))
        }
        return (mods, memories, questions)
    }

    // Missing in a city from before 1.0.605.
    private static func questions(of mod: String, in fields: inout JSONFields) throws(FormatError) -> [ModQuestion] {
        let items = try fields.array("questions") ?? []
        guard items.count <= ModQuestion.mostPerMod else { throw FormatError("\(fields.at("questions")): lists \(items.count) questions; the most is \(ModQuestion.mostPerMod).") }
        var questions: [ModQuestion] = []
        for (index, item) in items.enumerated() {
            var question = try JSONFields(item, at: "\(fields.at("questions"))[\(index)]")
            let read = ModQuestion(mod: mod, id: try question.requiredString("id"), try ModSheet(&question))
            if let problem = read.problem { throw FormatError("\(question.path): \(problem).") }
            guard !questions.contains(where: { $0.id == read.id }) else { throw FormatError("\(question.path): '\(read.id)' is there twice.") }
            questions.append(read)
        }
        return questions
    }

    // Those installed, and those kept from before, which can outnumber what a mods folder holds.
    static let mostSavedMods = 4 * SpecFolders.maxMods

    /// Marks each zone's centre with its zone type, and says which types play as their core zone
    /// because the definitions have them on another. A type the definitions don't have plays so too,
    /// and its zones keep it, so it's back once its mod is. A zone that no longer stands on the core zone it was on is left out: a version that
    /// keeps this box without knowing it has bulldozed or rezoned it.
    mutating func applyZoneTypes(to map: TileMap, _ definitions: CityDefinitions) throws(FormatError) -> [String] {
        // The types whose zones play as their core zone, each once, with that zone.
        var playAsCore: [(id: String, core: TileUse)] = []
        for type in try applyTypes("types", places: "zones", to: map, of: \.isZone) {
            guard let spec = definitions.zoneTypes[type.id], spec.use != type.core else { continue }
            playAsCore.removeAll { $0.id == type.id }
            playAsCore.append(type)
        }
        return playAsCore.map { id, core in
            "Its '\(id)' zones play as \(definitions.zone(core).name.lowercased())s, since the type is on other zones now. They keep it, for when it's back."
        }
    }

    /// Marks each building's centre, as `applyZoneTypes` does a zone's. One the definitions don't
    /// have stands idle. The map's words have a small building as a square of power lines, since versions
    /// before 1.0.506 have nothing its size, so those are made one again first.
    mutating func applyBuildings(to map: TileMap, words: [Int]) throws(FormatError) {
        for item in try requiredArray("kinds") {
            var kind = try JSONFields(item, at: at("kinds"))
            guard try kind.string("core") == "\(TileUse.smallBuilding)" else { continue }
            let centres = try kind.ints("centres") ?? []
            for index in stride(from: 0, to: centres.count - 1, by: 2) {
                Self.raiseSmallBuilding(centerX: centres[index], centerY: centres[index + 1], on: map, words: words)
            }
        }
        _ = try applyTypes("kinds", places: "centres", to: map, of: \.holdsBuildings)
    }

    // Turns a square of power lines into a small building with no type yet. A tile of it that's bare is a
    // hole in it. It stays as it is when anything else stands there, as an earlier version may have built.
    private static func raiseSmallBuilding(centerX: Int, centerY: Int, on map: TileMap, words: [Int]) {
        guard map.contains(centerX, centerY), map.contains(centerX - 1, centerY - 1) else { return }
        let size = TileUse.smallBuilding.footprint
        let pieces = (0..<Footprint.parts(size)).map { part in
            let offset = Footprint.offsetFromCenter(part: part, size: size)
            return (part: part, x: centerX + offset.dx, y: centerY + offset.dy)
        }
        let line = TileState(.grass, .powerLine)
        guard map[centerX, centerY] == line, pieces.allSatisfy({ map[$0.x, $0.y] == line || (map[$0.x, $0.y].use == .none && map[$0.x, $0.y].kind != .water) }) else { return }
        let isPowered = words[centerY * map.width + centerX] & MicropolisTiles.poweredFlag != 0
        for piece in pieces where map[piece.x, piece.y] == line {
            map.setState(piece.x, piece.y, TileState(.grass, .smallBuilding, zonePart: piece.part, powered: isPowered))
        }
    }

    /// The ids of the deals the mayor turned down, from the ids of their buildings.
    mutating func refusedDeals() throws(FormatError) -> [String] {
        let ids = try strings("turnedDown") ?? []
        guard ids.count <= Self.mostSavedOrdinances else {
            throw FormatError("\(at("turnedDown")): lists \(ids.count) buildings; the most is \(Self.mostSavedOrdinances).")
        }
        for id in ids where !SpecFormat.isValidId(id) { throw FormatError("\(at("turnedDown")): '\(id)' can't name a building.") }
        return ids.map(Petition.dealID)
    }

    // Marks the centres each entry of a list names with its type, and gives the types that still
    // stand somewhere, with what they stand on.
    private mutating func applyTypes(
        _ list: String, places: String, to map: TileMap, of isWanted: (TileUse) -> Bool
    ) throws(FormatError) -> [(id: String, core: TileUse)] {
        var found: [(id: String, core: TileUse)] = []
        var marked = Set<Int>()
        for (index, item) in try requiredArray(list).enumerated() {
            var type = try JSONFields(item, at: "\(at(list))[\(index)]")
            let id = try type.requiredString("id"), core = try type.requiredString("core"), zones = try type.ints(places) ?? []
            guard zones.count.isMultiple(of: 2) else { throw FormatError("\(type.at(places)): needs the x and y of each centre in turn.") }
            let standing = stride(from: 0, to: zones.count, by: 2).map { (x: zones[$0], y: zones[$0 + 1]) }
                .filter { map.contains($0.x, $0.y) && map[$0.x, $0.y].isBuildingCenter && isWanted(map[$0.x, $0.y].use) && "\(map[$0.x, $0.y].use)" == core }
            guard let first = standing.first else { continue }
            guard !id.isEmpty, id == id.trimmingWhitespace, id.count <= SpecFormat.maxNameLength else {
                throw FormatError("\(type.at("id")): needs 1 to \(SpecFormat.maxNameLength) characters, with no space at either end.")
            }
            guard let number = map.typeNumber(for: id) else {
                throw FormatError("\(type.path): a map can hold \(TileState.maxType) zone types and buildings at most.")
            }
            for (x, y) in standing {
                guard marked.insert(y * map.width + x).inserted else { throw FormatError("\(type.at(places)): the one at \(x), \(y) is listed twice.") }
                map.setState(x, y, map[x, y].typed(number))
            }
            found.append((id, map[first.x, first.y].use))
        }
        return found
    }

    mutating func restoreBudget(_ city: CitySimulation) throws(FormatError) {
        let budget = city.budget
        func year(_ key: String) throws(FormatError) -> BudgetYear? {
            guard var fields = try object(key) else { return nil }
            var result = BudgetYear(
                taxRate: try fields.requiredInt("taxRate", in: 0...CityBudget.maxTaxRate), taxIncome: try fields.requiredInt("taxIncome"),
                roadRequest: try fields.requiredInt("roadRequest"), roadFunded: try fields.requiredInt("roadFunded"),
                fireRequest: try fields.requiredInt("fireRequest"), fireFunded: try fields.requiredInt("fireFunded"),
                policeRequest: try fields.requiredInt("policeRequest"), policeFunded: try fields.requiredInt("policeFunded"),
                cut: try fields.bool("cut") ?? false)
            result.ordinanceIncome = try fields.requiredCount("ordinanceIncome")
            result.ordinanceCost = try fields.requiredCount("ordinanceCost")
            result.dealIncome = try fields.requiredCount("dealIncome")
            result.dealCost = try fields.requiredCount("dealCost")
            // Missing in a city from before 0.9.919, which paid none.
            result.powerCost = try fields.int("powerCost", in: 0...Int(Int32.max)) ?? 0
            result.venueCost = try fields.int("venueCost", in: 0...Int(Int32.max)) ?? 0
            // And from before 0.9.921, which had no loans.
            result.loanCost = try fields.int("loanCost", in: 0...Int(Int32.max)) ?? 0
            result.loanMissed = try fields.int("loanMissed", in: 0...Int(Int32.max)) ?? 0
            // And from before 1.1, which had no grant.
            result.grantIncome = try fields.int("grantIncome", in: 0...Int(Int32.max)) ?? 0
            result.publicServices = try fields.readPublicServicePay()
            result.mods = try fields.readModPay("modPay", most: Int(Int32.max))
            return result
        }
        budget.taxEffect = try requiredInt("taxEffect", in: 0...CityBudget.maxTaxRate)
        budget.roadEffect = try requiredInt("roadEffect", in: 0...CityBudget.fullRoadEffect)
        budget.fireEffect = try requiredInt("fireEffect", in: 0...CityBudget.fullServiceEffect)
        budget.policeEffect = try requiredInt("policeEffect", in: 0...CityBudget.fullServiceEffect)
        budget.taxFund = try requiredInt("taxFund", in: 0...Int.max)
        budget.roadFund = try requiredInt("roadFund", in: 0...Int.max)
        budget.fireFund = try requiredInt("fireFund", in: 0...Int.max)
        budget.policeFund = try requiredInt("policeFund", in: 0...Int.max)
        budget.ordinanceIncomeFund = try requiredInt("ordinanceIncomeFund", in: 0...Int.max)
        budget.ordinanceCostFund = try requiredInt("ordinanceCostFund", in: 0...Int.max)
        budget.dealIncomeFund = try requiredInt("dealIncomeFund", in: 0...Int.max)
        budget.dealCostFund = try requiredInt("dealCostFund", in: 0...Int.max)
        budget.powerFund = try int("powerFund", in: 0...Int.max) ?? 0
        budget.venueFund = try int("venueFund", in: 0...Int.max) ?? 0
        budget.cutThisYear = try bool("cut") ?? false
        budget.lastYear = try year("lastYear")
        budget.estimated = try year("estimated")
        budget.loans = try readLoans()

        let ordinances = city.ordinances
        for index in ordinances.enactedFlags.indices { ordinances.enactedFlags[index] = false }
        ordinances.missing = []
        for id in try ordinanceIds("ordinances") {
            if let index = ordinances.all.firstIndex(where: { $0.id == id }) {
                ordinances.enactedFlags[index] = true
            } else if !ordinances.missing.contains(id) {
                ordinances.missing.append(id)
            }
        }
        ordinances.turnedDown = []
        for id in try ordinanceIds("turnedDown") where !ordinances.turnedDown.contains(id) && !ordinances.isEnacted(id) {
            ordinances.turnedDown.append(id)
        }
        ordinances.pickedLevels = try readOrdinanceLevels()
        ordinances.sum()
        budget.publicServiceFunding = [:]
        try eachPublicService("publicServiceFunding") { (id, fields) throws(FormatError) in
            budget.publicServiceFunding[id] = try fields.requiredInt("percent", in: 0...(CityBudget.fullFunding - 1))
        }
        (budget.publicServiceFunds, budget.publicServiceEffects) = ([:], [:])
        try eachPublicService("publicServicePay") { (id, fields) throws(FormatError) in
            let paid = try fields.requiredInt("paid", in: 0...Int.max), effect = try fields.requiredInt("effect", in: 0...CityBudget.fullServiceEffect)
            if paid > 0 { budget.publicServiceFunds[id] = paid }
            if effect < CityBudget.fullServiceEffect { budget.publicServiceEffects[id] = effect }
        }
        city.modEffects = try readModEffects()
        budget.modFunds = try readModPay("modPay", most: Int.max)
        city.mostPeople = try int("mostPeople", in: 0...Int(Int32.max))
    }

    // Missing in a city from before 1.0.604, as are the lines in the budget they have.
    private mutating func readModEffects() throws(FormatError) -> [ModEffect] {
        var effects: [ModEffect] = []
        for (index, item) in (try array("modEffects") ?? []).enumerated() {
            let at = "budget.modEffects[\(index)]"
            var fields = try JSONFields(item, at: at)
            var changes: [OrdinanceEffect: Int] = [:]
            for (index, item) in (try fields.array("changes") ?? []).enumerated() {
                var change = try JSONFields(item, at: "\(at).changes[\(index)]")
                let name = try change.requiredString("effect")
                guard let effect = OrdinanceEffect(name: name), changes[effect] == nil else {
                    throw FormatError("\(change.at("effect")): '\(name)' isn't something an effect changes, or is there twice.")
                }
                changes[effect] = try change.requiredInt("amount")
            }
            var effect = ModEffect(
                mod: try fields.requiredString("mod"), id: try fields.requiredString("id"), name: try fields.requiredString("name"),
                money: try fields.requiredInt("money"), changes: changes)
            effect.countsLeft = try fields.int("countsLeft")
            if let problem = effect.problem { throw FormatError("\(at): \(problem).") }
            guard !effects.contains(where: { $0.mod == effect.mod && $0.id == effect.id }), effects.count(where: { $0.mod == effect.mod }) < ModEffect.mostPerMod else {
                throw FormatError("\(at): '\(effect.mod)' has '\(effect.id)' twice, or more than \(ModEffect.mostPerMod) effects.")
            }
            guard effects.count < Self.mostSavedMods * ModEffect.mostPerMod else { throw FormatError("\(at): there are more effects than mods could have.") }
            effects.append(effect)
        }
        return effects
    }

    private mutating func readModPay(_ list: String, most: Int) throws(FormatError) -> [BudgetYear.ModPay] {
        let items = try array(list) ?? []
        // Every mod may have a new one each count.
        let mostLines = Self.mostSavedMods * ModEffect.mostPerMod * CityBudget.countsPerYear
        guard items.count <= mostLines else { throw FormatError("\(at(list)): lists \(items.count) lines; the most is \(mostLines).") }
        var lines: [BudgetYear.ModPay] = [], seen = Set<BudgetYear.ModPay.Line>()
        for (index, item) in items.enumerated() {
            var fields = try JSONFields(item, at: "\(at(list))[\(index)]")
            let line = BudgetYear.ModPay(
                mod: try fields.requiredString("mod"), id: try fields.requiredString("id"), name: try fields.requiredString("name"),
                income: try fields.requiredInt("income", in: 0...most), cost: try fields.requiredInt("cost", in: 0...most))
            if let problem = ModEffect(mod: line.mod, id: line.id, name: line.name).problem { throw FormatError("\(fields.path): \(problem).") }
            guard seen.insert(line.line).inserted else { throw FormatError("\(fields.path): '\(line.mod)' has '\(line.id)' twice.") }
            lines.append(line)
        }
        return lines
    }

    // Missing in a city that has nothing to unlock, or hasn't begun to.
    mutating func readUnlocks() throws(FormatError) -> CityUnlocks {
        func check(_ name: String, _ place: String) throws(FormatError) -> String {
            guard SpecFormat.isValidId(name) || BuildAction.allCases.contains(where: { $0.fileName == name }) else { throw FormatError("\(place): '\(name)' can't name something to unlock.") }
            return name
        }
        var unlocks = CityUnlocks()
        for name in try strings("earned") ?? [] { unlocks.earned.insert(try check(name, at("earned"))) }
        for (index, item) in (try array("months") ?? []).enumerated() {
            var fields = try JSONFields(item, at: "\(at("months"))[\(index)]")
            unlocks.months[try check(try fields.requiredString("name"), fields.at("name"))] = try fields.requiredInt("months", in: 1...Int(Int32.max))
        }
        return unlocks
    }

    private mutating func readPublicServicePay() throws(FormatError) -> [BudgetYear.PublicServicePay] {
        var services: [BudgetYear.PublicServicePay] = []
        try eachPublicService("publicServices") { (id, fields) throws(FormatError) in
            services.append(.init(service: id, request: try fields.requiredCount("request"), funded: try fields.requiredCount("funded")))
        }
        return services
    }

    // A list with an entry for each public service, by its id. Missing in a city from before there were any.
    private mutating func eachPublicService(
        _ list: String, _ read: (String, inout JSONFields) throws(FormatError) -> Void
    ) throws(FormatError) {
        let items = try array(list) ?? []
        guard items.count <= Self.mostSavedPublicServices else {
            throw FormatError("\(at(list)): lists \(items.count) services; the most is \(Self.mostSavedPublicServices).")
        }
        var seen = Set<String>()
        for (index, item) in items.enumerated() {
            let at = "\(at(list))[\(index)]"
            var fields = try JSONFields(item, at: at)
            let id = try fields.requiredString("service")
            guard SpecFormat.isValidPublicServiceId(id), seen.insert(id).inserted else {
                throw FormatError("\(at).service: '\(id)' can't name a public service, or is there twice.")
            }
            try read(id, &fields)
        }
    }

    // Missing in a city from before 1.0.200, whose ordinances are at their first levels.
    private mutating func readOrdinanceLevels() throws(FormatError) -> [String: String] {
        let items = try array("ordinanceLevels") ?? []
        guard items.count <= Self.mostSavedOrdinances else {
            throw FormatError("\(at("ordinanceLevels")): lists \(items.count) ordinances; the most is \(Self.mostSavedOrdinances).")
        }
        var levels: [String: String] = [:]
        for (index, item) in items.enumerated() {
            let at = "budget.ordinanceLevels[\(index)]"
            var fields = try JSONFields(item, at: at)
            let (id, level) = (try fields.requiredString("ordinance"), try fields.requiredString("level"))
            guard SpecFormat.isValidOrdinanceId(id), levels[id] == nil else {
                throw FormatError("\(at).ordinance: '\(id)' can't name an ordinance, or is there twice.")
            }
            guard SpecFormat.isValidOrdinanceId(level), level != SpecFormat.baseLevelID else {
                throw FormatError("\(at).level: '\(level)' can't name a level after the first.")
            }
            levels[id] = level
        }
        return levels
    }

    // Missing in a city from before 0.9.921, which had none.
    private mutating func readLoans() throws(FormatError) -> CityLoans {
        var loans = CityLoans()
        let most = Int(Int32.max)
        for (index, item) in (try array("loans") ?? []).enumerated() {
            let at = "budget.loans[\(index)]"
            var fields = try JSONFields(item, at: at)
            let lender = try fields.requiredString("lender")
            guard SpecFormat.isValidOrdinanceId(lender), loans[lender] == nil else { throw FormatError("\(at).lender: '\(lender)' can't name a lender, or is there twice.") }
            var loan = CityLoan(lender: lender, owed: try fields.requiredInt("owed", in: 1...most), payment: try fields.requiredInt("payment", in: 1...most))
            loan.overdue = try fields.requiredInt("overdue", in: 0...loan.owed)
            loan.waits = try fields.bool("waits") ?? false
            loans.standing.append(loan)
        }
        loans.yearsBehind = try int("yearsBehind", in: 0...most) ?? 0
        return loans
    }

    // Missing in a city from before 0.9.928, whose mayor starts at 0, and in one that's just begun.
    mutating func readRating() throws(FormatError) -> MayorRating {
        var rating = MayorRating()
        rating.value = try requiredInt("value", in: MayorRating.range)
        // Missing in a city from before 1.1, whose year counts from when it's opened.
        rating.lowestThisYear = try int("lowest", in: MayorRating.range) ?? rating.value
        for topic in [RatingTopic.petitions, .deals, .loans] {
            let held = try requiredInt(topic.rawValue, in: 0...(MayorRating.mostPoints * MayorRating.tenths))
            if held > 0 { rating.held[topic] = held }
        }
        return rating
    }

    private mutating func ordinanceIds(_ field: String) throws(FormatError) -> [String] {
        let ids = try strings(field) ?? []
        guard ids.count <= Self.mostSavedOrdinances else {
            throw FormatError("\(at(field)): lists \(ids.count) ordinances; the most is \(Self.mostSavedOrdinances).")
        }
        for id in ids where !SpecFormat.isValidOrdinanceId(id) { throw FormatError("\(at(field)): '\(id)' can't name an ordinance.") }
        return ids
    }

    // Those in force, and those kept from mods that are gone, which can outnumber what one set of
    // definitions holds.
    static let mostSavedOrdinances = 4 * SpecFormat.maxOrdinances
    static let mostSavedPublicServices = 4 * SpecFormat.maxPublicServices

    mutating func restoreNeighbours(_ city: CitySimulation) throws(FormatError) {
        func side(_ name: String, _ at: String) throws(FormatError) -> Side {
            guard let side = Side(name: name) else {
                throw FormatError("\(at): '\(name)' is not north, east, south, or west.")
            }
            return side
        }
        func kind(_ name: String, _ at: String) throws(FormatError) -> DealKind {
            switch name {
            case "cityBuys": return .cityBuys
            case "citySells": return .citySells
            default: throw FormatError("\(at): '\(name)' is not cityBuys or citySells.")
            }
        }
        let neighbours = city.neighbours
        neighbours.deals = []
        for (index, item) in (try array("deals") ?? []).enumerated() {
            let at = "neighbours.deals[\(index)]"
            var deal = try JSONFields(item, at: at)
            let dealSide = try side(try deal.requiredString("side"), "\(at).side")
            guard neighbours.deal(with: dealSide) == nil else { throw FormatError("\(at).side: '\(dealSide.name)' has two deals.") }
            neighbours.deals.append(Deal(
                side: dealSide, kind: try kind(try deal.requiredString("kind"), "\(at).kind"),
                power: try deal.requiredInt("power", in: 1...Int(Int32.max)),
                money: try deal.requiredCount("money"), endStep: try deal.requiredInt("endStep")))
        }
        if var offer = try object("offer") {
            neighbours.offer = Offer(
                side: try side(try offer.requiredString("side"), "neighbours.offer.side"),
                kind: try kind(try offer.requiredString("kind"), "neighbours.offer.kind"),
                power: try offer.requiredInt("power", in: 1...Int(Int32.max)),
                money: try offer.requiredCount("money"),
                years: try offer.requiredInt("years", in: 1...100), expiresStep: try offer.requiredInt("expiresStep"))
        } else {
            neighbours.offer = nil
        }
        let grudges = try ints("grudgeUntil") ?? [0, 0, 0, 0]
        guard grudges.count == 4 else { throw FormatError("neighbours.grudgeUntil: needs a step for each of the four sides.") }
        neighbours.grudgeUntil = grudges
        neighbours.nextDoor = try readNextDoor()
        neighbours.money = try readMoney()
        neighbours.power = try readContracts()
        neighbours.renewsDeals = try bool("renewsDeals") ?? false
        neighbours.renewalsAsked = []
        for name in try strings("renewalsAsked") ?? [] { neighbours.renewalsAsked.insert(try side(name, "neighbours.renewalsAsked")) }
        var towns: [Side: (id: String, name: String)] = [:]
        for (index, item) in (try array("towns") ?? []).enumerated() {
            let at = "neighbours.towns[\(index)]"
            var town = try JSONFields(item, at: at)
            let townSide = try side(try town.requiredString("side"), "\(at).side")
            guard towns[townSide] == nil else { throw FormatError("\(at).side: '\(townSide.name)' has two towns.") }
            let id = try CityDefinitions.validId(try town.requiredString("id"), at: "\(at).id"), name = try town.requiredString("name")
            guard CitySimulation.isValidName(name) else { throw FormatError("\(at).name: isn't a name a town can have.") }
            towns[townSide] = (id, name)
        }
        neighbours.restore(towns)
    }

    mutating func readNextDoor() throws(FormatError) -> [Side: CityNextDoor] {
        var cities: [Side: CityNextDoor] = [:]
        for (index, item) in try requiredArray("nextDoor").enumerated() {
            let at = "neighbours.nextDoor[\(index)]"
            var fields = try JSONFields(item, at: at)
            let name = try fields.requiredString("side")
            guard let side = Side(name: name), cities[side] == nil else { throw FormatError("\(at).side: '\(name)' is not a side, or is there twice.") }
            guard let joined = Connections(names: try fields.strings("joined") ?? []) else {
                throw FormatError("\(at).joined: needs road, rail, and power, each at most once.")
            }
            let city = CityNextDoor(name: try fields.requiredString("name"), people: try fields.requiredInt("people", in: 0...CityNextDoor.mostPeople), joined: joined)
            guard city.isValid else { throw FormatError("\(at).name: isn't a city's name.") }
            cities[side] = city
        }
        return cities
    }

    mutating func readMoney() throws(FormatError) -> [Side: MoneyCrossed] {
        var money: [Side: MoneyCrossed] = [:]
        for (index, item) in try requiredArray("money").enumerated() {
            let at = "neighbours.money[\(index)]"
            var fields = try JSONFields(item, at: at)
            let name = try fields.requiredString("side")
            guard let side = Side(name: name), money[side] == nil else { throw FormatError("\(at).side: '\(name)' is not a side, or is there twice.") }
            money[side] = MoneyCrossed(
                sent: try fields.requiredInt("sent", in: 0...MoneyCrossed.most), received: try fields.requiredInt("received", in: 0...MoneyCrossed.most))
        }
        return money
    }

    mutating func readContracts() throws(FormatError) -> [Side: PowerDealings] {
        let count = 0...Int(Int32.max)
        func read(_ fields: JSONFields?, _ at: String) throws(FormatError) -> PowerTerms? {
            guard var fields else { return nil }
            let kind = try fields.requiredString("kind")
            guard ["cityBuys", "citySells"].contains(kind) else { throw FormatError("\(at).kind: '\(kind)' is not cityBuys or citySells.") }
            let terms = PowerTerms(
                kind == "cityBuys" ? .cityBuys : .citySells, power: try fields.requiredInt("power", in: 1...PowerTerms.mostPower),
                money: try fields.requiredInt("money", in: 0...PowerTerms.mostMoney), years: try fields.requiredInt("years", in: 1...PowerTerms.mostYears))
            return terms
        }
        var sides: [Side: PowerDealings] = [:]
        for (index, item) in try requiredArray("contracts").enumerated() {
            let at = "neighbours.contracts[\(index)]"
            var fields = try JSONFields(item, at: at)
            let name = try fields.requiredString("side")
            guard let side = Side(name: name), sides[side] == nil else { throw FormatError("\(at).side: '\(name)' is not a side, or is there twice.") }
            var dealings = PowerDealings()
            dealings.offered = try read(try fields.object("offered"), "\(at).offered")
            dealings.asked = try read(try fields.object("asked"), "\(at).asked")
            dealings.agreed = try fields.requiredInt("agreed", in: count)
            dealings.broken = try fields.requiredInt("broken", in: 0...dealings.agreed)
            if var saved = try fields.object("contract") {
                guard let terms = try read(try saved.object("terms"), "\(at).contract.terms") else { throw FormatError("\(at).contract.terms: is required.") }
                // The latest one agreed, and not broken, or there'd be none.
                let number = try saved.requiredInt("number", in: count)
                guard number == dealings.agreed, number > dealings.broken else { throw FormatError("\(at).contract.number: isn't the last one agreed.") }
                // Within reach of any date, so its end can be worked out.
                var contract = PowerContract(number: number, terms: terms, startStep: try saved.requiredInt("startStep", in: 0...Int.max / 2))
                contract.months = try saved.requiredInt("months", in: 0...terms.years * 12)
                contract.delivered = try saved.requiredInt("delivered", in: 0...terms.power)
                contract.paid = try saved.requiredInt("paid", in: 0...MoneyCrossed.most)
                dealings.contract = contract
            }
            sides[side] = dealings
        }
        return sides
    }

    // A list of numbers for a sprite: empty when it isn't about, else exactly so long.
    private mutating func sprite(_ key: String, count: Int) throws(FormatError) -> [Int]? {
        let values = try ints(key) ?? []
        if values.isEmpty { return nil }
        guard values.count == count else { throw FormatError("\(at(key)): needs \(count) numbers.") }
        return values
    }

    private static func range(_ value: Int, _ range: ClosedRange<Int>, _ at: String) throws(FormatError) -> Int {
        try JSONFields.check(value, in: range, at: at)
    }

    mutating func restoreVehicles(_ vehicles: Vehicles) throws(FormatError) {
        vehicles.plane = try sprite("plane", count: 5).map { n throws(FormatError) in
            Plane(x: n[0], y: n[1], frame: try Self.range(n[2], 1...11, "resume.vehicles.plane frame"), destinationX: n[3], destinationY: n[4])
        }
        vehicles.helicopter = try sprite("helicopter", count: 8).map { n throws(FormatError) in
            Helicopter(
                x: n[0], y: n[1], frame: try Self.range(n[2], 1...8, "resume.vehicles.helicopter frame"), destinationX: n[3], destinationY: n[4],
                homeX: n[5], homeY: n[6], movesLeft: try Self.range(n[7], 0...Vehicles.helicopterFlight, "resume.vehicles.helicopter moves left"))
        }
        // The way it came from is for versions before ships had somewhere to go.
        vehicles.ship = try sprite("ship", count: 6).map { n throws(FormatError) in
            _ = try Self.range(n[4], 1...10, "resume.vehicles.ship way back")
            return Ship(
                x: n[0], y: n[1], frame: try Self.range(n[2], 1...8, "resume.vehicles.ship frame"),
                newDirection: try Self.range(n[3], 1...8, "resume.vehicles.ship new direction"),
                count: try Self.range(n[5], 0...9, "resume.vehicles.ship count"))
        }
        if let trip = try sprite("shipTrip", count: 4) {
            guard var ship = vehicles.ship else { throw FormatError("resume.vehicles.shipTrip: there's no ship to make it.") }
            ship.isLeaving = try Self.range(trip[0], 0...1, "resume.vehicles.shipTrip leaving") == 1
            (ship.portX, ship.portY) = (trip[1], trip[2])
            ship.wait = try Self.range(trip[3], 0...Vehicles.shipStay, "resume.vehicles.shipTrip wait")
            vehicles.ship = ship
        }
    }

    // MARK: Where the simulation had got to

    /// The dice, and the step within the count the Micropolis city's date gives.
    mutating func restoreClock(_ city: CitySimulation) throws(FormatError) {
        let text = try requiredString("random")
        guard text.utf8.count == 16, let state = UInt64(text, radix: 16) else { throw FormatError("\(at("random")): needs 16 hexadecimal digits.") }
        city.random = SeededGenerator(state: state)
        city.tickCount = city.cityTime * CityCalendar.stepsPerCount + (try requiredInt("phase", in: 0...(CityCalendar.stepsPerCount - 1)))
    }

    /// The rest. A section that's missing leaves its part of the city as it is.
    mutating func restoreRunning(_ city: CitySimulation) throws(FormatError) {
        func section(_ name: String, _ restore: (inout JSONFields) throws(FormatError) -> Void) throws(FormatError) {
            guard var fields = try object(name) else { return }
            try restore(&fields)
        }
        let maps = city.maps
        try section("census") { fields throws(FormatError) in try fields.restoreCensus(city.census) }
        try section("demand") { fields throws(FormatError) in try fields.restoreDemand(city.demand) }
        try section("power") { fields throws(FormatError) in try fields.restorePower(city.power, city.map) }
        try section("services") { fields throws(FormatError) in try fields.restoreServices(city.services) }
        try section("community") { fields throws(FormatError) in try fields.restoreCommunity(city.community) }
        try section("cityMaps") { fields throws(FormatError) in try fields.restoreCityMaps(maps, city.map) }
        try section("cycle") { fields throws(FormatError) in try fields.restoreCycle(city) }
        try section("traffic") { fields throws(FormatError) in
            city.traffic.blocks = try fields.exactInts("density", count: city.traffic.blocks.count, in: 0...TrafficMap.most)
        }
        try section("roadTraffic") { fields throws(FormatError) in
            city.traffic.average = try fields.requiredInt("average", in: 0...Int((Double(TrafficMap.most) * 2.4).rounded(.up)))
        }
        try section("rail") { fields throws(FormatError) in
            city.railTiles = try fields.requiredCount("tiles")
            city.budgetedRailTiles = try fields.requiredCount("budgetedTiles")
        }
        try section("pollution") { fields throws(FormatError) in
            try fields.restoreBlocks(&maps.pollution, average: &maps.pollutionAverage, most: CityMaps.mostPollution)
        }
        try section("crime") { fields throws(FormatError) in
            try fields.restoreBlocks(&maps.crime, average: &maps.crimeAverage, most: CityMaps.mostCrime)
        }
        try section("facilities") { fields throws(FormatError) in try fields.restoreFacilities(city.facilities) }
        try section("vehicles") { fields throws(FormatError) in try fields.restoreVehicles(city.vehicles) }
    }

    mutating func restoreCensus(_ census: CityCensus) throws(FormatError) {
        census.residential = try requiredCount("residential")
        census.commercial = try requiredCount("commercial")
        census.industrial = try requiredCount("industrial")
        census.residentPopulation = try requiredCount("residentPopulation")
        census.commercialPopulation = try requiredCount("commercialPopulation")
        census.industrialPopulation = try requiredCount("industrialPopulation")
        census.countPeople()
    }

    mutating func restoreDemand(_ demand: CityDemand) throws(FormatError) {
        demand.residential = try requiredInt("residential", in: -CityDemand.residentialLimit...CityDemand.residentialLimit)
        demand.commercial = try requiredInt("commercial", in: -CityDemand.businessLimit...CityDemand.businessLimit)
        demand.industrial = try requiredInt("industrial", in: -CityDemand.businessLimit...CityDemand.businessLimit)
        demand.taxablePopulation = try requiredCount("taxablePopulation")
        demand.residentialPull = try requiredInt("residentialPull")
        demand.commercialPull = try requiredInt("commercialPull")
        demand.industrialPull = try requiredInt("industrialPull")
        demand.taxPushApplied = try requiredInt("taxPushApplied")
        guard let jobs = try double("jobsPerResident") else { throw FormatError("\(at("jobsPerResident")): needs a number.") }
        guard let workers = try double("workersPerJob") else { throw FormatError("\(at("workersPerJob")): needs a number.") }
        demand.jobsPerResident = jobs
        demand.workersPerJob = workers
        demand.historyCount = try requiredInt("historyCount", in: 0...CityDemand.historyLength)
        demand.residentialHistory = try exactInts("residentialHistory", count: CityDemand.historyLength)
        demand.commercialHistory = try exactInts("commercialHistory", count: CityDemand.historyLength)
        demand.industrialHistory = try exactInts("industrialHistory", count: CityDemand.historyLength)
    }

    mutating func restorePower(_ power: PowerGrid, _ map: TileMap) throws(FormatError) {
        let plants = try ints("plants") ?? []
        guard plants.count % 2 == 0 else { throw FormatError("resume.power.plants: needs x and y pairs.") }
        power.plants = []
        for index in stride(from: 0, to: plants.count, by: 2) {
            guard map.contains(plants[index], plants[index + 1]) else {
                throw FormatError("resume.power.plants: \(plants[index]), \(plants[index + 1]) is off the map.")
            }
            power.plants.append((plants[index], plants[index + 1]))
        }
        // A map that hasn't been traced yet has no rows.
        let rows = try strings("powered") ?? []
        if rows.isEmpty {
            (power.poweredTiles, power.width) = ([], 0)
        } else {
            guard rows.count == map.height else { throw FormatError("resume.power.powered: needs \(map.height) rows, not \(rows.count).") }
            power.width = map.width
            power.poweredTiles = []
            power.poweredTiles.reserveCapacity(map.width * map.height)
            for (y, row) in rows.enumerated() {
                let characters = Array(row)
                guard characters.count == map.width, characters.allSatisfy({ $0 == "0" || $0 == "1" }) else {
                    throw FormatError("resume.power.powered[\(y)]: needs \(map.width) characters, each 0 or 1.")
                }
                power.poweredTiles += characters.map { $0 == "1" }
            }
        }
        power.coalPlants = try requiredCount("coalPlants")
        power.nuclearPlants = try requiredCount("nuclearPlants")
        // Missing in a city from before 1.0.506, whose buildings made none.
        power.buildingCapacity = try int("buildingCapacity", in: 0...Int(Int32.max)) ?? 0
        power.zones = try requiredCount("zones")
        power.poweredBuildings = try requiredCount("poweredBuildings")
        power.unpoweredBuildings = try requiredCount("unpoweredBuildings")
        power.capacity = try requiredCount("capacity")
        power.poweredTileCount = try requiredCount("poweredTiles")
        power.isBrownedOut = try bool("brownedOut") ?? false
    }

    mutating func restoreServices(_ services: ServiceCoverage) throws(FormatError) {
        let blocks = services.width * services.height
        services.fireStations = try requiredCount("fireStations")
        services.policeStations = try requiredCount("policeStations")
        services.fireRaw = try exactInts("fireRaw", count: blocks)
        services.policeRaw = try exactInts("policeRaw", count: blocks)
        services.fire = try exactInts("fire", count: blocks)
        services.police = try exactInts("police", count: blocks)
    }

    mutating func restoreCommunity(_ community: CommunityBuildings) throws(FormatError) {
        community.hospitals = try requiredCount("hospitals")
        community.churches = try requiredCount("churches")
        community.hospitalNeed = try requiredInt("hospitalNeed", in: -1...1)
        community.churchNeed = try requiredInt("churchNeed", in: -1...1)
    }

    mutating func restoreCityMaps(_ maps: CityMaps, _ map: TileMap) throws(FormatError) {
        maps.centerX = try requiredInt("centerX", in: 0...map.width)
        maps.centerY = try requiredInt("centerY", in: 0...map.height)
        maps.landValueAverage = try requiredInt("landValueAverage", in: 0...CityMaps.maxLandValue)
        maps.landValues = try exactInts("landValue", count: maps.halfWidth * maps.halfHeight)
        maps.density = try exactInts("density", count: maps.halfWidth * maps.halfHeight)
        maps.terrain = try exactInts("terrain", count: maps.quarterWidth * maps.quarterHeight)
        maps.commercialRates = try exactInts("commercialRate", count: maps.commercialRates.count)
    }

    mutating func restoreBlocks(_ blocks: inout [Int], average: inout Int, most: Int) throws(FormatError) {
        average = try requiredInt("average", in: 0...most)
        blocks = try exactInts("blocks", count: blocks.count, in: 0...most)
    }

    mutating func restoreCycle(_ city: CitySimulation) throws(FormatError) {
        city.roadTiles = try requiredCount("roadTiles")
        city.budgetedRoadTiles = try requiredCount("budgetedRoadTiles")
        city.budgetedFireStations = try requiredCount("budgetedFireStations")
        city.budgetedPoliceStations = try requiredCount("budgetedPoliceStations")
    }

    mutating func restoreFacilities(_ facilities: Facilities) throws(FormatError) {
        facilities.stadiums = try requiredCount("stadiums")
        facilities.seaports = try requiredCount("seaports")
        facilities.airports = try requiredCount("airports")
        var caps: DemandCaps = []
        if try bool("residentialCapped") == true { caps.insert(.residential) }
        if try bool("commercialCapped") == true { caps.insert(.commercial) }
        if try bool("industrialCapped") == true { caps.insert(.industrial) }
        facilities.caps = caps
    }
}
