/// What kind of line the ticker shows, which decides how soon it goes out.
public enum NewsKind: Sendable {
    case headline
    /// How the game works, now and then among the headlines.
    case tip
    case advisory
    /// The game's own word to the player, such as that the city was saved, which a disaster
    /// doesn't hold back.
    case notice
    case disaster
    case ordinance
    case neighbour
    /// An advisor asking to be heard.
    case advisor

    // Disasters go first, then the city's own business, then headlines.
    var rank: Int {
        switch self {
        case .disaster: 2
        case .advisory, .notice, .ordinance, .neighbour, .advisor: 1
        case .headline, .tip: 0
        }
    }
}

/// A line for the ticker, and what clicking it opens, if anything.
public struct NewsItem: Hashable, Sendable {
    public var text: String
    public var kind: NewsKind
    public var link: String?

    public init(_ text: String, kind: NewsKind, link: String? = nil) {
        self.text = text
        self.kind = kind
        self.link = link
    }
}

/// The lines waiting for the ticker, most urgent first, at most 16. When it's full, the oldest of
/// the least urgent makes way.
public struct NewsQueue: Sendable {
    public static let capacity = 16

    private var waiting: [NewsItem] = []

    public init() {}

    public var count: Int { waiting.count }

    /// Queues a line behind every line as urgent or more. A blank line, or one already waiting,
    /// is left out.
    public mutating func post(_ item: NewsItem) {
        guard !item.text.trimmingWhitespace.isEmpty, !waiting.contains(item) else { return }
        if waiting.count == Self.capacity {
            let least = waiting.map(\.kind.rank).min()
            waiting.remove(at: waiting.firstIndex { $0.kind.rank == least } ?? 0)
        }
        let at = waiting.firstIndex { $0.kind.rank < item.kind.rank } ?? waiting.count
        waiting.insert(item, at: at)
    }

    public mutating func next() -> NewsItem? {
        waiting.isEmpty ? nil : waiting.removeFirst()
    }

    /// The next of the game's notices, which are all that goes out while the city is paused. The rest
    /// keep their places.
    public mutating func nextNotice() -> NewsItem? {
        waiting.firstIndex { $0.kind == .notice }.map { waiting.remove(at: $0) }
    }

    /// The next line that goes out while a disaster holds the ticker: a disaster's, or a notice.
    /// The rest keep their places.
    public mutating func nextDuringDisaster() -> NewsItem? {
        waiting.firstIndex { $0.kind == .disaster || $0.kind == .notice }.map { waiting.remove(at: $0) }
    }
}

/// Lines that each come out once, in a shuffled order, before any comes round again.
private struct LineBag {
    private var lines: [String]
    private var taken: Int

    init(_ lines: [String]) {
        self.lines = lines
        taken = lines.count
    }

    mutating func next<Random: RandomNumberGenerator>(_ random: inout Random) -> String? {
        guard !lines.isEmpty else { return nil }
        if taken >= lines.count {
            lines.shuffle(using: &random)
            taken = 0
        }
        defer { taken += 1 }
        return lines[taken]
    }
}

/// The last of the ratings that are news to reach, and not yet left behind.
struct RatingMark {
    private static let step = 25
    private static let most = 75
    // How far back past a mark the rating goes before reaching it is news again, as it wavers.
    private static let slack = 10

    // The mark, or 0 between the first ones.
    private var mark: Int

    init(at rating: Int) { mark = Self.mark(at: rating) }

    private static func mark(at rating: Int) -> Int { min(max(rating / step, -most / step), most / step) * step }

    /// The mark the rating has just reached, further from zero or on its other side, or nil when it
    /// hasn't reached one. Coming back towards zero isn't news.
    mutating func move(to rating: Int) -> Int? {
        let now = Self.mark(at: rating)
        if now != 0 && (abs(now) > abs(mark) || now.signum() != mark.signum()) {
            mark = now
            return now
        }
        if rating * mark.signum() < abs(mark) - Self.slack { mark = now }
        return nil
    }
}

/// Writes the ticker's headlines from what the city is up to: a population milestone, the mayor's
/// rating passing one, the new year, a hint of a disaster to come, the next line of a running story, a line the city's state has
/// earned, a tip, or flavour. It uses the game's own random numbers, never the city's, since headlines are
/// for show.
public struct NewsDesk {
    // How many headlines go by before a challenge's disaster is hinted at again.
    private static let hintRest = 12

    private let headlines: Headlines
    // What was news lately, the game's or a mod's, and for how many headlines it isn't again.
    private enum Subject: Hashable { case occasion(HeadlineOccasion), news(String) }
    private var resting: [Subject: Int] = [:]
    // Hints at a challenge's disasters rest apart from the rest, so a false alarm can't hold one back.
    private var hinted: [HeadlineOccasion: Int] = [:]
    private var flavour: LineBag
    private var tips: LineBag
    private var sinceTip = 0
    // The stories in the order they're told, over and over, and how far the one being told has come.
    private var stories: [[String]] = []
    private var storyLine = 0
    private var untilStory: Int
    private var milestonesPassed: Int
    private var newYearShown: Int
    private var ratingMark: RatingMark

    public init(city: CitySimulation, headlines: Headlines) {
        self.headlines = headlines
        untilStory = headlines.pace.stories
        flavour = LineBag(headlines.flavour)
        tips = LineBag(headlines.tips)
        milestonesPassed = Self.milestonesPassed(city.census.cityPopulation)
        newYearShown = city.date.year
        ratingMark = RatingMark(at: city.rating.value)
    }

    /// The next headline, or nil when there are no lines to write one from. `mayor` is what the city
    /// calls its mayor, such as `Mayor Ann`. There's no tip among them unless `givesTips`.
    public mutating func next<Random: RandomNumberGenerator>(for city: CitySimulation, mayor: String, givesTips: Bool = true, random: inout Random) -> NewsItem? {
        func item(_ line: String, _ kind: NewsKind) -> NewsItem { NewsItem(Self.filled(line, for: city, mayor: mayor), kind: kind) }
        resting = resting.mapValues { $0 - 1 }.filter { $0.value > 0 }
        hinted = hinted.mapValues { $0 - 1 }.filter { $0.value > 0 }

        if let line = timely(for: city, &random) { return item(line, .headline) }
        if givesTips, let tip = nextTip(city, &random) { return item(tip, .tip) }
        return usual(for: city, &random).map { item($0, .headline) }
    }

    /// A line with the city's own words in place of `{city}`, `{year}`, and `{mayor}`.
    public static func filled(_ line: String, for city: CitySimulation, mayor: String) -> String {
        line.replacing("{mayor}", with: mayor).replacing("{year}", with: String(city.date.year)).replacing("{city}", with: city.name)
    }

    // What has its own time to be told: a milestone, the new year, a hint, or a story's next line.
    private mutating func timely<Random: RandomNumberGenerator>(for city: CitySimulation, _ random: inout Random) -> String? {
        let passed = Self.milestonesPassed(city.census.cityPopulation)
        if passed > milestonesPassed {
            milestonesPassed = passed
            let count = Self.grouped(Headlines.populationMilestones[passed - 1])
            if let line = headlines.populationMilestone.randomElement(using: &random) { return line.replacing("{count}", with: count) }
        }

        if let reached = ratingMark.move(to: city.rating.value), let line = headlines.rating[reached]?.randomElement(using: &random) { return line }

        let date = city.date
        if date.month == 1 && date.year > newYearShown {
            newYearShown = date.year
            if let line = headlines.newYear.randomElement(using: &random) { return line }
        }

        if let hint = hint(city, &random) { return hint }
        return nextStoryLine(city, &random)
    }

    // What the city's state has earned, or flavour.
    private mutating func usual<Random: RandomNumberGenerator>(for city: CitySimulation, _ random: inout Random) -> String? {
        if Int.random(in: 0..<100, using: &random) >= headlines.pace.flavour, let reactive = reactive(city, &random) { return reactive }
        return flavour.next(&random)
    }

    // A challenge's disasters are sure to come, so their hints don't wait on chance as others do.
    private mutating func hint<Random: RandomNumberGenerator>(_ city: CitySimulation, _ random: inout Random) -> String? {
        for disaster in DisasterRisk.dated(in: city) {
            let signs = HeadlineOccasion.signs(of: disaster)
            if hinted[signs] == nil, let line = headlines.reactive[signs]?.randomElement(using: &random) {
                hinted[signs] = Self.hintRest
                return line
            }
        }
        return nil
    }

    // One of the lines whose state the city is in, and which hasn't been news lately.
    private mutating func reactive<Random: RandomNumberGenerator>(_ city: CitySimulation, _ random: inout Random) -> String? {
        let occasions = HeadlineOccasion.allCases.filter { occasion in
            resting[.occasion(occasion)] == nil && headlines.reactive[occasion]?.isEmpty == false && occasion.holds(in: city)
        }.map { (Subject.occasion($0), headlines.reactive[$0] ?? [], $0.rest) }
        let news = headlines.news.filter { resting[.news($0.trigger.id)] == nil && !$0.lines.isEmpty && $0.trigger.holds(in: city) }
            .map { (Subject.news($0.trigger.id), $0.lines, $0.trigger.rest) }
        guard let (subject, lines, rest) = (occasions + news).randomElement(using: &random) else { return nil }
        resting[subject] = rest
        return lines.randomElement(using: &random)
    }

    // The stories wait for someone to live here. They're shuffled once and then told in turn, so
    // none follows itself.
    private mutating func nextStoryLine<Random: RandomNumberGenerator>(_ city: CitySimulation, _ random: inout Random) -> String? {
        guard !headlines.stories.isEmpty, city.census.cityPopulation > 0 else { return nil }
        untilStory -= 1
        guard untilStory == 0 else { return nil }
        untilStory = headlines.pace.stories
        if stories.isEmpty { stories = headlines.stories.shuffled(using: &random) }
        let line = stories[0][storyLine]
        storyLine += 1
        if storyLine == stories[0].count {
            storyLine = 0
            stories.append(stories.removeFirst())
        }
        return line
    }

    private mutating func nextTip<Random: RandomNumberGenerator>(_ city: CitySimulation, _ random: inout Random) -> String? {
        sinceTip += 1
        guard sinceTip >= (city.census.cityPopulation > 0 ? headlines.pace.tips : headlines.pace.tipsInEmptyCity) else { return nil }
        sinceTip = 0
        return tips.next(&random)
    }

    static func milestonesPassed(_ population: Int) -> Int {
        Headlines.populationMilestones.prefix { population >= $0 }.count
    }

    // A whole number with commas between the thousands, as 250,000.
    public static func grouped(_ value: Int) -> String {
        let digits = String(value.magnitude)
        var result = ""
        for (index, digit) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 { result.append(",") }
            result.append(digit)
        }
        return value < 0 ? "-" + result : result
    }
}
