extension CitySimulation {
    // MARK: Writing

    /// The city as its file: the Micropolis city, then a box for each part that has something to
    /// say, and last the boxes a newer version left in it. Throws for a map of another size,
    /// and during a disaster.
    func file() throws(FormatError) -> CityContainer {
        let body = try CityBody.body(of: self)
        let save = capture()
        var boxes = [try CityBoxes.city.box(.object([("name", .string(name)), ("seed", .int(Int(seed))), ("founded", .int(foundedYear))]))]
        if !definitions.mods.isEmpty { boxes.append(try CityBoxes.mods.box(save.fields(of: SaveShapes.mods))) }
        boxes.append(try CityBoxes.budget.box(save.field("budget").fields(of: CityBoxes.budget.fields)))
        boxes.append(try Self.box(CityBoxes.ordinances, save.field("ordinances")))
        boxes.append(try Self.box(CityBoxes.neighbours, save.field("connections")))
        if challenge != nil { boxes.append(try CityBoxes.challenge.box(Self.withZoneTypes(save.field("challenge"), save.field("strokeTypes")))) }
        if vehicles.plane != nil || vehicles.helicopter != nil || vehicles.ship != nil {
            boxes.append(try Self.box(CityBoxes.vehicles, save.field("vehicles")))
        }
        if let types = zoneTypeBox() { boxes.append(try CityBoxes.zoneTypes.box(types)) }
        let running = CityBoxes.resumeSections.map { section in (key: section.name, value: save.field(section.name).fields(of: section.shape)) }
        boxes.append(try CityBoxes.resume.box(.object(
            [("random", save.field("random")), ("phase", .int(tickCount % CityCalendar.stepsPerCount))] + running)))
        return try CityContainer(.city, body: body, boxes: boxes + keptBoxes)
    }

    // A box of a save's section. Its missing lists, such as last year's figures in a first year
    // and a plane that isn't flying, are empty in a box, which reads the same.
    private static func box(_ shape: BoxShape, _ section: JSON) throws(FormatError) -> CityContainer.Box {
        try shape.box(.object(shape.fields.map { name, kind in
            let value = section.field(name)
            if case .ints = kind, value == .null { return (name, .array([])) }
            return (name, value)
        }))
    }

    // The zones of a type of their own, by type and by the core zone they're on.
    private func zoneTypeBox() -> JSON? {
        struct Entry: Hashable {
            let id: String
            let core: TileUse
        }
        var order: [Entry] = []
        var centres: [Entry: [JSON]] = [:]
        // A map names its types in the order its zones are numbered by, which the box keeps.
        for (index, id) in map.zoneTypeIDs.enumerated() {
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y].zoneType == index + 1 {
                    let entry = Entry(id: id, core: map[x, y].use)
                    if centres[entry] == nil { order.append(entry) }
                    centres[entry, default: []] += [.int(x), .int(y)]
                }
            }
        }
        guard !order.isEmpty else { return nil }
        return .object([("types", .array(order.map { entry in
            .object([("id", .string(entry.id)), ("core", .string("\(entry.core)")), ("zones", .array(centres[entry] ?? []))])
        }))])
    }

    // A challenge's strokes with the zone type each lays, which the 2.0 format kept apart.
    private static func withZoneTypes(_ challenge: JSON, _ strokeTypes: JSON) -> JSON {
        guard case .array(let actions) = challenge.field("actions") else { return challenge }
        var types: [JSON] = Array(repeating: .null, count: actions.count)
        if case .array(let strokes) = strokeTypes.field("strokes") {
            for stroke in strokes {
                if case .number(let text) = stroke.field("action"), let index = Int(text), types.indices.contains(index) { types[index] = stroke.field("id") }
            }
        }
        return challenge.setting("actions", to: .array(zip(actions, types).map { $0.setting("zoneType", to: $1) }))
    }

    // MARK: Reading

    /// Opens a city from its file, refusing it whole on the first problem. A part it doesn't have
    /// is as in a city just opened from Micropolis. `fileName` is the city's name when it has none.
    static func open(_ file: CityContainer, fileName: String, definitions: CityDefinitions) throws(FormatError) -> LoadedCity {
        let contents = try CityBoxes.read(file)
        var name = JSON.string(cityName(fileName)), seed = Int32(0), founded = JSON.int(CityCalendar.startYear)
        if let value = contents.values["city"] {
            var city = try JSONFields(value, at: "city")
            name = try city.required("name")
            seed = Int32(try city.requiredInt("seed", in: Int(Int32.min)...Int(Int32.max)))
            founded = try city.required("founded")
        }
        let tiles = try MicropolisTiles.read(file.body.map, width: MicropolisBody.width, height: MicropolisBody.height)
        var save = CityBody.lay(file.body, over: blankSave(tiles, seed: seed)).setting("name", to: name).setting("founding.year", to: founded)

        if let mods = contents.values["mods"] { save = save.merging(mods) }
        for (box, section) in [("budget", "budget"), ("ordinances", "ordinances"), ("neighbours", "connections"), ("vehicles", "vehicles")] {
            if let value = contents.values[box] { save = save.setting(section, to: save.field(section).merging(value)) }
        }
        if let challenge = contents.values["challenge"] {
            let (plain, strokeTypes) = withoutZoneTypes(challenge)
            save = save.setting("challenge", to: plain)
            if let strokeTypes { save = save.setting("strokeTypes", to: strokeTypes) }
        }
        if let types = try contents.values["zoneTypes"].flatMap({ value throws(FormatError) in try standing(value, on: tiles.map) }) {
            save = save.setting("zoneTypes", to: types)
        }
        if let value = contents.values["resume"] {
            var resume = try JSONFields(value, at: "resume")
            let phase = try resume.requiredInt("phase", in: 0...(CityCalendar.stepsPerCount - 1))
            save = save.setting("random", to: value.field("random"))
                .setting("tick", to: .int(CityBody.cityTime(file.body) * CityCalendar.stepsPerCount + phase))
            for section in CityBoxes.resumeSections {
                save = save.setting(section.name, to: save.field(section.name).merging(value.field(section.name)))
            }
        }

        let loaded = try restore(save, definitions: definitions)
        putBack(tiles, in: loaded.city)
        loaded.city.keptBoxes = contents.unknown
        if contents.values["resume"] == nil { loaded.city.tracePowerNow() }
        return LoadedCity(city: loaded.city, notes: contents.notes + loaded.notes)
    }

    /// Opens a city from the body alone, as a plain Micropolis city has.
    static func open(_ body: MicropolisBody, fileName: String, seed: Int32) throws(FormatError) -> CitySimulation {
        let tiles = try MicropolisTiles.read(body.map, width: MicropolisBody.width, height: MicropolisBody.height)
        var save = CityBody.lay(body, over: blankSave(tiles, seed: seed)).setting("name", to: .string(cityName(fileName)))
        // Micropolis writes its funding levels, but opens every city at full funding.
        for level in ["roadFunding", "fireFunding", "policeFunding"] { save = save.setting("budget.\(level)", to: .int(CityBudget.fullFunding)) }
        // It runs on the base game, as Micropolis' cities were played.
        let city = try restore(save, definitions: .base).city
        putBack(tiles, in: city)
        city.tracePowerNow()
        return city
    }

    /// What Load Game's list says of a city, without opening it.
    static func summary(_ file: CityContainer, fileName: String) throws(FormatError) -> (name: String, cityTime: Int, population: Int, funds: Int) {
        let contents = try CityBoxes.read(file)
        var name = cityName(fileName)
        if case .string(let own)? = contents.values["city"]?.field("name") { name = own }
        let people = CityBody.populations(file.body)
        var population = people.residents + people.commerce + people.industry
        if let resume = contents.values["resume"] {
            var census = try JSONFields(resume.field("census"), at: "resume.census")
            population = 0
            for key in ["residentPopulation", "commercialPopulation", "industrialPopulation"] {
                population += try census.requiredInt(key, in: 0...CitySaveFormat.int32Max)
            }
        }
        return (name, CityBody.cityTime(file.body), population, CityBody.funds(file.body))
    }

    private static func cityName(_ fileName: String) -> String {
        let name = String(fileName.trimmingWhitespace.prefix(maxNameLength)).trimmingWhitespace
        return isValidName(name) ? name : "Micropolis city"
    }

    // A city with this map that has only just been made, as a save for the file's parts to be laid
    // over, so that whatever a file holds passes the checks a save does.
    private static func blankSave(_ tiles: MicropolisTiles.Contents, seed: Int32) -> JSON {
        let map = tiles.map
        let city = CitySimulation(map: map, seed: seed, funds: 0)
        city.traffic.levels = tiles.traffic
        for (index, hazard) in tiles.hazards.enumerated() {
            let (x, y) = (index % map.width, index / map.width)
            switch hazard {
            case .fire: city.hazards.restoreBurning(x, y)
            case .flood: city.hazards.restoreFlooded(x, y)
            case .radiation: city.hazards.restoreRadioactive(x, y)
            case nil: break
            }
        }
        return city.capture()
    }

    // A save has every hole in a building as rubble, and the map says which are bare ground.
    private static func putBack(_ tiles: MicropolisTiles.Contents, in city: CitySimulation) {
        for y in 0..<city.map.height {
            for x in 0..<city.map.width where !tiles.map[x, y].hasFootprint && city.map[x, y] != tiles.map[x, y] {
                city.map.setState(x, y, tiles.map[x, y])
            }
        }
    }

    // The types of the zones that still stand on the core zone they were on; one a version that
    // keeps this box without knowing it has bulldozed or rezoned is left out.
    private static func standing(_ box: JSON, on map: TileMap) throws(FormatError) -> JSON? {
        var fields = try JSONFields(box, at: "zoneTypes")
        var order: [String] = []
        var zones: [String: [JSON]] = [:]
        for (index, item) in try fields.requiredArray("types").enumerated() {
            var type = try JSONFields(item, at: "zoneTypes.types[\(index)]")
            let id = try type.requiredString("id"), core = try type.requiredString("core")
            let centres = try type.ints("zones") ?? []
            guard centres.count.isMultiple(of: 2) else { throw FormatError("\(type.at("zones")): needs the x and y of each zone's centre in turn.") }
            for pair in stride(from: 0, to: centres.count, by: 2) {
                let (x, y) = (centres[pair], centres[pair + 1])
                guard map.contains(x, y), map[x, y].isZoneCenter, "\(map[x, y].use)" == core else { continue }
                if zones[id] == nil { order.append(id) }
                zones[id, default: []] += [.int(x), .int(y)]
            }
        }
        guard !order.isEmpty else { return nil }
        return .object([("types", .array(order.map { .object([("id", .string($0)), ("zones", .array(zones[$0] ?? []))]) }))])
    }

    // A challenge's strokes and the zone types they lay apart, as the 2.0 format has them.
    private static func withoutZoneTypes(_ challenge: JSON) -> (challenge: JSON, strokeTypes: JSON?) {
        guard case .array(let actions) = challenge.field("actions") else { return (challenge, nil) }
        var plain: [JSON] = [], types: [JSON] = []
        for (index, action) in actions.enumerated() {
            guard case .object(let fields) = action else { continue }
            plain.append(.object(fields.filter { $0.key != "zoneType" }))
            let id = action.field("zoneType")
            if id != .null { types.append(.object([("action", .int(index)), ("id", id)])) }
        }
        return (challenge.setting("actions", to: .array(plain)), types.isEmpty ? nil : .object([("strokes", .array(types))]))
    }
}
