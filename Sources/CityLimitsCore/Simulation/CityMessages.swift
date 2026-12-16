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
