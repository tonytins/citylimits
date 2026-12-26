/// The one map a region's cities share, with a quarter of it for each. A river that runs off one
/// city's map runs on into the next one's. It never changes: what's built is on the cities' maps.
public struct RegionLand: Equatable, Sendable {
    /// A city's part of the land, by the way it lies from the middle. As a town's quarters are, there
    /// can be more than four. Its name is also its city's id in the region. They go row by row from
    /// the north-west, whichever of them a land has.
    public enum Quarter: String, CaseIterable, Sendable {
        case northwest, north, northeast, west, middle, east, southwest, south, southeast

        /// Its place among them all, from 0.
        public var number: Int { (southward + 1) * 3 + eastward + 1 }

        // Which way it lies from the middle, either way: -1, 0, or 1.
        fileprivate var eastward: Int {
            switch self {
            case .northwest, .west, .southwest: -1
            case .north, .middle, .south: 0
            case .northeast, .east, .southeast: 1
            }
        }
        fileprivate var southward: Int {
            switch self {
            case .northwest, .north, .northeast: -1
            case .west, .middle, .east: 0
            case .southwest, .south, .southeast: 1
            }
        }
    }

    /// How many cities a land has room for: two by two, or three by three.
    public enum Size: Int, CaseIterable, Sendable {
        case four = 4
        case nine = 9

        public var count: Int { rawValue }
        /// How many quarters fit side by side, either way.
        public var across: Int { self == .four ? 2 : 3 }
        public var width: Int { TileMap.defaultWidth * across }
        public var height: Int { TileMap.defaultHeight * across }
        /// How many bytes `text` is.
        public var textBytes: Int { (width + 1) * height }

        /// The quarters it has. Only the corners are left of nine when there are four.
        public var quarters: [Quarter] { self == .four ? [.northwest, .northeast, .southwest, .southeast] : Quarter.allCases }

        /// Where one of its quarters is, from the west.
        public func column(of quarter: Quarter) -> Int { place(quarter.eastward) }
        /// Where one of its quarters is, from the north.
        public func row(of quarter: Quarter) -> Int { place(quarter.southward) }
        private func place(_ way: Int) -> Int { self == .four ? max(way, 0) : way + 1 }

        /// The quarter that touches one of its quarters, across a side or past a corner, the way
        /// `way` lies. Nil at the land's edge.
        public func quarter(beside quarter: Quarter, toward way: Quarter) -> Quarter? {
            guard way != .middle else { return nil }
            let (column, row) = (column(of: quarter) + way.eastward, row(of: quarter) + way.southward)
            return quarters.first { self.column(of: $0) == column && self.row(of: $0) == row }
        }

        /// The quarter on a side of one of its quarters, or nil at the land's edge.
        public func quarter(beside quarter: Quarter, on side: Side) -> Quarter? {
            let way: Quarter = switch side {
            case .north: .north
            case .east: .east
            case .south: .south
            case .west: .west
            }
            return self.quarter(beside: quarter, toward: way)
        }
    }

    public let size: Size
    /// What it grew from, before anything was chosen or painted.
    public let seed: Int32
    // Row by row from the north-west.
    private let terrain: [TileKind]

    /// The land a seed grows, with nothing chosen or painted.
    public init(seed: Int32, size: Size = .four) { self.init(seed: seed, map: Self.grow(seed: seed, settings: TerrainSettings(), size: size)) }

    /// Land that was shaped on a map of one of the sizes.
    public init(seed: Int32, map: TileMap) {
        guard let size = Size.allCases.first(where: { $0.width == map.width && $0.height == map.height }) else {
            preconditionFailure("no region's land is \(map.width) by \(map.height)")
        }
        (self.seed, self.size) = (seed, size)
        terrain = (0..<size.height).flatMap { y in (0..<size.width).map { x in map[x, y].kind } }
    }

    static func grow(seed: Int32, settings: TerrainSettings, size: Size) -> TileMap {
        TerrainGenerator.generate(seed: seed, settings: settings, width: size.width, height: size.height, sharedBy: size.count)
    }

    /// The whole of it, on a map of its own.
    public var map: TileMap { TileMap(width: size.width, height: size.height, terrain: terrain) }

    /// The ground a city in that quarter starts on.
    public func map(of quarter: Quarter) -> TileMap {
        let (width, height) = (TileMap.defaultWidth, TileMap.defaultHeight)
        let (left, top) = (size.column(of: quarter) * width, size.row(of: quarter) * height)
        var terrain: [TileKind] = []
        terrain.reserveCapacity(width * height)
        for y in top..<(top + height) {
            terrain += self.terrain[(y * size.width + left)..<(y * size.width + left + width)]
        }
        return TileMap(width: width, height: height, terrain: terrain)
    }

    /// A seed for the city in that quarter, so the cities of a region don't share their luck or
    /// their neighbours.
    public func seed(of quarter: Quarter) -> Int32 {
        var random = SeededGenerator(seed: seed)
        var drawn: Int32 = 0
        for each in size.quarters {
            drawn = Int32(truncatingIfNeeded: random.next())
            if each == quarter { break }
        }
        return drawn
    }

    // MARK: As text

    /// The land as text: a line for each row from the north, with `.` for bare land, `~` for water,
    /// and `T` for trees.
    public var text: String {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(size.textBytes)
        for (index, kind) in terrain.enumerated() {
            bytes.append(Self.letter(for: kind))
            if (index + 1).isMultiple(of: size.width) { bytes.append(UInt8(ascii: "\n")) }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Reads what `text` wrote. Its last line may do without its line break.
    public init(seed: Int32, size: Size, text: String) throws(FormatError) {
        var rows = text.utf8.split(separator: UInt8(ascii: "\n"), maxSplits: size.height + 1, omittingEmptySubsequences: false)
        if rows.last?.isEmpty == true { rows.removeLast() }
        guard rows.count == size.height else { throw FormatError("The land has to be \(size.height) lines.") }
        var terrain: [TileKind] = []
        terrain.reserveCapacity(size.width * size.height)
        for (index, row) in rows.enumerated() {
            guard row.count == size.width else { throw FormatError("Line \(index + 1) of the land has \(row.count) tiles, and needs \(size.width).") }
            for letter in row {
                guard let kind = Self.kind(of: letter) else {
                    throw FormatError("Line \(index + 1) of the land has something other than bare land (.), water (~), and trees (T).")
                }
                terrain.append(kind)
            }
        }
        (self.seed, self.size, self.terrain) = (seed, size, terrain)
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
