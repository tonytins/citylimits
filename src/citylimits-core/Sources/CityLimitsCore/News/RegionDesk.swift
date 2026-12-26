/// FNN's lines, which come from the game's text. `{city}` is the city a line is about, `{other}`
/// another in the region or next door, and `{count}` the people it has just reached.
public struct RegionHeadlines: Sendable {
    /// What the sets of lines are called in the game's table, and so in a mod's.
    static let setNames: Set = ["founded", "renamed", "milestone", "largest", "passed", "flavour", "rivals", "mayorAway"]

    public var founded: [String]
    public var renamed: [String]
    public var milestone: [String]
    public var largest: [String]
    /// About a city played alone, when it outgrows a neighbour.
    public var passed: [String]
    /// For any time.
    public var flavour: [String]
    /// About two cities, whatever they're up to.
    public var rivals: [String]
    /// About a city whose mayor isn't in the region.
    public var mayorAway: [String]
    public var pace: TickerPace

    public init(
        founded: [String] = [], renamed: [String] = [], milestone: [String] = [], largest: [String] = [], passed: [String] = [],
        flavour: [String] = [], rivals: [String] = [], mayorAway: [String] = [], pace: TickerPace = TickerPace()
    ) {
        (self.founded, self.renamed, self.milestone, self.largest) = (founded, renamed, milestone, largest)
        (self.passed, self.flavour, self.rivals, self.mayorAway, self.pace) = (passed, flavour, rivals, mayorAway, pace)
    }
}

/// What FNN knows of a city: no more than anyone in its region, or next door, can see.
public struct CityCoverage: Hashable, Sendable {
    public var name: String
    /// Nil until the region has said.
    public var people: Int?
    public var isMayorAway: Bool

    public init(name: String, people: Int? = nil, isMayorAway: Bool = false) {
        (self.name, self.people, self.isMayorAway) = (name, people, isMayorAway)
    }
}

/// Writes the Furry News Network's headlines, which go between a city's own: what has changed in
/// the region since it last looked, and in between, a cable channel filling its hours. A city played alone has
/// its made-up neighbours covered instead. Disasters are never FNN's: those are the game's own alerts. Like
/// `NewsDesk`, it only reads, and uses the game's own random numbers.
public struct RegionDesk {
    /// How many people a city needs before it can be the region's largest.
    static let fewestForLargest = 500
    /// How far ahead, in percent, a city has to be to take the title, so two close ones don't trade it.
    static let leadPercent = 105

    private enum Subject { case none, two, mayorAway }

    private let headlines: RegionHeadlines
    private var chatter: [(line: String, subject: Subject)]
    private var chatterNext: Int
    private var untilChatter: Int
    private var known: [RegionLand.Quarter: CityCoverage] = [:]
    // The most milestones each city has passed, so one that shrinks and grows back isn't news twice.
    private var milestones: [RegionLand.Quarter: Int] = [:]
    private var largest: RegionLand.Quarter?
    // The neighbours a city played alone has passed, or nil before the first look at it.
    private var passed: Set<Side>?
    private var breaking: [String] = []

    public init(headlines: RegionHeadlines) {
        self.headlines = headlines
        untilChatter = headlines.pace.fnn
        chatter = headlines.flavour.map { ($0, .none) } + headlines.rivals.map { ($0, .two) } + headlines.mayorAway.map { ($0, .mayorAway) }
        chatterNext = chatter.count
    }

    /// FNN's headline if it's its turn, or nil for the city's own papers. `shown` is the city on
    /// the screen, whose own papers tell of its milestones.
    public mutating func next<Random: RandomNumberGenerator>(
        covering cities: [RegionLand.Quarter: CityCoverage], shown: RegionLand.Quarter?, random: inout Random
    ) -> NewsItem? {
        look(at: cities, shown: shown, &random)
        return nextLine(cities, &random)
    }

    /// The same for `city`, played alone, and its neighbours.
    public mutating func next<Random: RandomNumberGenerator>(aroundAlone city: CitySimulation, random: inout Random) -> NewsItem? {
        let people = city.census.cityPopulation
        // The city is in the middle, with a neighbour on each side.
        var cities: [RegionLand.Quarter: CityCoverage] = [.middle: CityCoverage(name: city.name, people: people)]
        for neighbour in city.neighbours.all {
            cities[Self.quarter(on: neighbour.side)] = CityCoverage(name: neighbour.name, people: neighbour.population(beside: people))
        }
        look(aroundAlone: cities, &random)
        return nextLine(cities, &random)
    }

    private static func quarter(on side: Side) -> RegionLand.Quarter {
        switch side {
        case .north: .north
        case .east: .east
        case .south: .south
        case .west: .west
        }
    }

    // What has changed, or chatter when it's due.
    private mutating func nextLine<Random: RandomNumberGenerator>(
        _ cities: [RegionLand.Quarter: CityCoverage], _ random: inout Random
    ) -> NewsItem? {
        if !breaking.isEmpty { return NewsItem(breaking.removeFirst(), kind: .headline) }
        untilChatter -= 1
        guard untilChatter <= 0 else { return nil }
        untilChatter = headlines.pace.fnn
        return nextChatter(cities, &random).map { NewsItem($0, kind: .headline) }
    }

    // What has changed since last time. What's there when the player comes in is nobody's news.
    private mutating func look<Random: RandomNumberGenerator>(
        at cities: [RegionLand.Quarter: CityCoverage], shown: RegionLand.Quarter?, _ random: inout Random
    ) {
        let isFirstLook = known.isEmpty
        for quarter in RegionLand.Quarter.allCases {
            guard var city = cities[quarter] else { continue }
            let before = known[quarter]
            if let before, before.name != city.name {
                tell(headlines.renamed, city.name, other: before.name, &random)
            } else if before == nil, !isFirstLook {
                tell(headlines.founded, city.name, &random)
            }
            city.people = city.people ?? before?.people
            known[quarter] = city

            countMilestones(of: city, in: quarter, isTold: quarter != shown, &random)
        }
        crownLargest(&random)
    }

    private mutating func countMilestones<Random: RandomNumberGenerator>(
        of city: CityCoverage, in quarter: RegionLand.Quarter, isTold: Bool, _ random: inout Random
    ) {
        guard let people = city.people else { return }
        let passed = NewsDesk.milestonesPassed(people)
        if let most = milestones[quarter], passed > most, isTold {
            tell(headlines.milestone, city.name, count: Headlines.populationMilestones[passed - 1], &random)
        }
        milestones[quarter] = max(passed, milestones[quarter] ?? 0)
    }

    // Its neighbours' milestones, and those it has passed, each told once. Those behind it when it's
    // opened aren't news.
    private mutating func look<Random: RandomNumberGenerator>(aroundAlone cities: [RegionLand.Quarter: CityCoverage], _ random: inout Random) {
        guard let own = cities[.middle], let people = own.people else { return }
        var behind = Set<Side>()
        for side in Side.allCases {
            guard let neighbour = cities[Self.quarter(on: side)] else { continue }
            countMilestones(of: neighbour, in: Self.quarter(on: side), isTold: true, &random)
            guard people > neighbour.people ?? 0 else { continue }
            behind.insert(side)
            if let passed, !passed.contains(side) { tell(headlines.passed, own.name, other: neighbour.name, &random) }
        }
        passed = (passed ?? []).union(behind)
    }

    private mutating func crownLargest<Random: RandomNumberGenerator>(_ random: inout Random) {
        // Until every city has been counted, the largest may be one that hasn't.
        guard known.count > 1, known.values.allSatisfy({ $0.people != nil }) else { return }
        let first = RegionLand.Quarter.allCases.filter { known[$0] != nil }.max { known[$0]?.people ?? 0 < known[$1]?.people ?? 0 }
        guard let first, let city = known[first], let people = city.people, people >= Self.fewestForLargest, first != largest else { return }
        guard let largest, let old = known[largest] else {
            self.largest = first
            return
        }
        guard people * 100 >= (old.people ?? 0) * Self.leadPercent else { return }
        self.largest = first
        tell(headlines.largest, city.name, other: old.name, &random)
    }

    private mutating func tell<Random: RandomNumberGenerator>(
        _ lines: [String], _ city: String, other: String = "", count: Int = 0, _ random: inout Random
    ) {
        guard let line = lines.randomElement(using: &random) else { return }
        breaking.append(Self.filled(line, city, other: other, count: count))
    }

    // Every line once, in a shuffled order, before any comes round again, passing over those with
    // no city to be about. Twice through is sure to find any line that fits.
    private mutating func nextChatter<Random: RandomNumberGenerator>(
        _ cities: [RegionLand.Quarter: CityCoverage], _ random: inout Random
    ) -> String? {
        let quarters = RegionLand.Quarter.allCases.filter { cities[$0] != nil }
        for _ in 0..<chatter.count * 2 {
            if chatterNext >= chatter.count {
                chatter.shuffle(using: &random)
                chatterNext = 0
            }
            let (line, subject) = chatter[chatterNext]
            chatterNext += 1
            let names = quarters.filter { subject != .mayorAway || cities[$0]?.isMayorAway == true }.compactMap { cities[$0]?.name }.shuffled(using: &random)
            switch subject {
            case .none: return line
            case .two where names.count > 1: return Self.filled(line, names[0], other: names[1])
            case .mayorAway where !names.isEmpty: return Self.filled(line, names[0])
            default: continue
            }
        }
        return nil
    }

    private static func filled(_ line: String, _ city: String, other: String = "", count: Int = 0) -> String {
        line.replacing("{count}", with: NewsDesk.grouped(count)).replacing("{city}", with: city).replacing("{other}", with: other)
    }
}
