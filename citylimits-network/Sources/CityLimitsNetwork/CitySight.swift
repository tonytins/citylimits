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
    public var parts: [Data] {
        stride(from: 0, to: codes.count, by: HostLine.dataBytes).map { Data(codes[$0..<min($0 + HostLine.dataBytes, codes.count)]) }
    }

    /// One that's still coming in, which has to be `bytes` long before it's looked at.
    init() { codes = [] }

    var isWhole: Bool { codes.count == Self.bytes }

    mutating func add(_ bytes: some Collection<UInt8>) throws(FormatError) {
        guard codes.count + bytes.count <= Self.bytes, bytes.allSatisfy({ Self.tile($0) != nil }) else { throw FormatError("The host sent a picture that isn't a city's.") }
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
