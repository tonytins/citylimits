/// What new land is to be like, whatever its seed. As it starts, with nothing chosen, a seed grows
/// the land it always has.
public struct TerrainSettings: Hashable, Sendable {
    /// What's in the middle of the land.
    public enum Middle: CaseIterable, Sendable {
        /// Whatever the seed gives: rivers, or one time in ten an island, if no side is sea.
        case any
        case plain, river, lake
    }

    /// How much there can be of water or trees, from the least to the most.
    public static let amounts = 0...100
    /// As much as a seed gives by itself.
    public static let usualAmount = 50

    /// The sides that are open sea.
    public var sea: Set<Side>
    public var middle: Middle
    /// How wide rivers are and how many lakes there are, and how big. The least still leaves a
    /// river or a lake that was chosen, only small.
    public var water: Int { didSet { water = Self.clamped(water) } }
    /// How many woods there are. The least is none.
    public var trees: Int { didSet { trees = Self.clamped(trees) } }

    public init(sea: Set<Side> = [], middle: Middle = .any, water: Int = usualAmount, trees: Int = usualAmount) {
        (self.sea, self.middle, self.water, self.trees) = (sea, middle, Self.clamped(water), Self.clamped(trees))
    }

    private static func clamped(_ amount: Int) -> Int { min(max(amount, amounts.lowerBound), amounts.upperBound) }

    /// Whether the seed may still make the land an island.
    var leavesShapeToSeed: Bool { sea.isEmpty && middle == .any }

    /// A number of lakes or woods with `amount` of them wanted: none at the least, and twice as
    /// many at the most.
    static func count(_ usual: Int, at amount: Int) -> Int { usual * amount / usualAmount }

    /// How wide a splash of water is that's usually `usual` tiles: a third at the least, and half
    /// as wide again at the most.
    func splashSize(_ usual: Int) -> Int {
        let least = usual / 3
        return water <= Self.usualAmount
            ? least + (usual - least) * water / Self.usualAmount
            : usual + usual * (water - Self.usualAmount) / (2 * Self.usualAmount)
    }
}
