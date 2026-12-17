/// The one map a region's cities share, grown from its seed, with a quarter of it for each. A
/// river that runs off one city's map runs on into the next one's.
public struct RegionLand {
    /// A city's part of the land. Its name is also its city's id in the region.
    public enum Quarter: String, CaseIterable, Sendable {
        case northwest, northeast, southwest, southeast

        public var column: Int { self == .northeast || self == .southeast ? 1 : 0 }
        public var row: Int { self == .southwest || self == .southeast ? 1 : 0 }
        /// Its place among them all, from 0.
        public var number: Int { row * RegionLand.across + column }

        /// The quarter on a side of this one, or nil at the region's edge.
        public func next(to side: Side) -> Quarter? {
            let (column, row) = switch side {
            case .north: (column, row - 1)
            case .east: (column + 1, row)
            case .south: (column, row + 1)
            case .west: (column - 1, row)
            }
            return Self.allCases.first { $0.column == column && $0.row == row }
        }
    }

    /// How many quarters fit side by side, either way.
    public static let across = 2
    public static let width = TileMap.defaultWidth * across
    public static let height = TileMap.defaultHeight * across

    public let seed: Int32
    public let map: TileMap

    public init(seed: Int32) {
        self.seed = seed
        map = TerrainGenerator.generate(seed: seed, width: Self.width, height: Self.height, sharedBy: Quarter.allCases.count)
    }

    /// The ground a city in that quarter starts on.
    public func map(of quarter: Quarter) -> TileMap {
        let (width, height) = (TileMap.defaultWidth, TileMap.defaultHeight)
        let (left, top) = (quarter.column * width, quarter.row * height)
        var terrain: [TileKind] = []
        terrain.reserveCapacity(width * height)
        for y in top..<(top + height) {
            for x in left..<(left + width) { terrain.append(map[x, y].kind) }
        }
        return TileMap(width: width, height: height, terrain: terrain)
    }

    /// A seed for the city in that quarter, so the cities of a region don't share their luck or
    /// their neighbours.
    public func seed(of quarter: Quarter) -> Int32 {
        var random = SeededGenerator(seed: seed)
        var drawn: Int32 = 0
        for each in Quarter.allCases {
            drawn = Int32(truncatingIfNeeded: random.next())
            if each == quarter { break }
        }
        return drawn
    }
}
