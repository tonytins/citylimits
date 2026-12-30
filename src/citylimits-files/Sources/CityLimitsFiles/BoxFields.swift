/// The fields of the bigger boxes, and of what's inside them, in the order they're written.
enum BoxFields {
    static let mod: [(String, Shape)] = [("id", .string), ("name", .string), ("version", .string)]
    static let unlock: [(String, Shape)] = [("name", .string), ("months", .int32)]
    static let modFigure: [(String, Shape)] = [("label", .string), ("value", .string)]
    static let modButton: [(String, Shape)] = [("id", .string), ("text", .string), ("enabled", .bool)]
    static let modQuestion: [(String, Shape)] = [
        ("id", .string), ("title", .string), ("from", .added(.string, default: .null)), ("text", .string), ("figures", .list(.fixed(modFigure))), ("buttons", .list(.group(modButton, sameBy: ["id"]))),
    ]
    static let usedMod: [(String, Shape)] = mod + [
        ("zoneTypes", .list(.string)), ("buildings", .list(.string)), ("ordinances", .list(.string)), ("publicServices", .list(.string)),
        ("memory", .added(.string, default: .null)), ("questions", .added(.list(.group(modQuestion, sameBy: ["id"])), default: .array([]))),
    ]
    static let city: [(String, Shape)] = [
        ("name", .string), ("seed", .int32), ("founded", .int32), ("id", .string), ("mods", .list(.group(mod, sameBy: ["id"]))),
        ("mayor", .added(.string, default: .null)),
    ]

    static let publicServiceYear: [(String, Shape)] = [("service", .string), ("request", .int32), ("funded", .int32)]
    static func modPay(_ money: Shape) -> [(String, Shape)] { [("mod", .string), ("id", .string), ("name", .string), ("income", money), ("cost", money)] }
    static let modChange: [(String, Shape)] = [("effect", .string), ("amount", .int32)]
    static let modEffect: [(String, Shape)] = [
        ("mod", .string), ("id", .string), ("name", .string), ("money", .int32), ("countsLeft", .optional(.int32)),
        ("changes", .list(.group(modChange, sameBy: ["effect"]))),
    ]
    static let budgetYear: [(String, Shape)] = [
        ("taxRate", .int32), ("taxIncome", .int32), ("roadRequest", .int32), ("roadFunded", .int32),
        ("fireRequest", .int32), ("fireFunded", .int32), ("policeRequest", .int32), ("policeFunded", .int32), ("cut", .bool),
        ("ordinanceIncome", .int32), ("ordinanceCost", .int32), ("dealIncome", .int32), ("dealCost", .int32),
        ("powerCost", .added(.int32, default: .int(0))), ("venueCost", .added(.int32, default: .int(0))),
        ("loanCost", .added(.int32, default: .int(0))), ("loanMissed", .added(.int32, default: .int(0))),
        ("grantIncome", .added(.int32, default: .int(0))),
        ("publicServices", .added(.list(.group(publicServiceYear, sameBy: ["service"])), default: .array([]))),
        ("modPay", .added(.list(.group(modPay(.int32), sameBy: ["mod", "id"])), default: .array([]))),
    ]
    static let loan: [(String, Shape)] = [("lender", .string), ("owed", .int32), ("payment", .int32), ("overdue", .int32), ("waits", .bool)]
    static let ordinanceLevel: [(String, Shape)] = [("ordinance", .string), ("level", .string)]
    static let publicServiceFunding: [(String, Shape)] = [("service", .string), ("percent", .int32)]
    static let publicServicePay: [(String, Shape)] = [("service", .string), ("paid", .int64), ("effect", .int32)]
    static let budget: [(String, Shape)] = [
        ("taxEffect", .int32), ("roadEffect", .int32), ("fireEffect", .int32), ("policeEffect", .int32),
        ("taxFund", .int64), ("roadFund", .int64), ("fireFund", .int64), ("policeFund", .int64),
        ("ordinanceIncomeFund", .int64), ("ordinanceCostFund", .int64), ("dealIncomeFund", .int64), ("dealCostFund", .int64), ("cut", .bool),
        ("lastYear", .fixed(budgetYear)), ("estimated", .fixed(budgetYear)), ("ordinances", .list(.string)),
        ("turnedDown", .added(.list(.string), default: .array([]))),
        ("powerFund", .added(.int64, default: .int(0))), ("venueFund", .added(.int64, default: .int(0))),
        ("loans", .added(.list(.group(loan, sameBy: ["lender"])), default: .array([]))), ("yearsBehind", .added(.int32, default: .int(0))),
        ("ordinanceLevels", .added(.list(.group(ordinanceLevel, sameBy: ["ordinance"])), default: .array([]))),
        ("publicServiceFunding", .added(.list(.group(publicServiceFunding, sameBy: ["service"])), default: .array([]))),
        ("publicServicePay", .added(.list(.group(publicServicePay, sameBy: ["service"])), default: .array([]))),
        ("modEffects", .added(.list(.group(modEffect, sameBy: ["mod", "id"])), default: .array([]))),
        ("modPay", .added(.list(.group(modPay(.int64), sameBy: ["mod", "id"])), default: .array([]))),
        ("mostPeople", .added(.optional(.int32), default: .null)),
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
        ("buildingCapacity", .added(.int32, default: .int(0))),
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
    static let deal: [(String, Shape)] = [("side", .string), ("kind", .string), ("power", .int32), ("money", .int32), ("endStep", .int64)]
    static let offer: [(String, Shape)] = [
        ("side", .string), ("kind", .string), ("power", .int32), ("money", .int32), ("years", .int32), ("expiresStep", .int64),
    ]
    static let nextDoor: [(String, Shape)] = [("side", .string), ("name", .string), ("people", .int32), ("joined", .list(.string))]
    static let money: [(String, Shape)] = [("side", .string), ("sent", .int64), ("received", .int64)]
    static let terms: [(String, Shape)] = [("kind", .string), ("power", .int32), ("money", .int32), ("years", .int32)]
    static let contract: [(String, Shape)] = [
        ("number", .int32), ("terms", .fixed(terms)), ("startStep", .int64), ("months", .int32), ("delivered", .int32), ("paid", .int64),
    ]
    static let contracts: [(String, Shape)] = [
        ("side", .string), ("offered", .fixed(terms)), ("asked", .fixed(terms)), ("agreed", .int32), ("broken", .int32),
        ("contract", .group(contract, sameBy: ["number"])),
    ]
    static let town: [(String, Shape)] = [("side", .string), ("id", .string), ("name", .string)]
    static let neighbours: [(String, Shape)] = [
        ("deals", .list(.fixed(deal))), ("offer", .fixed(offer)), ("grudgeUntil", .list(.int64)),
        ("nextDoor", .list(.group(nextDoor, sameBy: ["side"]))), ("money", .list(.group(money, sameBy: ["side"]))),
        ("contracts", .list(.group(contracts, sameBy: ["side"]))), ("renewsDeals", .added(.bool, default: .bool(false))),
        ("renewalsAsked", .added(.list(.string), default: .array([]))),
        ("towns", .added(.list(.group(town, sameBy: ["side"])), default: .array([]))),
    ]
    static let zoneType: [(String, Shape)] = [("id", .string), ("core", .string), ("zones", .ints)]
    static let building: [(String, Shape)] = [("id", .string), ("core", .string), ("centres", .ints)]
    static let vehicles: [(String, Shape)] = [("plane", .ints), ("helicopter", .ints), ("ship", .ints), ("shipTrip", .added(.ints, default: .array([])))]
    static let goal: [(String, Shape)] = [
        ("measure", .string), ("atLeast", .optional(.int32)), ("atMost", .optional(.int32)), ("text", .string),
    ]
    static let action: [(String, Shape)] = [
        ("step", .int64), ("tool", .string), ("fromX", .int32), ("fromY", .int32), ("toX", .int32), ("toY", .int32), ("zoneType", .string),
    ]
    static let event: [(String, Shape)] = [("step", .int64), ("disaster", .string)]
    static let challenge: [(String, Shape)] = [
        ("name", .string), ("description", .string), ("endStep", .int64), ("won", .optional(.bool)),
        ("goals", .list(.fixed(goal))), ("actions", .list(.fixed(action))), ("events", .list(.fixed(event))),
    ]

    /// Where the simulation had got to, a section for each thing that runs it. The histories and what
    /// each tile shows are in the Micropolis city.
    static let resume: [(String, Shape)] = [
        ("random", .string), ("phase", .int32), ("census", .group(census)), ("demand", .group(demand)), ("power", .group(power)),
        ("services", .group(services)), ("community", .group(community)), ("cityMaps", .group(cityMaps)), ("cycle", .group(cycle)),
        ("traffic", .group(traffic)), ("roadTraffic", .group(roadTraffic)), ("rail", .group(rail)), ("pollution", .group(blockMap)),
        ("crime", .group(blockMap)), ("facilities", .group(facilities)), ("vehicles", .group(vehicles)),
    ]
}
