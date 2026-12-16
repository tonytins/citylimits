extension CityMessage {
    /// Whether it reports a disaster, which the news ticker puts first.
    public var isDisaster: Bool {
        switch self {
        case .fireReported, .explosionReported, .floodReported, .earthquakeReported, .meltdownReported, .planeCrashReported,
            .helicopterCrashReported, .shipwreckReported, .tornadoReported, .monsterReported:
            true
        default:
            false
        }
    }
}

extension CitySimulation {
    /// The disasters under way, as the messages that report them: a monster or a tornado on the map,
    /// a flood, or anything burning. An earthquake or a crash is over at once, and what it sets
    /// alight counts as fire.
    public var disastersUnderWay: [CityMessage] {
        var under: [CityMessage] = []
        if menaces.monster != nil { under.append(.monsterReported) }
        if menaces.tornado != nil { under.append(.tornadoReported) }
        if hazards.floods.count > 0 { under.append(.floodReported) }
        if hazards.fires.count > 0 { under.append(.fireReported) }
        return under
    }
}

/// Holds back a message the city repeats within a year, so the log and the ticker don't fill
/// with the same complaint.
public struct CityMessageFilter: Sendable {
    private var last: CityMessage?
    private var lastTime = 0

    public init() {}

    public mutating func shouldPass(_ message: CityMessage, cityTime: Int) -> Bool {
        if message == last && cityTime - lastTime < CityCalendar.countsPerYear { return false }
        (last, lastTime) = (message, cityTime)
        return true
    }
}
