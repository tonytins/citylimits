/// The one map a region's cities share, with a quarter of it for each. A river that runs off one
/// city's map runs on into the next one's. It never changes: what's built is on the cities' maps.
public struct RegionLand: Equatable, Sendable {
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

        /// The one that only touches this one at a corner, which lies the way its name says.
        public var diagonal: Quarter {
            switch self {
            case .northwest: .southeast
            case .northeast: .southwest
            case .southwest: .northeast
            case .southeast: .northwest
            }
        }
    }

    /// How many quarters fit side by side, either way.
    public static let across = 2
    public static let width = TileMap.defaultWidth * across
    public static let height = TileMap.defaultHeight * across

    /// What it grew from, before anything was chosen or painted.
    public let seed: Int32
    // Row by row from the north-west.
    private let terrain: [TileKind]

    /// The land a seed grows, with nothing chosen or painted.
    public init(seed: Int32) { self.init(seed: seed, map: Self.grow(seed: seed, settings: TerrainSettings())) }

    /// Land that was shaped on a map of a region's size.
    public init(seed: Int32, map: TileMap) {
        precondition(map.width == Self.width && map.height == Self.height, "a region's land is \(Self.width) by \(Self.height)")
        self.seed = seed
        terrain = (0..<Self.height).flatMap { y in (0..<Self.width).map { x in map[x, y].kind } }
    }

    static func grow(seed: Int32, settings: TerrainSettings) -> TileMap {
        TerrainGenerator.generate(seed: seed, settings: settings, width: width, height: height, sharedBy: Quarter.allCases.count)
    }

    /// The whole of it, on a map of its own.
    public var map: TileMap { TileMap(width: Self.width, height: Self.height, terrain: terrain) }

    /// The ground a city in that quarter starts on.
    public func map(of quarter: Quarter) -> TileMap {
        let (width, height) = (TileMap.defaultWidth, TileMap.defaultHeight)
        let (left, top) = (quarter.column * width, quarter.row * height)
        var terrain: [TileKind] = []
        terrain.reserveCapacity(width * height)
        for y in top..<(top + height) {
            terrain += self.terrain[(y * Self.width + left)..<(y * Self.width + left + width)]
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

    // MARK: As text

    /// How many bytes `text` is.
    public static let textBytes = (width + 1) * height

    /// The land as text: a line for each row from the north, with `.` for bare land, `~` for water,
    /// and `T` for trees.
    public var text: String {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(Self.textBytes)
        for (index, kind) in terrain.enumerated() {
            bytes.append(Self.letter(for: kind))
            if (index + 1).isMultiple(of: Self.width) { bytes.append(UInt8(ascii: "\n")) }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Reads what `text` wrote. Its last line may do without its line break.
    public init(seed: Int32, text: String) throws(FormatError) {
        var rows = text.utf8.split(separator: UInt8(ascii: "\n"), maxSplits: Self.height + 1, omittingEmptySubsequences: false)
        if rows.last?.isEmpty == true { rows.removeLast() }
        guard rows.count == Self.height else { throw FormatError("The land has to be \(Self.height) lines.") }
        var terrain: [TileKind] = []
        terrain.reserveCapacity(Self.width * Self.height)
        for (index, row) in rows.enumerated() {
            guard row.count == Self.width else { throw FormatError("Line \(index + 1) of the land has \(row.count) tiles, and needs \(Self.width).") }
            for letter in row {
                guard let kind = Self.kind(of: letter) else {
                    throw FormatError("Line \(index + 1) of the land has something other than bare land (.), water (~), and trees (T).")
                }
                terrain.append(kind)
            }
        }
        (self.seed, self.terrain) = (seed, terrain)
    }

    private static func letter(for kind: TileKind) -> UInt8 {
        switch kind {
        // Land nobody has lived on has no rubble.
        case .grass, .rubble: UInt8(ascii: ".")
        case .water: UInt8(ascii: "~")
        case .trees: UInt8(ascii: "T")
        }
    }

    private static func kind(of letter: UInt8) -> TileKind? {
        switch letter {
        case UInt8(ascii: "."): .grass
        case UInt8(ascii: "~"): .water
        case UInt8(ascii: "T"): .trees
        default: nil
        }
    }
}
