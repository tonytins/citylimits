import CityLimitsCore
import Foundation

/// A city as everyone in its region sees it from above: its people, its mayor, and what stands
/// on each tile, with none of what its own mayor knows.
public struct CitySight: Equatable, Sendable {
    public struct Mayor: Equatable, Sendable {
        /// What they go by.
        public let name: String
        /// Whether they're in the region now.
        public let isHere: Bool

        public init(name: String, isHere: Bool) { (self.name, self.isHere) = (name, isHere) }
    }

    public let people: Int
    /// Nil when it has none.
    public let mayor: Mayor?
    public let picture: CityPicture

    public init(people: Int, mayor: Mayor?, picture: CityPicture) { (self.people, self.mayor, self.picture) = (people, mayor, picture) }
}

/// What stands on each tile of a city, a byte a tile, row by row: its ground where nothing is
/// built, and what's built where something is.
public struct CityPicture: Equatable, Sendable {
    public static let bytes = TileMap.defaultWidth * TileMap.defaultHeight
    // What's built is numbered after the grounds.
    private static let firstUse = UInt8(TileKind.allCases.count)

    private(set) var codes: [UInt8]

    public init(of map: TileMap) {
        codes = []
        codes.reserveCapacity(Self.bytes)
        for y in 0..<TileMap.defaultHeight {
            for x in 0..<TileMap.defaultWidth { codes.append(Self.code(map.state(atOrDefault: x, y))) }
        }
    }

    /// Its bytes, in as many `picture` lines as they take.
    public var parts: [Data] { HostLine.parts(of: codes) }

    /// What's to be told of it to someone who has it as it was: for each tile that has changed, its
    /// place in two bytes, the higher first, and then its own.
    public func changes(since old: CityPicture) -> [UInt8] {
        var changes: [UInt8] = []
        for (place, (code, was)) in zip(codes, old.codes).enumerated() where code != was {
            changes += [UInt8(place >> 8), UInt8(place & 0xFF), code]
        }
        return changes
    }

    public static let bytesPerChange = 3

    /// Puts in what `changes` told, or as much of it as there is so far.
    mutating func change(_ changes: Data) throws(FormatError) {
        let bytes = [UInt8](changes)
        guard bytes.count.isMultiple(of: Self.bytesPerChange) else { throw Self.problem }
        for start in stride(from: 0, to: bytes.count, by: Self.bytesPerChange) {
            let (place, code) = (Int(bytes[start]) << 8 | Int(bytes[start + 1]), bytes[start + 2])
            guard codes.indices.contains(place), Self.tile(code) != nil else { throw Self.problem }
            codes[place] = code
        }
    }

    private static let problem = FormatError("The host sent a picture that isn't a city's.")

    /// One that's still coming in, which has to be `bytes` long before it's looked at.
    init() { codes = [] }

    var isWhole: Bool { codes.count == Self.bytes }

    mutating func add(_ bytes: some Collection<UInt8>) throws(FormatError) {
        guard codes.count + bytes.count <= Self.bytes, bytes.allSatisfy({ Self.tile($0) != nil }) else { throw Self.problem }
        codes += bytes
    }

    /// What to draw at a place on the map. Only its ground or its use is told.
    public subscript(x: Int, y: Int) -> TileState { Self.tile(codes[y * TileMap.defaultWidth + x]) ?? .grass }

    private static func code(_ tile: TileState) -> UInt8 {
        tile.use == .none ? UInt8(tile.kind.rawValue) : firstUse + UInt8(tile.use.rawValue) - 1
    }

    private static func tile(_ code: UInt8) -> TileState? {
        if code < firstUse { return TileKind(rawValue: Int(code)).map { TileState($0) } }
        return TileUse(rawValue: Int(code - firstUse) + 1).map { TileState(.grass, $0) }
    }
}
