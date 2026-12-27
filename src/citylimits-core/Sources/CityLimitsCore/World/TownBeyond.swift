/// The towns of a city's made-up neighbours, on the map of the land around it. Like the land, they're only for
/// show: nothing in a city depends on them, and a save doesn't hold them.
extension LandBeyond {
    /// How many people a town's lot holds, a little fewer than a zone of a grown city, so a town looks its size.
    private static let peopleInALot = 300
    private static let lotsAtOnce = 10
    // Two lots a side, with a street around them.
    private static let block = 2 * ZoneLayout.size + 1
    // How far a town stays from the edge of its own land.
    private static let margin = 6
    // How far from its middle a town is mostly shops.
    private static let downtown = 10

    /// How many lots a town of so many people has, unless its land runs out first. It goes up by several at once, so
    /// a map with the town on it is only drawn again now and then.
    public static func lots(people: Int) -> Int { max(4, people / peopleInALot / lotsAtOnce * lotsAtOnce) }

    /// Builds the town on a side of the city in the middle of `map`, which is `across` times its size either way.
    ///
    /// It grows from the seed, so it's the same town each time, and one with more lots has all of those it had
    /// with fewer. What runs off the city's own map, by how far along that side it does, runs on to it.
    public static func settle(_ side: Side, lots: Int, seed: Int32, crossings: [Int: Connections], on map: TileMap) {
        let (width, height) = (map.width / across, map.height / across)
        let left = side == .west ? 0 : side == .east ? 2 * width : width
        let top = side == .north ? 0 : side == .south ? 2 * height : height
        let land = TileRect(x: left, y: top, width: width, height: height)
        // Not a number the land around the city rolls with.
        var random = SeededGenerator(seed: seed ^ (0x2B4E_19A7 &+ Int32(side.rawValue)))
        // Below the middle, which leaves room for its name.
        let middle = (x: left + width / 2 + random.next(in: -10..<11), y: top + height * 7 / 10 + random.next(in: -4..<5))

        connect(side, crossings, to: middle, in: land, on: map)
        var built = 0
        for lot in plots(around: middle, in: land, &random) where built < lots {
            if build(lot, on: map) { built += 1 }
        }
    }

    // A lot, by its corner, with the corner of its block and what would stand on it.
    private struct Plot {
        let x: Int
        let y: Int
        let blockX: Int
        let blockY: Int
        let use: TileUse
        let order: Int
    }

    // Roads and power lines run straight to the main street, which goes past the town to meet them, and rail runs
    // on through to somewhere else. Where two share a tile, the road is the one that's drawn.
    private static func connect(_ side: Side, _ crossings: [Int: Connections], to middle: (x: Int, y: Int), in land: TileRect, on map: TileMap) {
        let runsDown = side == .north || side == .south
        let start = runsDown ? land.x : land.y
        // From the border out: to the main street, and to the far edge.
        let (border, far) = switch side {
        case .north: (land.y + land.height - 1, land.y)
        case .south: (land.y, land.y + land.height - 1)
        case .west: (land.x + land.width - 1, land.x)
        case .east: (land.x, land.x + land.width - 1)
        }
        let (street, center) = runsDown ? (middle.y, middle.x) : (middle.x, middle.y)
        func lay(_ use: TileUse, along: Int, out: Int) {
            let (x, y) = runsDown ? (along, out) : (out, along)
            if land.contains(x, y) { map.setState(x, y, TileState(map[x, y].kind, use)) }
        }
        for (what, use, end) in [(Connections.power, TileUse.powerLine, street), (.rail, .rail, far), (.road, .road, street)] {
            let places = crossings.filter { $0.value.contains(what) }.map { start + $0.key }
            for along in places {
                for out in min(border, end)...max(border, end) { lay(use, along: along, out: out) }
            }
            guard what == .road, let first = places.min(), let last = places.max() else { continue }
            for along in min(first, center)...max(last, center) { lay(use, along: along, out: street) }
        }
    }

    // Every lot there's room for, from the middle out, a little out of order so the town isn't round.
    private static func plots(around middle: (x: Int, y: Int), in land: TileRect, _ random: inout SeededGenerator) -> [Plot] {
        let size = ZoneLayout.size
        let (columns, rows) = (land.width / block + 1, land.height / block + 1)
        var plots: [Plot] = []
        for row in -rows..<rows {
            for column in -columns..<columns {
                for part in 0..<4 {
                    let (blockX, blockY) = (middle.x + column * block, middle.y + row * block)
                    let (x, y) = (blockX + 1 + part % 2 * size, blockY + 1 + part / 2 * size)
                    let (away, roll) = (random.next(in: 0..<16), random.next(in: 0..<20))
                    guard x >= land.x + margin, y >= land.y + margin, x + size <= land.x + land.width - margin, y + size <= land.y + land.height - margin else { continue }
                    let (dx, dy) = (x + 1 - middle.x, y + 1 - middle.y)
                    let distance = Int(Double(dx * dx + dy * dy).squareRoot())
                    let use: TileUse = distance < downtown ? (roll < 12 ? .commercial : .residential) : roll < 11 ? .residential : roll < 14 ? .commercial : .industrial
                    plots.append(Plot(x: x, y: y, blockX: blockX, blockY: blockY, use: use, order: (distance + away) * 100_000 + plots.count))
                }
            }
        }
        return plots.sorted { $0.order < $1.order }
    }

    // A zone and the streets on its corner, or nothing where there's water or something in the way.
    private static func build(_ plot: Plot, on map: TileMap) -> Bool {
        let size = ZoneLayout.size
        let tiles = (0..<ZoneLayout.parts).map { (x: plot.x + $0 % size, y: plot.y + $0 / size, part: $0) }
        guard tiles.allSatisfy({ map[$0.x, $0.y].use == .none && map[$0.x, $0.y].kind.canBuildOn }) else { return false }
        for tile in tiles { map.setState(tile.x, tile.y, TileState(map[tile.x, tile.y].kind, plot.use, development: 1, zonePart: tile.part)) }
        let streetX = plot.x == plot.blockX + 1 ? plot.blockX : plot.blockX + block
        let streetY = plot.y == plot.blockY + 1 ? plot.blockY : plot.blockY + block
        for step in -1...size {
            for (x, y) in [(streetX, plot.y + step), (plot.x + step, streetY)] where map.contains(x, y) && map[x, y].use == .none && map[x, y].kind.canBuildOn {
                map.setState(x, y, TileState(map[x, y].kind, .road))
            }
        }
        return true
    }
}
