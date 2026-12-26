/// The time a player has had with a city, in seconds of play, whatever speed the city runs at. A
/// neighbour's offer waits on the player, so it's timed by this and not by the city's calendar,
/// which at the fastest speed goes through a month in a third of a second.
///
/// It's kept by whatever runs the city's clock, the game or a region's host, and never by the
/// city: a city that knew how long its steps took would come out differently when replayed. What
/// time has run out on reaches the city as a command.
public struct PlayerTime: Sendable {
    /// How long an offer stands once the player has been told of it.
    public static let offerSeconds = 120.0
    /// How long after one offer is over the player is told of another.
    public static let offerRest = 60.0
    /// How long before residents are heard asking for the same thing again.
    public static let petitionRest = 120.0
    /// How long residents who were turned down stay quiet: a year at normal speed.
    public static let refusalSeconds = secondsPerCount * Double(CityCalendar.countsPerYear)
    /// How long one of the city's counts takes at normal speed.
    public static let secondsPerCount = GameClock.defaultStepSeconds * Double(CityCalendar.stepsPerCount)
    // The most one call adds, so a stall or a computer that slept doesn't use up the player's time.
    static let longestFrame = 1.0

    /// What an offer has come to.
    public enum OfferNews: Hashable, Sendable {
        case tell(Offer)
        case withdraw
    }

    public private(set) var seconds = 0.0
    private var offer: Offer?
    private var isTold = false
    // When the player is told of the offer, and before which they aren't told of another.
    private var tellAt = 0.0
    private var heardPetitions: [String: Double] = [:]
    // Since when each petition turned down has been quiet.
    private var refusals: [String: Double] = [:]

    public init() {}

    /// The time in the city's counts, as they'd go by at normal speed.
    public var counts: Int { Int(seconds / Self.secondsPerCount) }

    /// Adds a frame's time, for a city that isn't paused, and says what `standing`, the offer the
    /// city has, has come to. It says to withdraw one until it's gone.
    public mutating func advance(_ elapsed: Double, offer standing: Offer?) -> OfferNews? {
        if elapsed > 0 { seconds += min(elapsed, Self.longestFrame) }
        if standing != offer {
            if offer != nil { tellAt = seconds + Self.offerRest }
            if standing != nil { tellAt = max(tellAt, seconds) }
            (offer, isTold) = (standing, false)
        }
        guard let offer, seconds >= tellAt else { return nil }
        if !isTold {
            isTold = true
            return .tell(offer)
        }
        return seconds >= tellAt + Self.offerSeconds ? .withdraw : nil
    }

    /// Whether the player hears residents bring a petition now, or did too lately.
    public mutating func hearsPetition(for id: String) -> Bool {
        if let last = heardPetitions[id], seconds - last < Self.petitionRest { return false }
        heardPetitions[id] = seconds
        return true
    }

    /// Which refusals have lasted their time, of those the city has. It names one until the city
    /// lets it go. Call each frame, for a city that isn't paused.
    public mutating func refusalsOver(in ordinances: CityOrdinances) -> [String] {
        let turnedDown = ordinances.turnedDown
        guard !(turnedDown.isEmpty && refusals.isEmpty) else { return [] }
        refusals = Dictionary(uniqueKeysWithValues: turnedDown.map { ($0, refusals[$0] ?? seconds) })
        // Heard again once it's over, however lately that was before.
        for id in turnedDown { heardPetitions[id] = nil }
        return turnedDown.filter { seconds - refusals[$0, default: seconds] >= Self.refusalSeconds }
    }

    /// The petitions the player can still answer, the last heard first. One that was heard waits
    /// while the city wants it, and for two minutes at least, so there's time to open it.
    public func openPetitions(in city: CitySimulation) -> [Petition] {
        let ordinances = city.ordinances
        let all = ordinances.all.map(Petition.ordinance) + (city.possibleTaxCut.map { [.taxCut($0)] } ?? []) + city.openDeals
        return all.enumerated().compactMap { index, petition -> (heard: Double, index: Int, petition: Petition)? in
            guard let heard = heardPetitions[petition.id], let spec = petition.spec,
                !ordinances.isEnacted(petition.id), !ordinances.turnedDown.contains(petition.id),
                seconds - heard < Self.petitionRest || spec.limit.isMet(by: city.standing(on: spec.condition))
            else { return nil }
            return (heard, index, petition)
        }.sorted { ($1.heard, $0.index) < ($0.heard, $1.index) }.map(\.petition)
    }
}
