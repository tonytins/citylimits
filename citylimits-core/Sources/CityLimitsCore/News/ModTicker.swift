/// What mods have the news ticker say, beside the game's own lines or in place of them. It's for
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

    public init() {}

    public var isEmpty: Bool { self == ModTicker() }
}

// MARK: Reading

extension ModTicker {
    /// Takes the `<silence>` of a spec file's `<ticker>`. The rest of the file is the definitions'.
    mutating func apply(_ file: SpecFile, folder: String) throws(FormatError) {
        let ignored = IgnoredParts()
        do throws(FormatError) {
            var root = try XMLFields.root(XMLTag.parse(file.text), "definitions", ignored: ignored)
            guard var ticker = try root.object("ticker") else { return }
            for var silence in ticker.elements("silence") {
                guard silence.has("headlines") || silence.has("stories") || silence.has("fnn") else {
                    throw FormatError("\(silence.path): needs headlines, stories, or fnn.")
                }
                silentHeadlines.names.formUnion(Self.sets(&silence, "headlines", of: Headlines.setNames, always: Headlines.hintNames, ignored))
                silentStories.names.formUnion(silence.strings("stories") ?? [])
                silentFNN.names.formUnion(Self.sets(&silence, "fnn", of: RegionHeadlines.setNames, ignored))
                silence.finish()
            }
            ticker.finish()
        } catch {
            throw FormatError("\(file.name): \(error.message)")
        }
        ignored.log("\(folder)/\(file.name)")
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
                case .headlines: Self.add(line, to: name, in: &headlines, of: Headlines.setNames, ignored)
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
