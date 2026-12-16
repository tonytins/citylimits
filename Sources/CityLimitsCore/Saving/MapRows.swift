/// How a city taken whole holds its map: as rows of characters, a layer for each part of a tile.
/// Rail and stadiums, seaports, and airports are saved in parts of their own, so the map holds what lies
/// beneath them; a hole in a standing building is written whole, and the fire part marks it.
enum MapRows {
    static let maxSide = 1024
    private static let noPart: Character = "."

    static let groundChars: [TileKind: Character] = [.grass: ".", .water: "~", .trees: "T", .rubble: "#"]
    static let useChars: [TileUse: Character] = [
        .none: ".", .road: "=", .residential: "R", .commercial: "C", .industrial: "I", .coalPowerPlant: "c",
        .nuclearPowerPlant: "n", .powerLine: "+", .roadAcrossPowerLine: "x", .roadDownPowerLine: "y",
        .fireStation: "F", .policeStation: "P", .park: "k", .hospital: "H", .church: "U",
    ]
    private static let groundOf = Dictionary(uniqueKeysWithValues: groundChars.map { ($1, $0) })
    private static let useOf = Dictionary(uniqueKeysWithValues: useChars.map { ($1, $0) })

    /// What a tile holds once rail and the facilities are set aside, as the map part saves it.
    static func beneath(_ state: TileState) -> TileState {
        switch state.use {
        case .rail: TileState(state.kind)
        case .railAcrossRoad, .railDownRoad: TileState(.grass, .road)
        case .railAcrossPowerLine, .railDownPowerLine: TileState(.grass, .powerLine)
        case .stadium, .seaport, .airport: TileState(state.kind)
        default: state
        }
    }

    /// The map with every hole in a standing building, other than a facility's, drawn whole.
    static func wholeTiles(_ map: TileMap, _ hazards: Hazards) -> [TileState] {
        var tiles: [TileState] = []
        tiles.reserveCapacity(map.width * map.height)
        for y in 0..<map.height {
            for x in 0..<map.width {
                let whole = hazards.isHole(x, y) && !isHoleInFacility(map, hazards, x, y)
                tiles.append(beneath(whole ? hazards.wholeState(x, y) : map[x, y]))
            }
        }
        return tiles
    }

    static func isHoleInFacility(_ map: TileMap, _ hazards: Hazards, _ x: Int, _ y: Int) -> Bool {
        guard let owner = hazards.holeOwner(x, y) else { return false }
        return map[owner.x, owner.y].use.isFacility
    }

    static func encode(_ map: TileMap, _ hazards: Hazards) -> JSON {
        let tiles = wholeTiles(map, hazards)
        var ground: [JSON] = [], use: [JSON] = [], part: [JSON] = [], buildings: [JSON] = [], houses: [JSON] = []
        for y in 0..<map.height {
            var groundRow = "", useRow = "", partRow = ""
            for x in 0..<map.width {
                let state = tiles[y * map.width + x]
                groundRow.append(groundChars[state.kind]!)
                useRow.append(useChars[state.use]!)
                partRow.append(state.hasFootprint ? Character(String(state.zonePart, radix: 16)) : noPart)
                if state.isBuildingCenter {
                    buildings.append(.object([
                        ("x", .int(x)), ("y", .int(y)), ("development", .int(state.development)),
                        ("valueClass", .int(state.valueClass)), ("powered", .bool(state.powered)),
                    ]))
                } else if state.hasHouse {
                    houses.append(.object([("x", .int(x)), ("y", .int(y)), ("house", .int(state.house))]))
                }
            }
            ground.append(.string(groundRow))
            use.append(.string(useRow))
            part.append(.string(partRow))
        }
        return .object([
            ("width", .int(map.width)), ("height", .int(map.height)), ("ground", .array(ground)), ("use", .array(use)),
            ("part", .array(part)), ("buildings", .array(buildings)), ("houses", .array(houses)),
        ])
    }

    static func decode(_ value: JSON) throws(FormatError) -> TileMap {
        var fields = try JSONFields(value, at: "map")
        let width = try fields.requiredInt("width", in: 1...maxSide)
        let height = try fields.requiredInt("height", in: 1...maxSide)
        let ground = try rows(&fields, "ground", width, height)
        let uses = try rows(&fields, "use", width, height)
        let parts = try rows(&fields, "part", width, height)

        var centres: [Int: (development: Int, valueClass: Int, powered: Bool)] = [:]
        for (index, item) in (try fields.array("buildings") ?? []).enumerated() {
            var building = try JSONFields(item, at: "map.buildings[\(index)]")
            let x = try building.requiredInt("x"), y = try building.requiredInt("y")
            let entry = (
                development: try building.int("development", in: 0...TileState.maxDevelopment) ?? 0,
                valueClass: try building.int("valueClass", in: 0...TileState.maxValueClass) ?? 0,
                powered: try building.bool("powered") ?? false)
            try building.finish(noun: "a building has")
            guard (0..<width).contains(x), (0..<height).contains(y) else { throw FormatError("map.buildings: \(x), \(y) is off the map.") }
            guard centres.updateValue(entry, forKey: y * width + x) == nil else { throw FormatError("map.buildings: \(x), \(y) is listed twice.") }
        }
        var houses: [Int: Int] = [:]
        for (index, item) in (try fields.array("houses") ?? []).enumerated() {
            var house = try JSONFields(item, at: "map.houses[\(index)]")
            let x = try house.requiredInt("x"), y = try house.requiredInt("y")
            let drawing = try house.requiredInt("house", in: 0...TileState.houseDrawings)
            try house.finish(noun: "a house has")
            guard (0..<width).contains(x), (0..<height).contains(y) else { throw FormatError("map.houses: \(x), \(y) is off the map.") }
            guard houses.updateValue(drawing, forKey: y * width + x) == nil else { throw FormatError("map.houses: \(x), \(y) is listed twice.") }
        }
        try fields.finish(noun: "the map has")

        var tiles: [TileState] = []
        tiles.reserveCapacity(width * height)
        for y in 0..<height {
            for x in 0..<width {
                let at = "map at \(x), \(y)"
                guard let kind = groundOf[ground[y][x]] else { throw FormatError("\(at): '\(ground[y][x])' isn't a kind of ground.") }
                guard let use = useOf[uses[y][x]] else { throw FormatError("\(at): '\(uses[y][x])' isn't a use.") }
                let size = use.footprint
                let part: Int
                if size == 1 {
                    guard parts[y][x] == noPart else { throw FormatError("\(at): a \(use) tile has no footprint part, so its part is '\(noPart)'.") }
                    part = 0
                } else {
                    guard let digit = parts[y][x].hexDigitValue, digit < Footprint.parts(size) else {
                        throw FormatError("\(at): '\(parts[y][x])' isn't a part of a \(size) by \(size) \(use).")
                    }
                    part = digit
                }
                let building = centres[y * width + x]
                tiles.append(TileState(
                    kind, use, development: building?.development ?? 0, zonePart: part, valueClass: building?.valueClass ?? 0,
                    house: houses[y * width + x] ?? 0, powered: building?.powered ?? false))
            }
        }
        let map = TileMap(width: width, height: height, tiles: tiles)!
        try checkFootprints(map)
        for index in centres.keys where !map[index % width, index / width].isBuildingCenter {
            throw FormatError("map.buildings: \(index % width), \(index / width) isn't the centre of a building.")
        }
        for index in houses.keys where map[index % width, index / width].house == 0 {
            throw FormatError("map.houses: \(index % width), \(index / width) isn't a residential zone's outer tile.")
        }
        return map
    }

    private static func rows(_ fields: inout JSONFields, _ name: String, _ width: Int, _ height: Int) throws(FormatError) -> [[Character]] {
        let rows = try fields.strings(name) ?? []
        guard rows.count == height else { throw FormatError("map.\(name): needs \(height) rows, not \(rows.count).") }
        var result: [[Character]] = []
        for (y, row) in rows.enumerated() {
            let characters = Array(row)
            guard characters.count == width else { throw FormatError("map.\(name)[\(y)]: needs \(width) characters, not \(characters.count).") }
            result.append(characters)
        }
        return result
    }

    static func checkFootprints(_ map: TileMap) throws(FormatError) {
        for y in 0..<map.height {
            for x in 0..<map.width where map[x, y].hasFootprint {
                let state = map[x, y]
                let size = state.use.footprint
                let offset = Footprint.offsetFromCenter(part: state.zonePart, size: size)
                let (centreX, centreY) = (x - offset.dx, y - offset.dy)
                for part in 0..<Footprint.parts(size) {
                    let step = Footprint.offsetFromCenter(part: part, size: size)
                    let (tileX, tileY) = (centreX + step.dx, centreY + step.dy)
                    guard map.contains(tileX, tileY), map[tileX, tileY].use == state.use, map[tileX, tileY].zonePart == part else {
                        throw FormatError("map at \(x), \(y): the \(state.use) it belongs to isn't whole; its part \(part) should be at \(tileX), \(tileY).")
                    }
                }
            }
        }
    }

    static func appendUInt16(_ value: Int, to bytes: inout [UInt8]) {
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        bytes.append(UInt8(truncatingIfNeeded: value))
    }

    static func readUInt16(_ bytes: ArraySlice<UInt8>, _ at: Int) -> Int { Int(bytes[at]) << 8 | Int(bytes[at + 1]) }

    // MARK: Per-tile layers

    /// A layer as rows of characters, one for each tile.
    static func layer(_ map: TileMap, _ character: (Int, Int) -> Character) -> JSON {
        .array((0..<map.height).map { y in .string(String((0..<map.width).map { x in character(x, y) })) })
    }

    /// Reads a layer's rows, calling `apply` with each tile's character that isn't `.`.
    static func readLayer(
        _ rows: [String]?, _ at: String, _ map: TileMap, _ apply: (Int, Int, Character) throws(FormatError) -> Void
    ) throws(FormatError) {
        guard let rows, rows.count == map.height else { throw FormatError("\(at): needs \(map.height) rows.") }
        for (y, row) in rows.enumerated() {
            let characters = Array(row)
            guard characters.count == map.width else { throw FormatError("\(at)[\(y)]: needs \(map.width) characters.") }
            for (x, character) in characters.enumerated() where character != "." {
                try apply(x, y, character)
            }
        }
    }
}
