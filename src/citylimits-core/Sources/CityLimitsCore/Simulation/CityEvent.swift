/// Something the city tells the player, as Micropolis' messages do. Its raw value names its words
/// in the game's text.
public enum CityMessage: String, CaseIterable, Sendable {
    case needPower
    case blackouts
    case brownouts
    case highTaxes
    case roadsNeedFunding
    case needFireStation
    case needPoliceStation
    case fireNeedsFunding
    case policeNeedsFunding
    case trafficJams
    case needRail
    case highPollution
    case highCrime
    case fireReported
    case explosionReported
    case floodReported
    case earthquakeReported
    case needStadium
    case needSeaport
    case needAirport
    case meltdownReported
    case planeCrashReported
    case helicopterCrashReported
    case shipwreckReported
    case heavyTrafficReported
    case tornadoReported
    case monsterReported
}

/// A disaster a scenario or the player can set off.
public enum Disaster: CaseIterable, Sendable {
    case fire
    case flood
    case earthquake
    case meltdown
    case planeCrash
    case shipwreck
    case tornado
    case monster
}

/// Zones or buildings of one kind that a player's stroke put up or took down, or one that a disaster took.
public struct BuildingNews: Hashable, Sendable {
    /// Undoing a stroke that built is `bulldozed`, and undoing the bulldozer's is `built`.
    public enum Kind: Sendable { case built, bulldozed, lost }

    public var kind: Kind
    public var use: TileUse
    /// The id of the zone type or the building it is, as the map names it, or nil for one of the game's own kinds.
    public var type: String?
    public var count = 1
    /// The centre of the first, from the top left.
    public var x: Int
    public var y: Int

    public init(kind: Kind, use: TileUse, type: String? = nil, count: Int = 1, x: Int, y: Int) {
        (self.kind, self.use, self.type, self.count, self.x, self.y) = (kind, use, type, count, x, y)
    }
}

/// What happened in the city during a step, for whoever is watching: the game shows it, a
/// headless run logs it, and a test checks it.
public enum CityEvent: Sendable {
    case message(CityMessage)
    /// Where the disaster struck that the next message reports.
    case struck(CityMessage, x: Int, y: Int)
    /// The year was settled into the treasury.
    case yearSettled(BudgetYear)
    /// Something blew up at a tile, for drawing.
    case exploded(x: Int, y: Int)
    /// The ground shook, for shaking the view.
    case earthquake
    /// The mayor is asked for something.
    case petition(Petition)
    case ordinance(OrdinanceNews)
    case buildings(BuildingNews)
    case deal(DealNews)
    case neighbour(NeighbourNews)
    case money(MoneyNews)
    case contract(ContractNews)
    case loan(LoanNews)
    /// A mod's effect has run its time. One that's lifted isn't told of.
    case effectOver(ModEffect)
    /// The city has unlocked these, by their names, in the order `CityDefinitions.unlockNames` has them. What only
    /// counts as unlocked because it stands already isn't told of.
    case unlocked([String])
    /// The city was paid for having so many people for the first time.
    case grew(people: Int, money: Int)
    /// A challenge reached its end date, and its goals were judged.
    case challengeFinished(won: Bool, goals: [GoalReport])
}
