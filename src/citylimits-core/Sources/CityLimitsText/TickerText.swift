import CityLimitsCore

/// Everything the ticker can say of a city and its region: the game's own lines, with the mods' of
/// the player at this computer among them.
public struct TickerText: Sendable {
    public let headlines: Headlines
    /// What FNN has to say of a region, or of a city and its neighbours.
    public let regionHeadlines: RegionHeadlines
    /// What a mod asked for that the game doesn't have, for the log: one line each.
    public let problems: [String]
    private let text: GameText
    private let messages: [CityMessage: String]

    /// A message in a mod's words, or the game's. With the game's news missing, it's what happened by its
    /// name in the code, such as `Fire Reported`, since a disaster has to be told.
    public func string(_ message: CityMessage) -> String { messages[message] ?? text.lines(message).first ?? Self.plain(message) }

    private static func plain(_ message: CityMessage) -> String {
        GameText.headlineCase(message.rawValue.reduce(into: "") { $0 += $1.isUppercase ? " \($1)" : "\($1)" })
    }

    init(_ text: GameText, mods: ModTicker) {
        self.text = text
        messages = mods.messages

        func set(_ name: String, _ own: [String], _ silence: ModTicker.Silence, _ added: [String: [String]]) -> [String] {
            (silence.covers(name) ? [] : own) + (added[name] ?? [])
        }
        func headline(_ name: String) -> [String] {
            set(name, text.lines(name, in: HeadlineText.table), Headlines.hintNames.contains(name) ? .none : mods.silentHeadlines, mods.headlines)
        }
        func fnn(_ key: RegionNewsText) -> [String] { set(key.rawValue, text.lines(key), mods.silentFNN, mods.fnn) }

        let own = BaseGame.bundled.stories, ownNames = own.map(\.name)
        let stories = own.map { set($0.name, $0.lines, mods.silentStories, mods.stories) }
        let theirs = mods.storyNames.filter { !ownNames.contains($0) }.map { mods.stories[$0] ?? [] }
        func headline(_ key: HeadlineText) -> [String] { headline(key.rawValue) }
        headlines = Headlines(
            flavour: headline(.flavour), populationMilestone: headline(.populationMilestone), newYear: headline(.newYear),
            rating: Headlines.ratingSets.mapValues { headline($0) },
            reactive: Dictionary(uniqueKeysWithValues: HeadlineOccasion.allCases.map { ($0, headline($0.rawValue)) }),
            news: mods.triggers.map { CityNewsLines(trigger: $0, lines: headline($0.id)) },
            stories: stories + theirs, tips: headline(.tip), pace: mods.pace)
        regionHeadlines = RegionHeadlines(
            founded: fnn(.founded), renamed: fnn(.renamed), milestone: fnn(.milestone), largest: fnn(.largest), passed: fnn(.passed),
            flavour: fnn(.flavour), rivals: fnn(.rivals), mayorAway: fnn(.mayorAway), pace: mods.pace)
        problems = mods.silentStories.each.subtracting(ownNames).sorted().map { "A mod silences the story '\($0)', which the game doesn't tell" }
            + mods.triggers.filter { text.lines($0.id, in: HeadlineText.table).isEmpty && mods.headlines[$0.id] == nil }.map { "The news '\($0.id)' has no lines, so it's never told" }
    }
}

extension GameText {
    /// What the ticker says, with the lines of the mods given.
    public func ticker(with mods: ModTicker = ModTicker()) -> TickerText { TickerText(self, mods: mods) }
}
