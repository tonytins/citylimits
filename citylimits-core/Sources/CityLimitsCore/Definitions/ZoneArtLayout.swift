/// Where a zone type's drawings sit in its image, as `docs/modding/templates/zone-types` shows:
/// the empty zone in the top row's first cell, then a row for each land-value class, low to
/// high, with the levels left to right. Every cell of a zone's is one 3 by 3 zone of 16-pixel tiles.
public struct ZoneArtLayout: Hashable, Sendable {
    public static let tilePixels = 16
    public static let cellPixels = ZoneLayout.size * tilePixels

    /// The one drawing of a building, a single cell as big as what it stands on.
    public static func building(on use: TileUse) -> ZoneArtLayout { ZoneArtLayout(levels: 1, valueClasses: 0, cell: use.footprint * tilePixels) }

    public let levels: Int
    public let valueClasses: Int
    private let cell: Int

    public init(levels: Int, valueClasses: Int) { self.init(levels: levels, valueClasses: valueClasses, cell: Self.cellPixels) }

    private init(levels: Int, valueClasses: Int, cell: Int) { (self.levels, self.valueClasses, self.cell) = (levels, valueClasses, cell) }

    /// The layout a zone's image follows, from its levels and classes.
    public init(_ spec: ZoneSpec) {
        self.init(levels: spec.levels, valueClasses: spec.valueClasses)
    }

    public var width: Int { levels * cell }
    public var height: Int { (1 + valueClasses) * cell }

    /// The drawings the image holds: the empty zone, then each building.
    public var cells: Int { 1 + levels * valueClasses }

    /// The top-left pixel of a cell, by its place in `cells`: 0 for the empty zone, then each
    /// class's levels in turn, as the tile sheet orders a zone's buildings.
    public func origin(ofCell cell: Int) -> (x: Int, y: Int) {
        guard cell > 0 else { return (0, 0) }
        let building = cell - 1
        return (building % levels * Self.cellPixels, (1 + building / levels) * Self.cellPixels)
    }

    /// Whether an image of this size follows the layout, or what it should be.
    public func check(width: Int, height: Int) -> String? {
        width == self.width && height == self.height ? nil : "is \(width) by \(height) pixels, and needs to be \(self.width) by \(self.height)"
    }
}
