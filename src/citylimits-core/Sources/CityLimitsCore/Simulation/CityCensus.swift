/// What the scan counted this count, and the monthly history the graphs read, as in Micropolis.
public final class CityCensus {
    public static let historyMonths = 120

    /// This count's tally of residents, shops, and industry, in the scan's units.
    public internal(set) var residential = 0
    public internal(set) var commercial = 0
    public internal(set) var industrial = 0

    /// The people as of the last month, as the player sees them.
    public internal(set) var residentPopulation = 0
    public internal(set) var commercialPopulation = 0
    public internal(set) var industrialPopulation = 0
    public internal(set) var cityPopulation = 0

    /// Month by month, the latest first.
    public internal(set) var residentialHistory = Array(repeating: 0, count: historyMonths)
    public internal(set) var commercialHistory = Array(repeating: 0, count: historyMonths)
    public internal(set) var industrialHistory = Array(repeating: 0, count: historyMonths)

    public init() {}

    public func add(_ use: TileUse, population: Int) {
        switch use {
        case .residential: residential += population
        case .commercial: commercial += population
        case .industrial: industrial += population
        default: break
        }
    }

    public func clear() {
        residential = 0
        commercial = 0
        industrial = 0
    }

    /// Pushes this count's tally onto the history, and works out the people from it.
    public func recordMonth() {
        Self.push(residential / 8, onto: &residentialHistory)
        Self.push(commercial, onto: &commercialHistory)
        Self.push(industrial, onto: &industrialHistory)
        residentPopulation = Self.people(residential, in: .residential)
        commercialPopulation = Self.people(commercial, in: .commercial)
        industrialPopulation = Self.people(industrial, in: .industrial)
        countPeople()
    }

    /// How many of the residents of a year ago are gone, in percent, or 0 when there are as many or more.
    public var percentWhoLeft: Int {
        let (now, before) = (residentialHistory[0], residentialHistory[12])
        // The history is rounded down, so one off may be nobody at all.
        return before > 0 ? max(0, before - now - 1) * 100 / before : 0
    }

    /// How many people a zone's population stands for, which is in the scan's units.
    public static func people(_ population: Int, in use: TileUse) -> Int {
        population * (use == .residential ? 20 : 8 * 20)
    }

    /// The whole city's people, from each kind of zone's.
    func countPeople() { cityPopulation = min(residentPopulation + commercialPopulation + industrialPopulation, Int(Int32.max)) }

    private static func push(_ value: Int, onto history: inout [Int]) {
        history.removeLast()
        history.insert(value, at: 0)
    }
}
