/// The land around a city, for a map of its neighbours. It's only for show: nothing in a city
/// depends on it, and a save doesn't hold it.
///
/// It grows from the city's seed, so a city always has the same land around it, and its water
/// carries on from the water at the city's edge.
public enum LandBeyond {
    /// How many maps of the city's size it is, either way, with the city's own in the middle.
    public static let across = 3

    // A stretch of water along the edge that's wider than this is a sea or a lake, and has another
    // shore. A narrower one is a river, down to the narrowest that isn't a pond's end.
    private static let widestRiver = 24
    private static let narrowestRiver = 3
    // A river comes to this width, a tile every few it runs.
    private static let usualRiver = 8
    private static let tilesPerWidth = 5
    // How far past the edge the land answers to what's on the edge, from the least to the most.
    private static let nearest = 6
    private static let furthest = 22
    // How far apart along the edge the depths are rolled, with those between them in a line.
    private static let depthStep = 12

    /// The land around `city` and the city's own ground, on a map of its own.
    public static func map(around city: TileMap, seed: Int32) -> TileMap {
        let (width, height) = (city.width, city.height)
        // An odd number, so it doesn't share the rolls of the city's own land.
        var random = SeededGenerator(seed: seed ^ 0x51D7_348D)
        // As many woods and lakes for its size as the city has. A region is as big as several.
        let cities = max(1, width * height / (TileMap.defaultWidth * TileMap.defaultHeight))
        // Plain, as a river of its own would run up to the city and stop.
        let map = TerrainGenerator.generate(
            seed: Int32(truncatingIfNeeded: random.next()), settings: TerrainSettings(middle: .plain), width: width * across, height: height * across,
            sharedBy: cities * across * across)
        let rivers = Side.allCases.flatMap { findRivers(of: city, on: $0) }
        meetEdge(of: city, on: map, rivers: rivers, &random)
        for river in rivers { run(river, from: city, on: map, &random) }
        for y in 0..<height {
            for x in 0..<width { map.setState(width + x, height + y, TileState(city[x, y].kind)) }
        }
        return map
    }

    /// The land around a city in a region, as big as `map(around:seed:)` makes it: the quarters
    /// beside it as they are, and past the region's edge, land that suits the whole of it. Each
    /// city sees its own part of the same land, and one in the middle of nine sees only the nine.
    public static func map(around quarter: RegionLand.Quarter, of land: RegionLand) -> TileMap {
        if land.size == .nine, quarter == .middle { return land.map }
        let whole = map(around: land.map, seed: land.seed)
        let (width, height) = (TileMap.defaultWidth, TileMap.defaultHeight)
        let left = land.size.width + (land.size.column(of: quarter) - 1) * width
        let top = land.size.height + (land.size.row(of: quarter) - 1) * height
        var terrain: [TileKind] = []
        terrain.reserveCapacity(width * across * height * across)
        for y in top..<(top + height * across) {
            for x in left..<(left + width * across) { terrain.append(whole[x, y].kind) }
        }
        return TileMap(width: width * across, height: height * across, terrain: terrain)
    }

    // Where a river runs off the city's map: the first tile of it along the side, and how wide it is.
    private struct River {
        let side: Side
        let start: Int
        let width: Int
    }

    private static func isLevel(_ side: Side) -> Bool { side == .north || side == .south }

    private static func isWater(at along: Int, on side: Side, of city: TileMap) -> Bool {
        let (x, y) = switch side {
        case .north: (along, 0)
        case .south: (along, city.height - 1)
        case .west: (0, along)
        case .east: (city.width - 1, along)
        }
        return city[x, y].kind == .water
    }

    private static func findRivers(of city: TileMap, on side: Side) -> [River] {
        let length = isLevel(side) ? city.width : city.height
        var found: [River] = []
        var start: Int?
        for along in 0...length {
            if along < length, isWater(at: along, on: side, of: city) {
                start = start ?? along
            } else if let first = start {
                if (narrowestRiver...widestRiver).contains(along - first) { found.append(River(side: side, start: first, width: along - first)) }
                start = nil
            }
        }
        return found
    }

    // Past the edge the city's sea goes on, as its reflection, and the rest is dry, so that no lake
    // stops short at the border. A river's own tiles are left for it to run from.
    private static func meetEdge(of city: TileMap, on map: TileMap, rivers: [River], _ random: inout SeededGenerator) {
        let (width, height) = (city.width, city.height)
        let depths = depths(count: 2 * (map.width + map.height), &random)
        // Whether a river runs out to a place straight off a side. The corners belong to no side.
        func isRiver(_ x: Int, _ y: Int) -> Bool {
            let side: Side? = switch ((0..<width).contains(x), (0..<height).contains(y)) {
            case (true, false): y < 0 ? .north : .south
            case (false, true): x < 0 ? .west : .east
            default: nil
            }
            guard let side else { return false }
            return rivers.contains { $0.side == side && ($0.start..<($0.start + $0.width)).contains(isLevel(side) ? x : y) }
        }
        for top in max(0, height - furthest)..<min(map.height, 2 * height + furthest) {
            for left in max(0, width - furthest)..<min(map.width, 2 * width + furthest) {
                let (x, y) = (left - width, top - height)
                let (edgeX, edgeY) = (min(max(x, 0), width - 1), min(max(y, 0), height - 1))
                let distance = max(abs(x - edgeX), abs(y - edgeY))
                // Around the map in one line, so the depths meet at its corners.
                let around = y < 0 || x >= width ? left + top : map.width + map.height + left + top
                guard distance > 0, distance <= depths[around] else { continue }
                let (mirrorX, mirrorY) = (mirrored(x, width), mirrored(y, height))
                let isSea = city[edgeX, edgeY].kind == .water && city[mirrorX, mirrorY].kind == .water && !isRiver(x, y)
                if isSea {
                    map.setState(left, top, TileState(.water))
                } else if map[left, top].kind == .water {
                    map.setState(left, top, .grass)
                }
            }
        }
    }

    // The place in the city as far inside its edge as `place` is outside it.
    private static func mirrored(_ place: Int, _ length: Int) -> Int {
        let inside = place < 0 ? -1 - place : place >= length ? 2 * length - 1 - place : place
        return min(max(inside, 0), length - 1)
    }

    private static func depths(count: Int, _ random: inout SeededGenerator) -> [Int] {
        let rolls = (0...(count / depthStep + 1)).map { _ in random.next(in: nearest..<(furthest + 1)) }
        return (0..<count).map { place in
            let (index, past) = (place / depthStep, place % depthStep)
            return (rolls[index] * (depthStep - past) + rolls[index + 1] * past) / depthStep
        }
    }

    // Runs a river straight out from the city's edge to the land's, wandering to either side.
    private static func run(_ river: River, from city: TileMap, on map: TileMap, _ random: inout SeededGenerator) {
        let (side, isLevel) = (river.side, isLevel(river.side))
        let reach = isLevel ? city.height : city.width
        var (start, width, drift) = ((isLevel ? city.width : city.height) + river.start, river.width, 0)
        for step in 0..<reach {
            // The city's own ground is laid last, so a river that wanders along it does no harm.
            let out = side == .north || side == .west ? reach - 1 - step : 2 * reach + step
            for along in start..<(start + width) {
                let (x, y) = isLevel ? (along, out) : (out, along)
                if map.contains(x, y) { map.setState(x, y, TileState(.water)) }
            }
            if step % tilesPerWidth == tilesPerWidth - 1, width != usualRiver {
                // From one bank and then the other, so it stays in its middle.
                if width > usualRiver {
                    if step / tilesPerWidth % 2 == 0 { start += 1 }
                    width -= 1
                } else {
                    if step / tilesPerWidth % 2 == 0 { start -= 1 }
                    width += 1
                }
            }
            if random.next(in: 0..<6) == 0 { drift = random.next(in: -1..<2) }
            start += drift
        }
    }
}
