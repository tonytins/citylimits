/// A town that can be next door to a city, and its mayor: what it pays and charges for power, and how long it stays
/// cross. Mods can change the game's and add their own.
public struct NeighbourSpec: Hashable, Sendable {
    /// The most characters a town's name has, as a city's.
    static let maxNameLength = CitySimulation.maxNameLength
    static let prices = 1...1000
    /// It takes two, as the words are for some years.
    static let grudges = 2...50

    public var id: String
    /// The town's.
    public var name: String
    /// The mayor's, or nil for one who only goes by the town.
    public var mayor: String?
    /// The path of a mod's portrait of the mayor, or nil for none.
    public var portrait: String?
    /// A year's money for 100 power it buys, and for 100 it sells.
    public var pays = CityNeighbours.sellPricePer100
    public var charges = CityNeighbours.buyPricePer100
    /// How long it won't deal after the city breaks a deal with it.
    public var grudgeYears = CityNeighbours.grudgeYears
    /// What the mayor opens with, and what they say of a broken deal, in a mod's words, or nil for the game's own.
    public var greeting: String?
    public var grudge: String?

    /// The towns there were before the game's files had them, which a city that doesn't say who its neighbours are has
    /// four of. The order is what picks them, so it stays as it is, whatever the files do.
    public static let first = [
        "Westbrook", "Eastmoor", "Northgate", "Southvale", "Riverton", "Pinecrest", "Ashford", "Millbury",
        "Clearwater", "Oakridge", "Fairhaven", "Stonebridge", "Brookfield", "Lakemont", "Hillcrest", "Maplewood",
        "Kingsport", "Elmstead", "Redfield", "Silverton", "Greenbay", "Harborview", "Copperton", "Windmere",
    ].map { NeighbourSpec(id: $0.lowercased(), name: $0) }
}
