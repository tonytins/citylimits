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

    /// The tile a disaster is on now, or nil when that's not known: the monster or the tornado
    /// wherever it has got to, and the fire or the flood nearest to where it struck. Anything over at
    /// once, or no longer on the map, is where it struck. One of those under way always has a place.
    public func place(of disaster: CityMessage, struckAt struck: (x: Int, y: Int)?) -> (x: Int, y: Int)? {
        func tile(_ x: Int, _ y: Int) -> (x: Int, y: Int) {
            (min(max(x / Vehicles.tileSize, 0), map.width - 1), min(max(y / Vehicles.tileSize, 0), map.height - 1))
        }
        let near = struck ?? (map.width / 2, map.height / 2)
        switch disaster {
        case .monsterReported: return menaces.monster.map { tile($0.x, $0.y) } ?? struck
        case .tornadoReported: return menaces.tornado.map { tile($0.x, $0.y) } ?? struck
        case .floodReported: return hazards.floods.nearest(to: near) ?? struck
        case .fireReported: return hazards.fires.nearest(to: near) ?? struck
        default: return struck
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
