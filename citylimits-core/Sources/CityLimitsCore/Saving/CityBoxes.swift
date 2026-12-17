/// The boxes a city's file holds, what each is called, and its fields. None is critical: a city
/// opens without any of them, as a plain Micropolis city does. A box with nothing to say isn't
/// written. None holds a disaster under way, since a city isn't saved during one.
enum CityBoxes {
    /// What the city is: its name, the seed its map grew from, and the year it was founded.
    static let city = BoxShape("CITY", "city", fields: [("name", .string), ("seed", .int32), ("founded", .int32)])
    /// Which city it is. A box of its own, so a version that doesn't know it keeps it.
    static let identity = BoxShape("IDNT", "identity", fields: [("id", .string)])
    /// The mods it was played with.
    static let mods = BoxShape("MODS", "mods", fields: SaveShapes.mods)
    /// The budget beyond the tax rate and the three funding levels, which the Micropolis city holds.
    static let budget = BoxShape("BUDG", "budget", fields: SaveShapes.budget.filter { !bodyBudget.contains($0.0) })
    static let ordinances = BoxShape("ORDN", "ordinances", fields: SaveShapes.ordinances)
    static let neighbours = BoxShape("NBRS", "neighbours", fields: SaveShapes.connections)
    /// The region's cities next door. A box of its own, so a version that doesn't know it keeps it.
    static let nextDoor = BoxShape("NEXT", "nextDoor", fields: SaveShapes.nextDoor)
    /// The money that has crossed to and from those cities.
    static let money = BoxShape("MONY", "money", fields: SaveShapes.money)
    /// The power contracts with those cities.
    static let contracts = BoxShape("CTRC", "contracts", fields: SaveShapes.contracts)
    /// The challenge it's played as.
    static let challenge = BoxShape("CHAL", "challenge", fields: SaveShapes.challenge)
    static let vehicles = BoxShape("VHCL", "vehicles", fields: SaveShapes.vehicles)
    /// The zones of a type beyond their core zone, which the map holds them as, each type with
    /// its zones' centres as x and y in turn.
    static let zoneTypes = BoxShape("ZTYP", "zoneTypes", fields: [
        ("types", .list(.object([("id", .string), ("core", .string), ("zones", .ints)]))),
    ])
    /// Where the simulation had got to, so the city runs on step for step. Without it, what it
    /// holds is worked out again.
    static let resume = BoxShape("RSME", "resume", fields: [("random", .string), ("phase", .int32)] + resumeSections.map { section in
        (section.name, .object(section.shape))
    })

    static let all = [city, identity, mods, budget, ordinances, neighbours, nextDoor, money, contracts, challenge, vehicles, zoneTypes, resume]

    /// The challenge a `.scn` is, as the XML a test script is written in. The rest of the file is
    /// the city it starts from, so the XML doesn't say. Critical: without it, it's only a city.
    static let scenario = BoxShape("SCEN", "scenario", isCritical: true, fields: [("xml", .string)])

    /// The boxes each kind of file can hold.
    static func shapes(of kind: CityContainer.Kind) -> [BoxShape] { kind == .city ? all : [scenario] + all }

    static let bodyBudget: Set<String> = ["taxRate", "roadFunding", "fireFunding", "policeFunding"]

    // The parts of the running city `resume` holds, without the fields that are elsewhere in the
    // file: the histories in the Micropolis city, and what each tile shows in its map.
    static let resumeSections: [(name: String, shape: [(String, Shape)])] = {
        let elsewhere = ["residentialHistory", "commercialHistory", "industrialHistory"]
        let core = SaveShapes.core.filter { $0.name != "budget" }.map { part in
            (part.name, part.name == "census" ? part.shape.filter { !elsewhere.contains($0.0) } : part.shape)
        }
        return core + [
            ("traffic", SaveShapes.traffic), ("roadTraffic", SaveShapes.roadTraffic.filter { $0.0 != "levels" }),
            ("rail", SaveShapes.rail.filter { $0.0 != "track" }), ("pollution", SaveShapes.blockMap), ("crime", SaveShapes.blockMap),
            ("facilities", SaveShapes.facilities.filter { $0.0 != "buildings" }),
        ]
    }()

    /// The city's boxes as JSON by their names, and the types it has that this version doesn't know,
    /// with what the player should be told about the two.
    struct Contents {
        var values: [String: JSON] = [:]
        var unknown: [CityContainer.Box] = []
        var notes: [String] = []
    }

    static func read(_ file: CityContainer) throws(FormatError) -> Contents {
        var contents = Contents()
        contents.unknown = try file.unknownBoxes(knowing: Set(shapes(of: file.kind).map(\.type)))
        if !contents.unknown.isEmpty {
            let names = contents.unknown.map(\.type).joined(separator: ", ")
            contents.notes.append("A newer CityLimits saved this \(file.kind.name) with parts this version doesn't use (\(names)). They're kept when you save it.")
        }
        for shape in all {
            guard let box = file[shape.type] else { continue }
            let (value, hasNewerFields) = try shape.read(box)
            contents.values[shape.name] = value
            if hasNewerFields {
                contents.notes.append("A newer CityLimits added to its \(shape.name) part, and what it added is lost when you save it here.")
            }
        }
        return contents
    }
}

extension JSON {
    /// An object's field, or null.
    func field(_ name: String) -> JSON {
        guard case .object(let fields) = self else { return .null }
        return fields.first { $0.key == name }?.value ?? .null
    }

    /// An object with only the fields a shape has, in its order.
    func fields(of shape: [(String, Shape)]) -> JSON { .object(shape.map { ($0.0, field($0.0)) }) }

    /// An object with another's fields set over its own.
    func merging(_ other: JSON) -> JSON {
        guard case .object(let fields) = other else { return self }
        return fields.reduce(self) { $0.setting([$1.key][...], to: $1.value) }
    }
}
