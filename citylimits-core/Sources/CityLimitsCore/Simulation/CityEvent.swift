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
    case deal(DealNews)
    case neighbour(NeighbourNews)
    case money(MoneyNews)
    case contract(ContractNews)
    case loan(LoanNews)
    /// A challenge reached its end date, and its goals were judged.
    case challengeFinished(won: Bool, goals: [GoalReport])
}
