import CityLimitsCore

/// Everything the ticker can say of a city and its region: the game's own lines, with the mods' of
/// the player at this computer among them.
public struct TickerText: Sendable {
    public let headlines: Headlines
    /// What FNN has to say of a region.
    public let regionHeadlines: RegionHeadlines
    /// What a mod asked for that the game doesn't have, for the log: one line each.
    public let problems: [String]
    private let text: GameText
    private let messages: [CityMessage: String]

    /// A message in a mod's words, or the game's.
    public func string(_ message: CityMessage) -> String { messages[message] ?? text.string(message) }

    init(_ text: GameText, mods: ModTicker) {
        self.text = text
        messages = mods.messages

        func set<Key: TextKey>(_ key: Key, _ silence: ModTicker.Silence, _ added: [String: [String]]) -> [String] {
            (silence.covers(key.rawValue) ? [] : text.lines(key)) + (added[key.rawValue] ?? [])
        }
        func headline<Key: TextKey>(_ key: Key) -> [String] {
            let isHint = Headlines.hintNames.contains(key.rawValue)
            return set(key, isHint ? .none : mods.silentHeadlines, mods.headlines)
        }
        func fnn(_ key: RegionNewsText) -> [String] { set(key, mods.silentFNN, mods.fnn) }

        let own = StoryText.allCases.map(\.rawValue)
        let theirs = mods.storyNames.filter { !own.contains($0) }.map { mods.stories[$0] ?? [] }
        headlines = Headlines(
            flavour: headline(HeadlineText.flavour), populationMilestone: headline(HeadlineText.populationMilestone),
            newYear: headline(HeadlineText.newYear),
            reactive: Dictionary(uniqueKeysWithValues: HeadlineOccasion.allCases.map { ($0, headline($0)) }),
            news: mods.triggers.map { CityNewsLines(trigger: $0, lines: mods.headlines[$0.id] ?? []) },
            stories: StoryText.allCases.map { set($0, mods.silentStories, mods.stories) } + theirs, tips: headline(HeadlineText.tip))
        regionHeadlines = RegionHeadlines(
            founded: fnn(.founded), renamed: fnn(.renamed), milestone: fnn(.milestone), largest: fnn(.largest), flavour: fnn(.flavour),
            rivals: fnn(.rivals), mayorAway: fnn(.mayorAway))
        problems = mods.silentStories.each.subtracting(own).sorted().map { "A mod silences the story '\($0)', which the game doesn't tell" }
            + mods.triggers.filter { mods.headlines[$0.id] == nil }.map { "A mod's news '\($0.id)' has no lines, so it's never told" }
    }
}

extension GameText {
    /// What the ticker says, with the lines of the mods given.
    public func ticker(with mods: ModTicker = ModTicker()) -> TickerText { TickerText(self, mods: mods) }
}
