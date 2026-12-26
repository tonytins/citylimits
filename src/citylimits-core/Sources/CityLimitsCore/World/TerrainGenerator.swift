/// Lays out a new map's ground from a seed, as Micropolis does: rivers and lakes, or one map in
/// ten an island, then woods. The same seed and settings make the same map.
///
/// What's chosen in the settings changes only its own part of the land. The seed's own rolls are
/// taken whether or not what they place is wanted, and what's added has rolls apart from them.
public enum TerrainGenerator {
    private static let islandChancePercent = 10
    // The island's land starts this far in from the edge, and the sea eats up to this far into it.
    private static let islandInset = 5
    private static let islandReach = 18
    // The rivers start at least this far from the left and right edges, and the top and bottom.
    private static let riverMarginX = 40
    private static let riverMarginY = 33
    // A river goes back to its usual heading about one step in ten; otherwise a roll of 0 to 200
    // above 90 turns it one way, and another the other way.
    private static let riverStraightenChance = 10
    private static let riverVeerAbove = 90
    private static let lakeMargin = 10
    private static let lakeSpread = 6
    private static let mostLakes = 10
    private static let fewestWoods = 50
    private static let moreWoods = 100
    private static let shortestWood = 50
    private static let longerWood = 150
    // How many tiles across a splash of water usually is.
    private static let wideSplash = 9
    private static let narrowSplash = 6
    // A lake in the middle has up to this many splashes around it for each city, and reaches this
    // share of the map from its middle.
    private static let middleSplashes = 60
    private static let middleShare = 6

    // What has rolls apart from the seed's own.
    private enum Extra: Int32 {
        case north = 1, east, south, west, middleLake, moreLakes

        init(_ side: Side) {
            self = switch side {
            case .north: .north
            case .east: .east
            case .south: .south
            case .west: .west
            }
        }

        func generator(seed: Int32) -> SeededGenerator {
            // An odd number far from the small ones, so near seeds don't share their extras.
            SeededGenerator(seed: seed ^ (rawValue &* 0x3C6E_F35F))
        }
    }

    // The eight headings, clockwise from north; a heading is taken modulo 8.
    private static let headings: [(dx: Int, dy: Int)] = [
        (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1),
    ]

    public static func generate(
        seed: Int32, settings: TerrainSettings = TerrainSettings(), width: Int = TileMap.defaultWidth, height: Int = TileMap.defaultHeight
    ) -> TileMap {
        generate(seed: seed, settings: settings, width: width, height: height, sharedBy: 1)
    }

    /// `cities` is how many share the land, as it has lakes and woods for each of them.
    static func generate(
        seed: Int32, settings: TerrainSettings = TerrainSettings(), width: Int, height: Int, sharedBy cities: Int
    ) -> TileMap {
        var land = Land(width: width, height: height)
        var random = SeededGenerator(seed: seed)

        if random.next(in: 0..<100) < islandChancePercent, settings.leavesShapeToSeed {
            makeIsland(&land, &random)
        } else {
            let startX = between(&random, riverMarginX, width - riverMarginX, width)
            let startY = between(&random, riverMarginY, height - riverMarginY - 1, height)
            layRivers(&land, &random, startX, startY, settings)
            layLakes(&land, &random, seed: seed, settings, sharedBy: cities)
        }
        if settings.middle == .lake { layMiddleLake(&land, seed: seed, settings, sharedBy: cities) }
        for side in Side.allCases where settings.sea.contains(side) { layCoast(&land, side, seed: seed) }

        plantWoods(&land, &random, settings, sharedBy: cities)
        return TileMap(width: width, height: height, terrain: land.tiles)
    }

    // A place from low to high, or the middle of the side when the map is too small for the range.
    private static func between(_ random: inout SeededGenerator, _ low: Int, _ high: Int, _ size: Int) -> Int {
        high >= low ? random.next(in: low..<(high + 1)) : size / 2
    }

    // The smaller of two rolls, so a splash lands near the edge more often than far from it.
    private static func nearEdge(_ random: inout SeededGenerator) -> Int {
        let first = random.next(in: 0..<(islandReach + 1))
        let second = random.next(in: 0..<(islandReach + 1))
        return min(first, second)
    }

    private static func makeIsland(_ land: inout Land, _ random: inout SeededGenerator) {
        let (width, height) = (land.width, land.height)
        for index in land.tiles.indices { land.tiles[index] = .water }
        for y in islandInset..<max(islandInset, height - islandInset) {
            for x in islandInset..<max(islandInset, width - islandInset) {
                land[x, y] = .grass
            }
        }

        // The sea bites into the coast at random depths, so it isn't a straight line.
        for x in stride(from: 0, to: width - islandInset, by: 2) {
            for side in [Side.north, .south] { biteCoast(&land, &random, side, at: x) }
        }
        for y in stride(from: 0, to: height - islandInset, by: 2) {
            for side in [Side.west, .east] { biteCoast(&land, &random, side, at: y) }
        }
    }

    // One bite out of a side's coast, `along` tiles from its start, and a small one at the edge
    // itself. Returns how far in it is.
    @discardableResult
    private static func biteCoast(_ land: inout Land, _ random: inout SeededGenerator, _ side: Side, at along: Int) -> Int {
        let depth = nearEdge(&random)
        switch side {
        case .north:
            land.splash(along, depth, size: wideSplash)
            land.splash(along, 0, size: narrowSplash)
        case .south:
            land.splash(along, land.height - 10 - depth, size: wideSplash)
            land.splash(along, land.height - 6, size: narrowSplash)
        case .west:
            land.splash(depth, along, size: wideSplash)
            land.splash(0, along, size: narrowSplash)
        case .east:
            land.splash(land.width - 10 - depth, along, size: wideSplash)
            land.splash(land.width - 6, along, size: narrowSplash)
        }
        return depth
    }

    // Open sea along the whole of a side, with a coast as an island's.
    private static func layCoast(_ land: inout Land, _ side: Side, seed: Int32) {
        var random = Extra(side).generator(seed: seed)
        let isLevel = side == .north || side == .south
        let (length, depth) = isLevel ? (land.width, land.height) : (land.height, land.width)
        let isFar = side == .south || side == .east
        func flood(_ along: Int, inward: Int) {
            for inward in 0..<min(inward, depth) where (0..<length).contains(along) {
                let across = isFar ? depth - 1 - inward : inward
                if isLevel { land[along, across] = .water } else { land[across, along] = .water }
            }
        }
        for along in 0..<length { flood(along, inward: islandInset) }
        // It starts early, so that the first bites are as thick as the rest.
        for along in stride(from: -wideSplash / 2, to: length, by: 2) {
            // Out to a bite's middle it's all sea, or specks of land would be left behind it.
            let bitten = biteCoast(&land, &random, side, at: along) + wideSplash / 2
            for column in 3...5 { flood(along + column, inward: bitten) }
        }
    }

    // Two wide rivers run out from the start in opposite directions, then a narrow one wanders off.
    // Their rolls are taken even when the middle is to have no river.
    private static func layRivers(
        _ land: inout Land, _ random: inout SeededGenerator, _ startX: Int, _ startY: Int, _ settings: TerrainSettings
    ) {
        let isLaid = settings.middle == .any || settings.middle == .river
        func size(_ usual: Int) -> Int? { isLaid ? settings.splashSize(usual) : nil }
        let first = random.next(in: 0..<4)
        _ = layRiver(&land, &random, startX, startY, heading: first, usual: first, across: wideSplash, size: size(wideSplash))
        let opposite = (first + 4) % headings.count
        let heading = layRiver(&land, &random, startX, startY, heading: opposite, usual: opposite, across: wideSplash, size: size(wideSplash))
        let usual = random.next(in: 0..<4)
        _ = layRiver(&land, &random, startX, startY, heading: heading, usual: usual, across: narrowSplash, size: size(narrowSplash))
    }

    // Splashes water along a winding path until it runs off the map, and returns its last heading.
    // The path is the one a river `across` tiles wide takes, however wide this one is, or if it's
    // left out, with no `size`.
    private static func layRiver(
        _ land: inout Land, _ random: inout SeededGenerator, _ startX: Int, _ startY: Int,
        heading start: Int, usual: Int, across: Int, size: Int?
    ) -> Int {
        let reach = across / 2
        var (x, y, heading) = (startX, startY, start)
        // A wander that never left the map would never end, so a river is cut off after this many steps.
        var steps = land.width * land.height
        while land.contains(x + reach, y + reach) && steps > 0 {
            steps -= 1
            if let size { land.splash(x, y, size: size, inPlaceOf: across) }
            if random.next(in: 0..<101) < riverStraightenChance {
                heading = usual
            } else {
                if random.next(in: 0..<201) > riverVeerAbove { heading += 1 }
                if random.next(in: 0..<201) > riverVeerAbove { heading -= 1 }
            }
            let step = headings[heading & 7]
            x += step.dx
            y += step.dy
        }
        return heading
    }

    // Fewer lakes than the seed's are the first of them, and more are the seed's and others.
    private static func layLakes(
        _ land: inout Land, _ random: inout SeededGenerator, seed: Int32, _ settings: TerrainSettings, sharedBy cities: Int
    ) {
        let lakes = random.next(in: 0..<(mostLakes + 1)) * cities
        let wanted = TerrainSettings.count(lakes, at: settings.water)
        for number in 0..<lakes { layLake(&land, &random, settings, isLaid: number < wanted) }
        var more = Extra.moreLakes.generator(seed: seed)
        for _ in lakes..<max(lakes, wanted) { layLake(&land, &more, settings, isLaid: true) }
    }

    private static func layLake(_ land: inout Land, _ random: inout SeededGenerator, _ settings: TerrainSettings, isLaid: Bool) {
        let x = between(&random, lakeMargin, land.width - lakeMargin - 1, land.width)
        let y = between(&random, lakeMargin, land.height - lakeMargin, land.height)
        let splashes = random.next(in: 2..<15)
        for _ in 0..<splashes {
            let splashX = x + random.next(in: -lakeSpread..<(lakeSpread + 1))
            let splashY = y + random.next(in: -lakeSpread..<(lakeSpread + 1))
            // Most of a lake is small splashes; one in five is wide.
            let across = random.next(in: 0..<5) == 0 ? wideSplash : narrowSplash
            if isLaid { land.splash(splashX, splashY, size: settings.splashSize(across), inPlaceOf: across) }
        }
    }

    // One big lake over the middle of the map: an oval, with splashes around its shore so it isn't
    // a neat one.
    private static func layMiddleLake(_ land: inout Land, seed: Int32, _ settings: TerrainSettings, sharedBy cities: Int) {
        var random = Extra.middleLake.generator(seed: seed)
        let size = settings.splashSize(wideSplash)
        // How far the usual lake reaches from the middle, each way.
        let (acrossReach, downReach) = (max(1, land.width / middleShare), max(1, land.height / middleShare))
        // Distances from the middle are squared, and in thousandths of the way to the shore.
        func distance(_ dx: Int, _ dy: Int, _ across: Int, _ down: Int) -> Int {
            1000 * dx * dx / (across * across) + 1000 * dy * dy / (down * down)
        }
        let (across, down) = (max(1, acrossReach * size / wideSplash), max(1, downReach * size / wideSplash))
        let (middleX, middleY) = (land.width / 2, land.height / 2)
        for dy in -down...down {
            for dx in -across...across where distance(dx, dy, across, down) <= 1000 && land.contains(middleX + dx, middleY + dy) {
                land[middleX + dx, middleY + dy] = .water
            }
        }
        for _ in 0..<(middleSplashes * cities) {
            let dx = random.next(in: -acrossReach..<(acrossReach + 1))
            let dy = random.next(in: -downReach..<(downReach + 1))
            // One in the corners would be a pond of its own, and one well inside wouldn't show.
            guard (600...1200).contains(distance(dx, dy, acrossReach, downReach)) else { continue }
            let (x, y) = (middleX + dx * size / wideSplash, middleY + dy * size / wideSplash)
            land.splash(x - size / 2, y - size / 2, size: size)
        }
    }

    // Each wood is a random walk that plants trees on the clear land it crosses.
    private static func plantWoods(
        _ land: inout Land, _ random: inout SeededGenerator, _ settings: TerrainSettings, sharedBy cities: Int
    ) {
        let woods = random.next(in: fewestWoods..<(fewestWoods + moreWoods + 1)) * cities
        for _ in 0..<TerrainSettings.count(woods, at: settings.trees) {
            var x = random.next(in: 0..<land.width)
            var y = random.next(in: 0..<land.height)
            let length = random.next(in: shortestWood..<(shortestWood + longerWood + 1))
            for _ in 0..<length {
                let step = headings[random.next(in: 0..<headings.count)]
                x += step.dx
                y += step.dy
                guard land.contains(x, y) else { break }
                if land[x, y] == .grass { land[x, y] = .trees }
            }
        }
        thinWoods(&land)
        thinWoods(&land)
    }

    // A tree the sheet can't draw as part of a wood is cleared. The pass works in place, so a
    // cleared tree can clear the next. The map's edge counts as no tree, so woods thin toward it.
    private static func thinWoods(_ land: inout Land) {
        for y in 0..<land.height {
            for x in 0..<land.width where land[x, y] == .trees {
                var sides: Sides = []
                for step in Sides.steps
                where land.contains(x + step.dx, y + step.dy) && land[x + step.dx, y + step.dy] == .trees {
                    sides.insert(step.side)
                }
                if !isWood(sides) { land[x, y] = .grass }
            }
        }
    }

    // The ground being laid out, before it becomes a map.
    private struct Land {
        let width: Int
        let height: Int
        var tiles: [TileKind]

        init(width: Int, height: Int) {
            precondition(width > 0 && height > 0, "a map needs a size")
            self.width = width
            self.height = height
            tiles = Array(repeating: .grass, count: width * height)
        }

        subscript(x: Int, y: Int) -> TileKind {
            get { tiles[y * width + x] }
            set { tiles[y * width + x] = newValue }
        }

        func contains(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < width && y < height }

        // A rounded splash of water, `size` tiles across, its top-left corner at the point. Distances
        // are in half tiles, so an even square has a centre too.
        mutating func splash(_ left: Int, _ top: Int, size: Int) {
            let reach = size % 2 == 0 ? size : size + 1
            for dy in 0..<size {
                for dx in 0..<size {
                    let distance = abs(2 * dx - (size - 1)) + abs(2 * dy - (size - 1))
                    if distance <= reach && contains(left + dx, top + dy) {
                        self[left + dx, top + dy] = .water
                    }
                }
            }
        }

        // A splash with the same middle as one `usual` tiles across would have there.
        mutating func splash(_ left: Int, _ top: Int, size: Int, inPlaceOf usual: Int) {
            splash(left + (usual - size) / 2, top + (usual - size) / 2, size: size)
        }
    }
}
