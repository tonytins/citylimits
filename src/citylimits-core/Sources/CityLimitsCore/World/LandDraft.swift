/// Land being shaped before a city, or a region's cities, are on it: what a seed grows with the settings chosen, and what
/// the player has painted over that. The paint stays where it was put while the seed or the settings
/// change, until `startAgain`.
public final class LandDraft {
    /// What painting does to the land. Trees only take to clear land, so a wide brush can plant a
    /// shore; the others change whatever's there.
    public enum Brush: CaseIterable, Sendable {
        case water, trees, clear
    }

    /// How many tiles across a brush can be.
    public static let brushSizes = [1, 3, 7]

    /// The land as it stands, which changes in place, so whoever draws it can watch it.
    public let map: TileMap
    public var seed: Int32 { didSet { if seed != oldValue { grow() } } }
    public var settings: TerrainSettings { didSet { if settings != oldValue { grow() } } }
    // What was painted, by the tile's place row by row.
    private var painted: [Int: TileKind] = [:]

    private let region: RegionLand.Size?

    /// `region` is how many cities it's for when it's a region's, and nil for one city.
    public init(seed: Int32, settings: TerrainSettings = TerrainSettings(), region: RegionLand.Size? = nil) {
        (self.seed, self.settings, self.region) = (seed, settings, region)
        map = Self.grown(seed: seed, settings: settings, region: region)
    }

    private static func grown(seed: Int32, settings: TerrainSettings, region: RegionLand.Size?) -> TileMap {
        region.map { RegionLand.grow(seed: seed, settings: settings, size: $0) } ?? TerrainGenerator.generate(seed: seed, settings: settings)
    }

    public var isPainted: Bool { !painted.isEmpty }

    /// Takes the paint off, and grows land from another seed.
    public func startAgain(seed: Int32) {
        painted = [:]
        self.seed = seed
        // The seed may be the one it was.
        grow()
    }

    /// Paints along a line from one tile to another, either of which may be off the map, as a drag
    /// too fast to touch each tile is.
    public func paint(_ brush: Brush, from start: (x: Int, y: Int), to end: (x: Int, y: Int), size: Int) {
        // A place far off the map would make a line without end.
        let far = map.width + map.height
        func near(_ place: (x: Int, y: Int)) -> (x: Int, y: Int) { (min(max(place.x, -far), far), min(max(place.y, -far), far)) }
        let (start, end) = (near(start), near(end))
        let steps = max(abs(end.x - start.x), abs(end.y - start.y))
        for step in 0...steps {
            let along = max(steps, 1)
            dab(brush, start.x + (end.x - start.x) * step / along, start.y + (end.y - start.y) * step / along, size: size)
        }
    }

    // A rounded dab with its middle at a tile.
    private func dab(_ brush: Brush, _ x: Int, _ y: Int, size: Int) {
        let half = min(max(size, 1), map.width + map.height) / 2
        for dy in -half...half {
            for dx in -half...half where abs(dx) + abs(dy) <= half + (half + 1) / 2 && map.contains(x + dx, y + dy) {
                let place = (x: x + dx, y: y + dy)
                if brush == .trees, map[place.x, place.y].kind == .water { continue }
                let new: TileKind = switch brush {
                case .water: .water
                case .trees: .trees
                case .clear: .grass
                }
                // Kept even where it changes nothing now, since the land under it may change.
                painted[place.y * map.width + place.x] = new
                map.setState(place.x, place.y, TileState(new))
            }
        }
    }

    private func grow() {
        let grown = Self.grown(seed: seed, settings: settings, region: region)
        for y in 0..<map.height {
            for x in 0..<map.width { map.setState(x, y, TileState(painted[y * map.width + x] ?? grown[x, y].kind)) }
        }
    }
}
