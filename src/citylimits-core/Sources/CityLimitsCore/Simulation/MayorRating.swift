/// What residents judge a mayor by: how life is in the city, then what the mayor did.
public enum RatingTopic: String, CaseIterable, Sendable {
    case crime
    case pollution
    case traffic
    case taxes
    case jobs
    case power
    case services
    /// People moving away. Without it an emptied city would be a pleasant one, with less crime,
    /// pollution, and traffic.
    case leaving
    /// Petitions turned down, deals broken with neighbours or taken that residents mind, and loan
    /// payments missed.
    case petitions
    case deals
    case loans
}

/// What residents make of their mayor, from -100 to 100. It moves a little each month towards what
/// everything they judge by comes to, and how many of them there are doesn't count. It never
/// changes how the city grows. A year it stays high enough earns the city a grant, when there's one.
public struct MayorRating: Hashable, Sendable {
    public static let range = -100...100
    /// What each thing a mayor does is held against them by, and the most any one topic can be.
    public static let petitionPoints = 6
    public static let dealPoints = 10
    public static let loanPoints = 15
    static let mostPoints = 40
    /// The most any one topic can be liked or disliked by, for drawing them to one scale.
    public static let mostLiked = 15
    public static let mostDisliked = mostPoints
    // What's remembered is in tenths of a point, so it fades evenly: by a twentieth of it a month.
    static let tenths = 10
    private static let fadeMonths = 20
    // How many months it would take to get all the way at the first month's pace.
    private static let paceMonths = 12

    public internal(set) var value = 0
    /// The lowest it's been since the year began, counting what it was then.
    public internal(set) var lowestThisYear = 0
    /// What's still held against the mayor for each thing they did, in tenths of a point, and nothing
    /// for what's forgiven.
    var held: [RatingTopic: Int] = [:]

    public init() {}

    /// Holds something the mayor did against them.
    mutating func hold(_ points: Int, on topic: RatingTopic) {
        guard points > 0 else { return }
        held[topic] = min(held[topic, default: 0] + points * Self.tenths, Self.mostPoints * Self.tenths)
    }

    /// What's still held against the mayor for something they did, below zero, or 0 for how life is.
    func points(on topic: RatingTopic) -> Int { -((held[topic, default: 0] + Self.tenths - 1) / Self.tenths) }

    /// What holding so many more points would take off: fewer once they hold nearly all they can.
    func cost(of points: Int, on topic: RatingTopic) -> Int {
        var after = self
        after.hold(points, on: topic)
        return self.points(on: topic) - after.points(on: topic)
    }

    /// Moves it a month towards what residents think now, and has them forgive a little.
    mutating func move(towards opinion: Int, standing: Int = 0) {
        let gap = Self.clamped(opinion) - value
        // Rounded away from zero, so it gets there.
        value += (gap + gap.signum() * (Self.paceMonths - 1)) / Self.paceMonths
        lowestThisYear = min(lowestThisYear, value)
        forgive(standing: standing)
    }

    mutating func startYear() { lowestThisYear = value }

    static func clamped(_ points: Int) -> Int { min(max(points, range.lowerBound), range.upperBound) }

    /// Has them forgive a month's worth of what they hold, but for the points of the deals whose
    /// buildings are standing.
    mutating func forgive(standing: Int = 0) {
        held = held.mapValues { $0 - ($0 + Self.fadeMonths - 1) / Self.fadeMonths }.filter { $0.value > 0 }
        guard standing > 0 else { return }
        held[.deals] = max(held[.deals, default: 0], min(standing, Self.mostPoints) * Self.tenths)
    }
}

/// How a figure of the city's turns into points: none where it's fine, up to `likes` where it's at
/// its best, and down to `-dislikes` where it's at its worst.
struct RatingScale {
    var best: Int
    var fine: Int
    var worst: Int
    var likes: Int
    var dislikes: Int

    func points(for figure: Int) -> Int {
        let isGood = (figure < fine) == (best < fine)
        let (end, points) = isGood ? (best, likes) : (worst, -dislikes)
        return points * min(abs(figure - fine), abs(end - fine)) / abs(end - fine)
    }

    // The best of all of them come to 100. Crime, pollution, and traffic are liked and disliked
    // around where the advisors praise them and complain.
    static let crime = RatingScale(best: 20, fine: 70, worst: 150, likes: 15, dislikes: 30)
    static let pollution = RatingScale(best: 20, fine: 55, worst: 120, likes: 15, dislikes: 30)
    static let traffic = RatingScale(best: 5, fine: 40, worst: 100, likes: 15, dislikes: 25)
    static let taxes = RatingScale(best: 0, fine: 8, worst: 16, likes: 15, dislikes: 40)
    /// Jobs for every hundred who want one.
    static let jobs = RatingScale(best: 105, fine: 85, worst: 40, likes: 15, dislikes: 25)
    /// The buildings without power, in percent.
    static let power = RatingScale(best: 0, fine: 3, worst: 30, likes: 10, dislikes: 40)
    /// How well roads, fire, and police are kept up, in percent.
    static let services = RatingScale(best: 100, fine: 70, worst: 20, likes: 15, dislikes: 30)
    /// The residents a public service reaches, in percent, once the city is big enough for them to expect
    /// it. With none, it takes back what well-kept roads and stations can earn.
    static let publicService = RatingScale(best: 100, fine: 60, worst: 0, likes: 0, dislikes: 15)
    /// The residents lost in a year, in percent. Nobody thanks a mayor for people staying.
    static let leaving = RatingScale(best: 0, fine: 5, worst: 25, likes: 0, dislikes: 40)
}

/// What residents think of the mayor at one moment: every topic's points, the best first, and which way
/// the rating is going.
public struct MayorOpinion: Sendable {
    public enum Trend: Sendable { case rising, steady, falling }
    // How far off the rating has to be to be going anywhere, as a city's figures always waver a little.
    static let steadyWithin = 4

    public let topics: [(topic: RatingTopic, points: Int)]
    /// What the rating is moving to, if nothing else changes.
    public let goal: Int
    public let trend: Trend

    init(points: [RatingTopic: Int], rating: Int, isLivedIn: Bool) {
        let all = RatingTopic.allCases.map { (topic: $0, points: points[$0, default: 0]) }
        // Sorted is stable, so topics worth the same stay in the order they're always in.
        topics = all.sorted { $0.points > $1.points }
        goal = MayorRating.clamped(all.reduce(0) { $0 + $1.points })
        let gap = goal - rating
        trend = !isLivedIn || abs(gap) <= Self.steadyWithin ? .steady : gap > 0 ? .rising : .falling
    }
}

extension CitySimulation {
    /// What residents think of the mayor now. Some of it is counted on the map, so ask once in a
    /// while and not each frame.
    public func mayorOpinion() -> MayorOpinion {
        let points = Dictionary(uniqueKeysWithValues: RatingTopic.allCases.map { ($0, ratingPoints(on: $0)) })
        return MayorOpinion(points: points, rating: rating.value, isLivedIn: census.cityPopulation > 0)
    }

    /// How many points a topic is worth to the mayor now, above zero for what residents like. Some
    /// are counted on the map, so ask once in a while and not each frame.
    public func ratingPoints(on topic: RatingTopic) -> Int {
        // With nobody living there, nobody minds how life is.
        guard census.cityPopulation > 0 else { return rating.points(on: topic) }
        return switch topic {
        case .crime: RatingScale.crime.points(for: maps.crimeAverage)
        case .pollution: RatingScale.pollution.points(for: maps.pollutionAverage)
        case .traffic: RatingScale.traffic.points(for: traffic.average)
        case .taxes: RatingScale.taxes.points(for: budget.taxRate)
        case .jobs: RatingScale.jobs.points(for: demand.jobsPerHundred)
        case .power: RatingScale.power.points(for: percentWithoutPower)
        case .services: max(-MayorRating.mostDisliked, expectedServices.reduce(stationPoints) { $0 + missedPoints(for: $1) })
        case .leaving: RatingScale.leaving.points(for: census.percentWhoLeft)
        case .petitions, .deals, .loans: rating.points(on: topic)
        }
    }

    /// Moves the rating a month on. When everyone has left, it stays as they left it.
    func rateMayor() {
        guard census.cityPopulation > 0 else { return rating.forgive(standing: standingDealPoints) }
        rating.move(towards: RatingTopic.allCases.reduce(0) { $0 + ratingPoints(on: $1) }, standing: standingDealPoints)
    }

    // What residents hold against the deals whose buildings are standing.
    private var standingDealPoints: Int {
        definitions.buildings.reduce(0) { $0 - (buildingTally.kinds.contains($1.id) ? $1.deal?.rating ?? 0 : 0) }
    }

    /// What the year earns if the rating stays where it has to, or 0 when it has been too low already.
    var yearsGrant: Int {
        guard let grant = definitions.economy.grant, rating.lowestThisYear >= grant.rating else { return 0 }
        return grant.yearlyMoney(population: census.cityPopulation)
    }

    private var percentWithoutPower: Int {
        let buildings = countBuildings()
        return buildings > 0 ? countUnpowered() * 100 / buildings : 0
    }

    /// What residents make of how the roads, fire, and police are kept up.
    var stationPoints: Int { RatingScale.services.points(for: serviceStanding) }

    // A station the city is big enough to need, and hasn't, is as bad as one with no money. A
    // village that does without isn't judged for it.
    private var serviceStanding: Int {
        func station(_ stations: CityCondition, _ funding: CityCondition) -> Int {
            standing(on: stations) > 0 ? standing(on: funding) : needsStations ? 0 : RatingScale.services.fine
        }
        return (standing(on: .roadFunding) + station(.fireStations, .fireFunding) + station(.policeStations, .policeFunding)) / 3
    }
}
