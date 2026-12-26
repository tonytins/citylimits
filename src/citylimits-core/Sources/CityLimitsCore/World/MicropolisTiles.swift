/// Micropolis' tile numbers, and what each means here: every number the game uses lives in this
/// table. The tile sheet is drawn in the same order, so a tile's number is also its drawing, and a
/// Micropolis city file holds the same numbers.
public enum MicropolisTiles {
    /// A number takes the low 10 bits of a tile's word; the rest are flags.
    public static let numberMask = 1023
    /// The flag for a tile with power, the only one CityLimits reads back.
    static let poweredFlag = 1 << 15
    // The flags Micropolis decides by, where CityLimits goes by the number alone: whether power
    // runs through a tile, whether it burns, whether the bulldozer clears it, whether it's
    // animated, and whether it's the centre of a zone or building.
    static let conductsFlag = 1 << 14
    static let burnsFlag = 1 << 13
    static let clearsFlag = 1 << 12
    static let animatedFlag = 1 << 11
    static let centerFlag = 1 << 10

    private static let land = 0
    private static let water = 2
    private static let woods = 37
    private static let firstShore = 5
    private static let shoreVariantOffset = 1
    private static let woodEdgeVariantOffset = 8
    private static let firstRubble = 44
    private static let rubbleTiles = 4
    private static let bridgeAcross = 64
    private static let bridgeDown = 65
    private static let roadAcrossPowerLine = 77
    private static let roadDownPowerLine = 78
    private static let openBridge = 79
    private static let tunnelAcross = 224
    private static let tunnelDown = 225
    private static let railAcrossPowerLine = 221
    private static let railDownPowerLine = 222
    private static let railAcrossRoad = 237
    private static let railDownRoad = 238
    private static let firstWoodedPark = 40
    private static let fountain = 840
    private static let underwaterLineDown = 208
    private static let underwaterLineAcross = 209
    private static let firstHouse = 249
    private static let houses = firstHouse..<(firstHouse + TileState.houseDrawings)

    public static let radiation = 52
    public static let firstFire = 56
    public static let fireFrames = 8
    public static let firstFlood = 48
    public static let floodDrawings = 3

    /// A stadium with a game on, the same stadium drawn full.
    public static let fullStadium = 795

    // Each building's first tile; a tile's number is that plus its part.
    private static let buildings: [TileUse: Int] = [
        .coalPowerPlant: 745, .nuclearPowerPlant: 811, .fireStation: 761, .policeStation: 770,
        .hospital: 405, .church: 414, .stadium: 779, .seaport: 693, .airport: 709,
    ]

    /// The first tile of a building's drawing, which the rest follow row by row, or nil for a use that isn't a building.
    public static func firstTile(of use: TileUse) -> Int? { buildings[use] }

    /// A zone's drawings: its empty zone, and its buildings by land-value class and level, each
    /// nine tiles from its first.
    public struct ZoneDrawings: Sendable {
        public var emptyZone: Int
        public var firstBuilding: Int
        public var levels: Int
        public var valueClasses: Int

        public init(emptyZone: Int, firstBuilding: Int, levels: Int, valueClasses: Int) {
            self.emptyZone = emptyZone
            self.firstBuilding = firstBuilding
            self.levels = levels
            self.valueClasses = valueClasses
        }

        func firstTile(development: Int, valueClass: Int) -> Int {
            guard development > 0 else { return emptyZone }
            let level = min(development, levels) - 1
            let valueClassIndex = min(max(valueClass, 0), valueClasses - 1)
            return firstBuilding + ZoneLayout.parts * (valueClassIndex * levels + level)
        }
    }

    private static let zones: [TileUse: ZoneDrawings] = [
        .residential: ZoneDrawings(emptyZone: 240, firstBuilding: 261, levels: 4, valueClasses: 4),
        .commercial: ZoneDrawings(emptyZone: 423, firstBuilding: 432, levels: 5, valueClasses: 4),
        .industrial: ZoneDrawings(emptyZone: 612, firstBuilding: 621, levels: 4, valueClasses: 2),
    ]

    // Each of these is indexed by the sides a tile joins: north 1, east 2, south 4, west 8.
    private static let powerLines = [210, 211, 210, 212, 211, 211, 213, 217, 210, 215, 210, 216, 214, 219, 218, 220]
    private static let roads = [66, 67, 66, 68, 67, 67, 69, 73, 66, 71, 66, 72, 70, 75, 74, 76]
    private static let rails = [226, 227, 226, 228, 227, 227, 229, 233, 226, 231, 226, 232, 230, 235, 234, 236]
    // Indexed by the sides with water: the shore drawing for the land on the other sides.
    private static let shores = [water, water, water, 15, water, water, 19, 17, water, 11, water, 13, 7, 9, 5, water]
    // Indexed by the sides with trees.
    private static let woodEdges = [woods, woods, woods, 26, woods, woods, 28, 27, woods, 24, woods, 25, 22, 23, 21, woods]

    // MARK: Roads and their traffic

    /// A road's quiet drawings, bridges and roads over power lines included.
    public static let quietRoads = 64...79
    /// The first of light traffic's four frames, each a drawing for every quiet road, in the same order.
    public static let firstLightTraffic = 80
    /// The first of heavy traffic's four frames.
    public static let firstHeavyTraffic = 144
    private static let lastHeavyTraffic = 207

    private static func traffic(road: Int, _ level: TrafficLevel) -> Int {
        guard quietRoads.contains(road) else { return road }
        return switch level {
        case .none: road
        case .light: firstLightTraffic + road - quietRoads.lowerBound
        case .heavy: firstHeavyTraffic + road - quietRoads.lowerBound
        }
    }

    // MARK: Bridges

    // The two halves of a raised bridge: each with the tile its road ends on, and its top beside that.
    private static let raisedAcross = (west: (road: 828, top: 829), east: (road: 830, top: 831))
    private static let raisedDown = (north: (road: 948, top: 949), south: (road: 950, top: 951))

    /// What to draw over a bridge that's up: water where ships pass, and the road raised on either
    /// side, as far as there's bridge to raise.
    public static func openDrawings(of bridge: Drawbridge, on map: TileMap) -> [(x: Int, y: Int, number: Int)] {
        var drawings: [(x: Int, y: Int, number: Int)] = []
        func add(_ number: Int, _ x: Int, _ y: Int) {
            if map.contains(x, y) { drawings.append((x, y, number)) }
        }
        for row in 0..<bridge.depth {
            // The tops rise over the water north or east of the bridge, so only that side's has them.
            if bridge.runsAcross {
                let y = bridge.y + row
                for step in Drawbridge.gap { add(water, bridge.x + step, y) }
                for (x, half) in [(bridge.x - 2, raisedAcross.west), (bridge.x + 2, raisedAcross.east)] where map.state(atOrDefault: x, y).isBridge {
                    add(half.road, x, y)
                    if row == 0 { add(half.top, x, y - 1) }
                }
            } else {
                let x = bridge.x + row
                for step in Drawbridge.gap { add(water, x, bridge.y + step) }
                for (y, half) in [(bridge.y - 2, raisedDown.north), (bridge.y + 2, raisedDown.south)] where map.state(atOrDefault: x, y).isBridge {
                    add(half.road, x, y)
                    if row == bridge.depth - 1 { add(half.top, x + 1, y) }
                }
            }
        }
        return drawings
    }

    // MARK: A tile's number

    /// The number of a tile from its state, what it joins, and its zone's centre, without the
    /// traffic or the hazard on it. `zoneType` is the drawings of the zone type the tile's zone
    /// is, when it has its own.
    public static func number(
        _ state: TileState, roads joinedRoads: Sides, lines: Sides, rails joinedRails: Sides, ground: Sides,
        center: TileState, zoneType: ZoneDrawings? = nil, x: Int, y: Int
    ) -> Int {
        // A bridge, a tunnel, or a line under water runs down only when it joins nothing across.
        func runsDown(_ sides: Sides) -> Bool { !sides.isDisjoint(with: [.north, .south]) && sides.isDisjoint(with: [.east, .west]) }
        switch state.use {
        case .railAcrossRoad: return railAcrossRoad
        case .railDownRoad: return railDownRoad
        case .railAcrossPowerLine: return railAcrossPowerLine
        case .railDownPowerLine: return railDownPowerLine
        case .rail: return state.kind == .water ? (runsDown(joinedRails) ? tunnelDown : tunnelAcross) : rails[Int(joinedRails.rawValue & 15)]
        case .roadAcrossPowerLine: return roadAcrossPowerLine
        case .roadDownPowerLine: return roadDownPowerLine
        case .powerLine:
            return state.kind == .water ? (runsDown(lines) ? underwaterLineDown : underwaterLineAcross) : powerLines[Int(lines.rawValue & 15)]
        case .park:
            let look = Parks.look(x, y)
            return look == Parks.fountainLook ? fountain : firstWoodedPark + look
        case .road:
            return state.kind == .water ? (runsDown(joinedRoads) ? bridgeDown : bridgeAcross) : roads[Int(joinedRoads.rawValue & 15)]
        default:
            break
        }
        if let first = buildings[state.use] { return first + state.zonePart }
        // Micropolis has nothing 2 by 2. What it is comes from elsewhere, and this is what stands in for it.
        if state.use == .smallBuilding { return powerLines[Int(Sides.all.rawValue)] }
        if let drawings = zoneType ?? zones[state.use] {
            if center.development == 0 && state.hasHouse { return firstHouse + state.house - 1 }
            return drawings.firstTile(development: center.development, valueClass: center.valueClass) + state.zonePart
        }
        // The same tile always picks the same drawing, so the ground doesn't flicker as the view moves.
        let variant = x * 7 + y * 13
        switch state.kind {
        case .water: return varied(shores[Int(ground.rawValue & 15)], open: water, offset: shoreVariantOffset, variant)
        case .trees: return varied(woodEdges[Int(ground.rawValue & 15)], open: woods, offset: woodEdgeVariantOffset, variant)
        case .rubble: return firstRubble + variant % rubbleTiles
        case .grass: return land
        }
    }

    // An edge drawing, or its second drawing on every other tile; the open drawing has no second.
    private static func varied(_ tile: Int, open: Int, offset: Int, _ variant: Int) -> Int {
        tile == open ? tile : tile + offset * (variant % 2)
    }

    /// The number of a tile on the map, without the traffic or the hazard on it.
    public static func number(on map: TileMap, _ x: Int, _ y: Int, zoneType: ZoneDrawings? = nil) -> Int {
        number(
            map[x, y], roads: Network.road.connections(x, y, on: map), lines: Network.power.connections(x, y, on: map),
            rails: Network.rail.connections(x, y, on: map), ground: map.terrainSides(x, y), center: map.centerState(x, y),
            zoneType: zoneType, x: x, y: y)
    }

    public static func flood(_ x: Int, _ y: Int) -> Int {
        firstFlood + Int((UInt32(truncatingIfNeeded: x * 7) &+ UInt32(truncatingIfNeeded: y * 13)) % UInt32(floodDrawings))
    }

    // MARK: What a number means

    /// A part of a zone or building, as a tile's number names it.
    struct BuildingPart: Hashable, Sendable {
        var use: TileUse
        var development: Int
        var valueClass: Int
        var part: Int

        var isCenter: Bool { part == Footprint.centerPart(use.footprint) }
    }

    enum Meaning: Hashable, Sendable {
        /// Ground, or something a single tile holds whole, with the traffic on it.
        case tile(TileState, TrafficLevel)
        case hazard(Hazard)
        case building(BuildingPart)
        /// A house, from 1, on an outer tile of the empty residential zone around it.
        case house(Int)
        /// An animation, or a number the sheet doesn't have.
        case unused
    }

    static func meaning(of number: Int) -> Meaning {
        meanings.indices.contains(number) ? meanings[number] : .unused
    }

    private static let meanings: [Meaning] = {
        var parts: [Int: BuildingPart] = [:]
        func add(_ first: Int, _ use: TileUse, development: Int = 0, valueClass: Int = 0) {
            for part in 0..<Footprint.parts(use.footprint) {
                parts[first + part] = BuildingPart(use: use, development: development, valueClass: valueClass, part: part)
            }
        }
        for (use, first) in buildings { add(first, use) }
        add(fullStadium, .stadium)
        for (use, drawings) in zones {
            add(drawings.emptyZone, use)
            for valueClass in 0..<drawings.valueClasses {
                for level in 1...drawings.levels {
                    add(drawings.firstTile(development: level, valueClass: valueClass), use, development: level, valueClass: valueClass)
                }
            }
        }
        return (0...numberMask).map { number in parts[number].map(Meaning.building) ?? loneMeaning(of: number) }
    }()

    // What a number means when it isn't part of a building.
    private static func loneMeaning(of number: Int) -> Meaning {
        func quiet(_ kind: TileKind, _ use: TileUse = .none) -> Meaning { .tile(TileState(kind, use), .none) }
        switch number {
        case land...1: return quiet(.grass)
        case water...20: return quiet(.water)
        case 21...39: return quiet(.trees)
        case firstWoodedPark...43, fountain...843: return quiet(.grass, .park)
        case firstRubble...47: return quiet(.rubble)
        case firstFlood...51: return .hazard(.flood)
        case radiation...55: return .hazard(.radiation)
        case firstFire...63: return .hazard(.fire)
        case quietRoads.lowerBound...lastHeavyTraffic: return road(number)
        case underwaterLineDown...underwaterLineAcross: return quiet(.water, .powerLine)
        case 210...220: return quiet(.grass, .powerLine)
        case railAcrossPowerLine: return quiet(.grass, .railAcrossPowerLine)
        case railDownPowerLine: return quiet(.grass, .railDownPowerLine)
        case tunnelAcross...tunnelDown: return quiet(.water, .rail)
        case 226...236: return quiet(.grass, .rail)
        case railAcrossRoad: return quiet(.grass, .railAcrossRoad)
        case railDownRoad: return quiet(.grass, .railDownRoad)
        case houses: return .house(number - firstHouse + 1)
        // Micropolis' raised bridges.
        case 828...831, 948...951: return quiet(.water, .road)
        default: return .unused
        }
    }

    // The quiet roads' drawings repeat in each frame of traffic.
    private static func road(_ number: Int) -> Meaning {
        let level: TrafficLevel = number < firstLightTraffic ? .none : number < firstHeavyTraffic ? .light : .heavy
        let state = switch quietRoads.lowerBound + (number - quietRoads.lowerBound) % quietRoads.count {
        case bridgeAcross, bridgeDown, openBridge: TileState(.water, .road)
        case roadAcrossPowerLine: TileState(.grass, .roadAcrossPowerLine)
        case roadDownPowerLine: TileState(.grass, .roadDownPowerLine)
        default: TileState(.grass, .road)
        }
        return .tile(state, level)
    }

    // MARK: Micropolis' flags

    // The outer tile of a nuclear plant that Micropolis animates.
    private static let nuclearSwirlPart = 9

    /// The flags Micropolis keeps beside a tile's number, other than power, as its tools and its
    /// simulation set them. It goes by them rather than the number to burn, clear, and power a
    /// tile and to find a zone's centre.
    static func flags(of number: Int) -> Int {
        switch meaning(of: number) {
        case .building(let piece): buildingFlags(piece)
        case .house: conductsFlag | burnsFlag | clearsFlag
        case .hazard(let hazard): hazard == .fire ? animatedFlag : 0
        case .tile(let state, let level): tileFlags(state, number) | (level == .none ? 0 : animatedFlag)
        case .unused: 0
        }
    }

    private static func buildingFlags(_ piece: BuildingPart) -> Int {
        var flags = conductsFlag | burnsFlag
        if piece.isCenter {
            flags |= centerFlag
            // The zones, and the hospitals and churches that grow on them, can be cleared too.
            if piece.use.isZone || piece.use.isCommunityBuilding { flags |= clearsFlag }
        }
        if piece.use == .nuclearPowerPlant && piece.part == nuclearSwirlPart { flags |= animatedFlag }
        return flags
    }

    private static func tileFlags(_ state: TileState, _ number: Int) -> Int {
        switch state.use {
        case .powerLine, .railAcrossPowerLine, .railDownPowerLine, .roadAcrossPowerLine, .roadDownPowerLine:
            return conductsFlag | clearsFlag | (state.kind == .water ? 0 : burnsFlag)
        case .road, .rail, .railAcrossRoad, .railDownRoad:
            return clearsFlag | (state.kind == .water ? 0 : burnsFlag)
        case .park:
            return clearsFlag | burnsFlag | (number >= fountain ? animatedFlag : 0)
        default:
            return switch state.kind {
            case .grass: 0
            // A shore can be cleared; open water can't.
            case .water: number >= firstShore ? clearsFlag : 0
            case .trees: clearsFlag | burnsFlag
            case .rubble: clearsFlag
            }
        }
    }

    // MARK: A whole map

    /// A map read from its words, with the traffic and the hazard on each tile, row by row.
    struct Contents {
        var map: TileMap
        var traffic: [TrafficLevel]
        var hazards: [Hazard?]
    }

    /// The map as Micropolis' words, row by row: each tile's number, with its traffic and its
    /// hazard, and its flags; whether a building has power is on its centre. A zone is written as
    /// its core zone; its zone type isn't in the words. A small building is written as power lines, which
    /// is what it is to a version that doesn't know it.
    static func words(_ map: TileMap, _ hazards: Hazards, _ traffic: TrafficMap) -> [Int] {
        var words: [Int] = []
        words.reserveCapacity(map.width * map.height)
        for y in 0..<map.height {
            for x in 0..<map.width {
                let number = switch hazards.hazard(x, y) {
                case .fire: firstFire + (x * 3 + y * 5) % fireFrames
                case .flood: flood(x, y)
                case .radiation: radiation
                case nil: Self.traffic(road: Self.number(on: map, x, y), traffic.level(x, y))
                }
                words.append(number | flags(of: number) | (map[x, y].powered ? poweredFlag : 0))
            }
        }
        return words
    }

    /// Reads a map `words` wrote, refusing it on the first tile that can't be right. Ground inside
    /// a building's footprint is a hole in it, as a fire leaves.
    static func read(_ words: [Int], width: Int, height: Int) throws(FormatError) -> Contents {
        guard width > 0, height > 0, words.count == width * height else {
            throw FormatError("map: a \(width) by \(height) map doesn't have \(words.count) tiles.")
        }
        let meanings = words.map { meaning(of: $0 & numberMask) }
        let (owners, problem) = owners(meanings, width: width, height: height)
        if let problem { throw problem }

        var tiles: [TileState] = []
        tiles.reserveCapacity(words.count)
        var traffic = Array(repeating: TrafficLevel.none, count: words.count)
        var hazards = [Hazard?](repeating: nil, count: words.count)
        for index in words.indices {
            let (x, y) = (index % width, index / width)
            switch meanings[index] {
            case .tile(let state, let level):
                tiles.append(state)
                traffic[index] = level
            case .hazard(let hazard):
                tiles.append(hazard.ground)
                hazards[index] = hazard
            case .building(let piece):
                guard let owner = owners[index], case .building(var whole) = meanings[owner.center] else {
                    throw FormatError("map at \(x), \(y): part of a \(piece.use) has no centre.")
                }
                whole.part = owner.part
                guard piece == whole else {
                    throw FormatError("map at \(x), \(y): part \(piece.part) of a \(piece.use) is where part \(whole.part) of a \(whole.use) should be.")
                }
                tiles.append(
                    piece.isCenter
                        ? TileState(
                            .grass, piece.use, development: piece.development, zonePart: piece.part, valueClass: piece.valueClass,
                            powered: words[index] & poweredFlag != 0)
                        : TileState(.grass, piece.use, zonePart: piece.part))
            case .house(let house):
                guard let owner = owners[index], case .building(let zone) = meanings[owner.center], zone.use == .residential, zone.development == 0 else {
                    throw FormatError("map at \(x), \(y): a house isn't on an empty residential zone.")
                }
                tiles.append(TileState(.grass, .residential, zonePart: owner.part, house: house))
            case .unused:
                throw FormatError("map at \(x), \(y): \(words[index] & numberMask) isn't a tile a city has.")
            }
        }
        return Contents(map: TileMap(width: width, height: height, tiles: tiles)!, traffic: traffic, hazards: hazards)
    }

    /// A map from Micropolis itself made fit for `read`, and how many tiles of broken buildings it
    /// had, which become bare ground: parts with no centre, and a centre whose building runs off
    /// the map or onto another, as a few of Micropolis' own cities have. Micropolis redraws a building's animated tiles
    /// and the holes in it as it runs, so each tile of one is put back, other than rubble and
    /// hazards, which are holes here too. Traffic is left out, since Micropolis counts it afresh.
    static func repaired(_ given: [Int], width: Int, height: Int) -> (words: [Int], broken: Int) {
        let meanings = given.map { meaning(of: $0 & numberMask) }
        let (owners, _) = owners(meanings, width: width, height: height)
        var words = given
        var broken = 0
        for index in words.indices {
            let flags = given[index] & ~numberMask
            if let owner = owners[index], case .building(let zone) = meanings[owner.center] {
                switch meanings[index] {
                case .hazard: continue
                case .tile(let state, _) where state == TileState(.rubble): continue
                case .house where zone.use == .residential && zone.development == 0: continue
                default:
                    let center = given[owner.center] & numberMask
                    words[index] = center - Footprint.centerPart(zone.use.footprint) + owner.part | flags
                }
                continue
            }
            switch meanings[index] {
            case .building, .house:
                broken += 1
                words[index] = land
            case .unused: words[index] = land
            case .tile(_, let level) where level != .none:
                words[index] = quietRoads.lowerBound + (given[index] & numberMask - quietRoads.lowerBound) % quietRoads.count | flags
            case .tile, .hazard: break
            }
        }
        return (words, broken)
    }

    // The building whose footprint covers each tile, by its centre's index, and which part of it
    // the tile is, with what is wrong with the first building that doesn't fit, which has none.
    private static func owners(_ meanings: [Meaning], width: Int, height: Int) -> (owners: [(center: Int, part: Int)?], problem: FormatError?) {
        var owners = [(center: Int, part: Int)?](repeating: nil, count: meanings.count)
        var problem: FormatError?
        for (index, meaning) in meanings.enumerated() {
            guard case .building(let piece) = meaning, piece.isCenter else { continue }
            let (x, y) = (index % width, index / width)
            let tiles = (0..<Footprint.parts(piece.use.footprint)).map { part in
                let offset = Footprint.offsetFromCenter(part: part, size: piece.use.footprint)
                return (x: x + offset.dx, y: y + offset.dy)
            }
            guard tiles.allSatisfy({ (0..<width).contains($0.x) && (0..<height).contains($0.y) }) else {
                problem = problem ?? FormatError("map at \(x), \(y): the \(piece.use) centred here runs off the map.")
                continue
            }
            guard tiles.allSatisfy({ owners[$0.y * width + $0.x] == nil }) else {
                problem = problem ?? FormatError("map at \(x), \(y): the \(piece.use) centred here overlaps another building.")
                continue
            }
            for (part, tile) in tiles.enumerated() { owners[tile.y * width + tile.x] = (index, part) }
        }
        return (owners, problem)
    }
}
