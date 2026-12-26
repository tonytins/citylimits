/// What the news ticker goes by: when each of its sets is news and how often, the game's until a mod
/// changes it, and what mods have it say beside the game's own lines or in place of them. It's for
/// show and changes nothing in a city, so it isn't part of the definitions: no city or region keeps
/// it, and each player's ticker says what their own mods do.
public struct ModTicker: Hashable, Sendable {
    /// A table of the ticker's, by the name the game's own has.
    enum Table: String, CaseIterable {
        case messages = "_19_messages"
        case headlines = "_21_headlines"
        case stories = "_23_stories"
        case fnn = "_24_fnn"

        var path: String { ModTable.path(rawValue) }
    }

    /// Which of the game's own lines of one table aren't told.
    public struct Silence: Hashable, Sendable {
        static let everything = "all"
        /// Nothing left out.
        public static let none = Silence()
        /// The names of sets or stories, or `all`.
        public internal(set) var names: Set<String> = []

        public func covers(_ name: String) -> Bool { names.contains(Self.everything) || names.contains(name) }
        /// Each name given, but for `all`.
        public var each: Set<String> { names.subtracting([Self.everything]) }
    }

    /// Lines to add to the game's sets, by the set's name.
    public internal(set) var headlines: [String: [String]] = [:]
    /// When each set that goes by a trigger is news, the game's first. Its lines are among the headlines, by its id.
    public internal(set) var triggers: [NewsTrigger] = []
    public internal(set) var pace = TickerPace.blank
    /// Lines of running stories, by the story's name, and the names in the order they came. One the
    /// game tells too goes on where the game's leaves off.
    public internal(set) var stories: [String: [String]] = [:]
    public internal(set) var storyNames: [String] = []
    public internal(set) var fnn: [String: [String]] = [:]
    /// The city's messages in a mod's words.
    public internal(set) var messages: [CityMessage: String] = [:]
    public internal(set) var silentHeadlines = Silence()
    public internal(set) var silentStories = Silence()
    public internal(set) var silentFNN = Silence()

    /// The game's own, with nothing from mods.
    public init() { self = BaseGame.bundled.ticker }

    /// What the game's own files are applied to.
    static let blank = ModTicker(blank: ())
    private init(blank: Void) {}

    /// When everything is told, without the lines.
    var withoutLines: ModTicker {
        var ticker = ModTicker.blank
        (ticker.triggers, ticker.pace) = (triggers, pace)
        return ticker
    }
}

// MARK: Reading

extension ModTicker {
    /// Takes a spec file's `<ticker>`: its pace, what it silences, and the news of its own. The rest of the file is the definitions'.
    mutating func apply(_ file: SpecFile, folder: String) throws(FormatError) {
        let ignored = IgnoredParts()
        do throws(FormatError) {
            var root = try XMLFields.root(XMLTag.parse(file.text), "definitions", ignored: ignored)
            guard var ticker = try root.object("ticker") else { return }
            if var given = try ticker.object("pace") {
                try pace.change(&given)
                given.finish()
            }
            for var silence in ticker.elements("silence") {
                guard silence.has("headlines") || silence.has("stories") || silence.has("fnn") else {
                    throw FormatError("\(silence.path): needs headlines, stories, or fnn.")
                }
                silentHeadlines.names.formUnion(Self.sets(&silence, "headlines", of: Headlines.setNames, always: Headlines.hintNames, ignored))
                silentStories.names.formUnion(silence.strings("stories") ?? [])
                silentFNN.names.formUnion(Self.sets(&silence, "fnn", of: RegionHeadlines.setNames, ignored))
                silence.finish()
            }
            var seen = Set<String>()
            for var news in ticker.elements("news") {
                try addNews(&news, seen: &seen)
                news.finish()
            }
            ticker.finish()
        } catch {
            throw FormatError("\(file.name): \(error.message)")
        }
        ignored.log("\(folder)/\(file.name)")
    }

    // One with the id of a trigger that's there, the game's or an earlier mod's, takes its place, and adds to its lines.
    private mutating func addNews(_ news: inout XMLFields, seen: inout Set<String>) throws(FormatError) {
        let id = try news.requiredString("id")
        guard SpecFormat.isValidOrdinanceId(id) else {
            throw FormatError("\(news.at("id")): '\(id)' needs 1 to 64 letters and digits, starting with a letter.")
        }
        guard !Headlines.setNames.contains(id) || HeadlineOccasion(rawValue: id).map({ !HeadlineOccasion.found.contains($0) }) == true else {
            throw FormatError("\(news.at("id")): '\(id)' is a set only the game can tell when to use, so news of your own needs another id.")
        }
        guard seen.insert(id).inserted else { throw FormatError("\(news.at("id")): '\(id)' is defined twice.") }
        var conditions = [try Self.condition(&news)]
        for var and in news.elements("and") {
            conditions.append(try Self.condition(&and))
            and.finish()
        }
        guard conditions.count <= SpecFormat.maxNewsConditions else {
            throw FormatError("\(news.path): has \(conditions.count) conditions; the most is \(SpecFormat.maxNewsConditions).")
        }
        let rest = try news.int("rest", in: SpecFormat.newsRests) ?? CityNewsLines.usualRest
        let trigger = NewsTrigger(id: id, conditions: conditions, rest: rest)
        for line in news.elements("headline") {
            line.finish()
            headlines[id, default: []].append(try SpecFormat.line(line.tag.text, atMost: SpecFormat.maxLineLength, at: line.path))
        }
        if let index = triggers.firstIndex(where: { $0.id == id }) {
            triggers[index] = trigger
            return
        }
        guard triggers.count < SpecFormat.maxNews else {
            throw FormatError("\(news.at("id")): '\(id)' would be news \(triggers.count + 1); the most is \(SpecFormat.maxNews).")
        }
        triggers.append(trigger)
    }

    private static func condition(_ fields: inout XMLFields) throws(FormatError) -> NewsTrigger.Condition {
        let (condition, limit) = try CityDefinitions.condition(&fields)
        return NewsTrigger.Condition(condition: condition, limit: limit)
    }

    private static func sets(_ silence: inout XMLFields, _ key: String, of known: Set<String>, always: Set<String> = [], _ ignored: IgnoredParts) -> [String] {
        (silence.strings(key) ?? []).filter { name in
            guard !always.contains(name) else {
                ignored.add("\(silence.at(key)): '\(name)' warns of a disaster, so it can't be silenced.")
                return false
            }
            let isKnown = name == Silence.everything || known.contains(name)
            if !isKnown { ignored.add("\(silence.at(key)): '\(name)' isn't a set this version knows, so it's ignored.") }
            return isKnown
        }
    }

    /// Takes a table's lines. The first problem refuses the table.
    mutating func apply(_ table: Table, _ text: String, folder: String) throws(FormatError) {
        let ignored = IgnoredParts()
        do throws(FormatError) {
            var reworded = Set<CityMessage>()
            for (name, text) in try ModTable.entries(text) {
                guard !name.isEmpty, Int(name) == nil else { throw FormatError("'\(name)' needs to be a number, a period, and the name of its set.") }
                let line = try SpecFormat.line(text, atMost: SpecFormat.maxLineLength, at: name)
                switch table {
                case .messages:
                    guard let message = CityMessage(rawValue: name) else {
                        ignored.add("\(name): isn't a message this version knows, so it's ignored.")
                        continue
                    }
                    guard reworded.insert(message).inserted else { throw FormatError("\(name): is given twice.") }
                    messages[message] = line
                case .headlines: Self.add(line, to: name, in: &headlines, of: Headlines.setNames.union(triggers.map(\.id)), ignored)
                case .fnn: Self.add(line, to: name, in: &fnn, of: RegionHeadlines.setNames, ignored)
                case .stories:
                    if stories[name] == nil { storyNames.append(name) }
                    stories[name, default: []].append(line)
                }
            }
        } catch {
            throw FormatError("\(table.path): \(error.message)")
        }
        ignored.log("\(folder)/\(table.path)")
    }

    private static func add(_ line: String, to name: String, in sets: inout [String: [String]], of known: Set<String>, _ ignored: IgnoredParts) {
        guard known.contains(name) else { return ignored.add("\(name): isn't a set this version knows, so it's ignored.") }
        sets[name, default: []].append(line)
    }
}

extension TickerPace {
    static let often = 1...1000

    /// Takes what an entry gives, and leaves the rest.
    mutating func change(_ entry: inout XMLFields) throws(FormatError) {
        let given = (
            stories: try entry.int("stories", in: Self.often), tips: try entry.int("tips", in: Self.often),
            tipsInEmptyCity: try entry.int("tipsInEmptyCity", in: Self.often), flavour: try entry.int("flavour", in: 0...100),
            fnn: try entry.int("fnn", in: Self.often))
        stories = given.stories ?? stories
        tips = given.tips ?? tips
        tipsInEmptyCity = given.tipsInEmptyCity ?? tipsInEmptyCity
        flavour = given.flavour ?? flavour
        fnn = given.fnn ?? fnn
    }
}

// MARK: A copy of the game's news

extension ModTicker {
    /// This with what a copy of the game's `news` folder says, in which only what was changed counts:
    /// a set, a story, or a message that says something else takes the place of the game's, and one
    /// that's gone isn't told. `brings` are the tables the copy has.
    func taking(_ copy: ModTicker, brings: Set<Table>, over game: ModTicker) -> ModTicker {
        var result = self
        (result.triggers, result.pace) = (copy.triggers, copy.pace)
        if brings.contains(.messages) {
            result.messages.merge(copy.messages.filter { game.messages[$0.key] != $0.value }) { $1 }
        }
        result.silentHeadlines.names.formUnion(copy.silentHeadlines.names)
        result.silentStories.names.formUnion(copy.silentStories.names)
        result.silentFNN.names.formUnion(copy.silentFNN.names)
        if brings.contains(.headlines) {
            Self.replace(copy.headlines, over: game.headlines, in: &result.headlines, &result.silentHeadlines, always: Headlines.hintNames)
        } else {
            // Lines can be in the XML too, with the news they're of.
            result.headlines.merge(copy.headlines) { $0 + $1 }
        }
        if brings.contains(.fnn) { Self.replace(copy.fnn, over: game.fnn, in: &result.fnn, &result.silentFNN) }
        if brings.contains(.stories) {
            Self.replace(copy.stories, over: game.stories, in: &result.stories, &result.silentStories)
            result.storyNames += copy.storyNames.filter { result.stories[$0] != nil && !result.storyNames.contains($0) }
        }
        return result
    }

    private static func replace(
        _ copy: [String: [String]], over game: [String: [String]], in lines: inout [String: [String]], _ silence: inout Silence, always: Set<String> = []
    ) {
        for name in Set(copy.keys).union(game.keys) {
            let (now, before) = (copy[name] ?? [], game[name] ?? [])
            guard now != before else { continue }
            guard !always.contains(name) else {
                // The game's signs of a disaster are told whatever a mod says, so only new ones count.
                lines[name, default: []] += now.filter { !before.contains($0) }
                continue
            }
            if !before.isEmpty { silence.names.insert(name) }
            if !now.isEmpty { lines[name, default: []] += now }
        }
    }
}
