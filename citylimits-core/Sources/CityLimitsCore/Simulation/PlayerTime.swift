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
    /// How long before residents are heard asking for the same ordinance again.
    public static let petitionRest = 120.0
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

    /// Whether the player hears residents ask for an ordinance now, or did too lately.
    public mutating func hearsPetition(for ordinance: String) -> Bool {
        if let last = heardPetitions[ordinance], seconds - last < Self.petitionRest { return false }
        heardPetitions[ordinance] = seconds
        return true
    }
}
