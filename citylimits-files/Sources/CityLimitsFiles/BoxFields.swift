/// The fields of the bigger boxes, and of what's inside them, in the order they're written.
enum BoxFields {
    static let mod: [(String, Shape)] = [("id", .string), ("name", .string), ("version", .string)]
    static let mods: [(String, Shape)] = [("mods", .list(.object(mod)))]

    static let budgetYear: [(String, Shape)] = [
        ("taxRate", .int32), ("taxIncome", .int32), ("roadRequest", .int32), ("roadFunded", .int32),
        ("fireRequest", .int32), ("fireFunded", .int32), ("policeRequest", .int32), ("policeFunded", .int32), ("cut", .bool),
    ]
    static let budget: [(String, Shape)] = [
        ("taxEffect", .int32), ("roadEffect", .int32), ("fireEffect", .int32), ("policeEffect", .int32),
        ("taxFund", .int64), ("roadFund", .int64), ("fireFund", .int64), ("policeFund", .int64), ("cut", .bool),
        ("lastYear", .object(budgetYear)), ("estimated", .object(budgetYear)),
    ]
    static let census: [(String, Shape)] = [
        ("residential", .int32), ("commercial", .int32), ("industrial", .int32),
        ("residentPopulation", .int32), ("commercialPopulation", .int32), ("industrialPopulation", .int32),
    ]
    static let demand: [(String, Shape)] = [
        ("residential", .int32), ("commercial", .int32), ("industrial", .int32), ("taxablePopulation", .int32),
        ("residentialPull", .int32), ("commercialPull", .int32), ("industrialPull", .int32), ("taxPushApplied", .int32),
        ("jobsPerResident", .double), ("workersPerJob", .double), ("historyCount", .int32),
        ("residentialHistory", .ints), ("commercialHistory", .ints), ("industrialHistory", .ints),
    ]
    static let power: [(String, Shape)] = [
        ("plants", .ints), ("powered", .list(.string)), ("coalPlants", .int32), ("nuclearPlants", .int32), ("zones", .int32),
        ("poweredBuildings", .int32), ("unpoweredBuildings", .int32), ("capacity", .int32), ("poweredTiles", .int32), ("brownedOut", .bool),
    ]
    static let services: [(String, Shape)] = [
        ("fireStations", .int32), ("policeStations", .int32), ("fireRaw", .ints), ("policeRaw", .ints), ("fire", .ints), ("police", .ints),
    ]
    static let community: [(String, Shape)] = [("hospitals", .int32), ("churches", .int32), ("hospitalNeed", .int32), ("churchNeed", .int32)]
    static let cityMaps: [(String, Shape)] = [
        ("centerX", .int32), ("centerY", .int32), ("landValueAverage", .int32),
        ("landValue", .ints), ("density", .ints), ("terrain", .ints), ("commercialRate", .ints),
    ]
    static let cycle: [(String, Shape)] = [
        ("roadTiles", .int32), ("budgetedRoadTiles", .int32), ("budgetedFireStations", .int32), ("budgetedPoliceStations", .int32),
    ]
    static let traffic: [(String, Shape)] = [("density", .ints)]
    static let roadTraffic: [(String, Shape)] = [("average", .int32)]
    static let rail: [(String, Shape)] = [("tiles", .int32), ("budgetedTiles", .int32)]
    static let blockMap: [(String, Shape)] = [("blocks", .ints), ("average", .int32)]
    static let facilities: [(String, Shape)] = [
        ("stadiums", .int32), ("seaports", .int32), ("airports", .int32),
        ("residentialCapped", .bool), ("commercialCapped", .bool), ("industrialCapped", .bool),
    ]
    static let ordinances: [(String, Shape)] = [
        ("enacted", .list(.string)), ("incomeFund", .int64), ("costFund", .int64), ("lastYear", .ints), ("estimated", .ints),
    ]
    static let deal: [(String, Shape)] = [("side", .string), ("kind", .string), ("power", .int32), ("money", .int32), ("endStep", .int64)]
    static let offer: [(String, Shape)] = [
        ("side", .string), ("kind", .string), ("power", .int32), ("money", .int32), ("years", .int32), ("expiresStep", .int64),
    ]
    static let neighbours: [(String, Shape)] = [
        ("deals", .list(.object(deal))), ("offer", .object(offer)), ("grudgeUntil", .list(.int64)),
        ("incomeFund", .int64), ("costFund", .int64), ("lastYear", .ints), ("estimated", .ints),
    ]
    static let nextDoor: [(String, Shape)] = [
        ("cities", .list(.object([("side", .string), ("name", .string), ("people", .int32), ("joined", .list(.string))]))),
    ]
    static let money: [(String, Shape)] = [("sides", .list(.object([("side", .string), ("sent", .int64), ("received", .int64)])))]
    static let terms: [(String, Shape)] = [("kind", .string), ("power", .int32), ("money", .int32), ("years", .int32)]
    static let contracts: [(String, Shape)] = [
        ("sides", .list(.object([
            ("side", .string), ("offered", .object(terms)), ("asked", .object(terms)), ("agreed", .int32), ("broken", .int32),
            ("contract", .object([
                ("number", .int32), ("terms", .object(terms)), ("startStep", .int64), ("months", .int32), ("delivered", .int32), ("paid", .int64),
            ])),
        ]))),
    ]
    static let vehicles: [(String, Shape)] = [("plane", .ints), ("helicopter", .ints), ("ship", .ints)]
    static let goal: [(String, Shape)] = [
        ("measure", .string), ("atLeast", .optional(.int32)), ("atMost", .optional(.int32)), ("text", .string),
    ]
    static let challenge: [(String, Shape)] = [
        ("name", .string), ("description", .string), ("endStep", .int64), ("won", .optional(.bool)),
        ("goals", .list(.object(goal))),
        ("actions", .list(.object([("step", .int64), ("tool", .string), ("fromX", .int32), ("fromY", .int32), ("toX", .int32), ("toY", .int32), ("zoneType", .string)]))),
        ("events", .list(.object([("step", .int64), ("disaster", .string)]))),
    ]

    /// Where the simulation had got to, a section for each thing that runs it. The histories and what
    /// each tile shows are in the Micropolis city.
    static let resume: [(String, Shape)] = [
        ("random", .string), ("phase", .int32), ("census", .object(census)), ("demand", .object(demand)), ("power", .object(power)),
        ("services", .object(services)), ("community", .object(community)), ("cityMaps", .object(cityMaps)), ("cycle", .object(cycle)),
        ("traffic", .object(traffic)), ("roadTraffic", .object(roadTraffic)), ("rail", .object(rail)), ("pollution", .object(blockMap)),
        ("crime", .object(blockMap)), ("facilities", .object(facilities)),
    ]
}
