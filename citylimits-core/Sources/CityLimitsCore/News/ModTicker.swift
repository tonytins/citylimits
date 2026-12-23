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
    public internal(set) var triggers = NewsTrigger.games
    public internal(set) var pace = TickerPace()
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
    public init() {}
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
        guard !Headlines.setNames.contains(id) || NewsTrigger.games.contains(where: { $0.id == id }) else {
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

    fileprivate var tag: XMLTag {
        XMLTag("pace", [
            ("stories", "\(stories)"), ("tips", "\(tips)"), ("tipsInEmptyCity", "\(tipsInEmptyCity)"), ("flavour", "\(flavour)"), ("fnn", "\(fnn)"),
        ])
    }
}

// MARK: Writing

extension ModTicker {
    /// The game's own triggers and pace, for `common/`, as a mod would write them.
    static var gamesFile: SpecFile {
        let games = ModTicker()
        let news = games.triggers.map { trigger in
            let conditions = trigger.conditions.map { [("when", $0.condition.rawValue), CityDefinitions.attribute(of: $0.limit)] as [(String, String?)] }
            return XMLTag(
                "news", [("id", trigger.id)] + (conditions.first ?? []) + [("rest", "\(trigger.rest)")], children: conditions.dropFirst().map { XMLTag("and", $0) })
        }
        let ticker = XMLTag("ticker", children: [games.pace.tag] + news)
        return SpecFile("ticker.xml", XMLTag("definitions", SchemaLinks.attributes(for: "definitions"), children: [ticker]).document())
    }
}
