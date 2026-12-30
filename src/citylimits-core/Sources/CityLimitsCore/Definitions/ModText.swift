import Foundation
import SwiftCST

/// The tables a mod can keep its words in, apart from its numbers, so they can be edited or
/// translated on their own. They become part of the definitions, so a region's players get them
/// with its rules. A table words what the XML has: it adds nothing to a city.
enum ModTable: String, CaseIterable {
    case ordinances = "_1_ordinances"
    case zones = "_2_zones"
    case places = "_3_places"
    case advisors = "_4_advisors"
    case topics = "_5_topics"
    case petitioners = "_6_petitioners"
    // Apart from the places', so a version without public services passes over it.
    case services = "_7_services"
    case neighbours = "_8_neighbours"

    /// Where it is within a mod's folder. English is the only language so far.
    var path: String { Self.path(rawValue) }
    static func path(_ name: String) -> String { "english.dir/\(name).cst" }

    /// What an entry's id names, and what can be said of it, for telling a modder of a mistake.
    fileprivate var entry: (what: String, parts: String) {
        switch self {
        case .ordinances: ("an ordinance", "name, description, or petition")
        case .zones: ("a zone", "name or description")
        case .places: ("a building or infrastructure", "name, description, or petition")
        case .advisors: ("an advisor", "name, role, introduction, opinion, or aside")
        case .topics: ("a topic", "headline or advice")
        case .petitioners: ("a petitioner", "name, group, plea, thanks, or grumble")
        case .services: ("a public service", "name")
        case .neighbours: ("a neighbour", "name, mayor, greeting, or grudge")
        }
    }
}

extension ModTable {
    /// A table's texts in order, each with its name, or its number when it has none.
    static func entries(_ text: String) throws(FormatError) -> [(name: String, text: String)] {
        let table = CSTTable(text)
        for problem in table.problems {
            switch problem {
            case .unclosedValue(let line): throw FormatError("line \(line): the text has no closing ^.")
            case .repeatedKey(let key, let line): throw FormatError("line \(line): \(key) is there already.")
            }
        }
        return table.entries.compactMap { entry in entry.value.map { (entry.name ?? entry.key ?? "", CST.format($0, with: [])) } }
    }
}

/// One entry of a mod's table, such as `bikeLanes.name`: whose words they are, what they are, and
/// the words, which are checked for length when they're asked for.
private struct ModWords {
    var entry: String
    var id: String
    var part: String
    private var text: String

    init(entry: String, id: String, part: String, text: String) { (self.entry, self.id, self.part, self.text) = (entry, id, part, text) }

    func name() throws(FormatError) -> String { try SpecFormat.line(text, atMost: SpecFormat.maxNameLength, at: entry) }
    func line() throws(FormatError) -> String { try SpecFormat.line(text, atMost: SpecFormat.maxLineLength, at: entry) }
    func speech() throws(FormatError) -> String { try SpecFormat.speech(text, at: entry) }

    func isNot(_ what: String) -> FormatError { FormatError("\(entry): '\(id)' isn't \(what).") }
}

/// Whether an entry's words were used, or why they were left out.
private enum Wording {
    case used
    case unknownPart
    case ignored(String)
}

/// What has a name, and a description in the Query window.
private protocol NamedPlace {
    var name: String { get set }
    var notes: PlaceNotes { get set }
}

extension ZoneSpec: NamedPlace {}
extension PlantSpec: NamedPlace {}
extension ServiceSpec: NamedPlace {}
extension FacilitySpec: NamedPlace {}
extension BuildingSpec: NamedPlace {}

extension CityDefinitions {
    /// These definitions with the words of a mod's table, over any the XML gave. The first problem
    /// refuses the table. `folder` is the mod's, for the log.
    func worded(by table: ModTable, _ text: String, folder: String) throws(FormatError) -> CityDefinitions {
        var result = self
        let ignored = IgnoredParts()
        do throws(FormatError) {
            for words in try Self.entries(of: table, text) {
                switch try result.apply(words, of: table) {
                case .used: break
                case .unknownPart: ignored.add("\(words.entry): '\(words.part)' isn't something this version knows, so it's ignored.")
                case .ignored(let why): ignored.add("\(words.entry): \(why), so it's ignored.")
                }
            }
            if let half = result.advisorTopics.first(where: { $0.words.map { $0.headline.isEmpty || $0.advice.isEmpty } ?? false }) {
                throw FormatError("\(half.id): needs its headline and its advice together.")
            }
        } catch {
            throw FormatError("\(table.path): \(error.message)")
        }
        ignored.log("\(folder)/\(table.path)")
        return result
    }

    private static func entries(of table: ModTable, _ text: String) throws(FormatError) -> [ModWords] {
        var seen = Set<String>()
        var entries: [ModWords] = []
        for (entry, text) in try ModTable.entries(text) {
            let parts = entry.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2 else {
                throw FormatError("'\(entry)' needs to be \(table.entry.what)'s id, a period, and \(table.entry.parts).")
            }
            guard seen.insert(entry).inserted else { throw FormatError("\(entry): is given twice.") }
            entries.append(ModWords(entry: entry, id: parts[0], part: parts[1], text: text))
        }
        return entries
    }

    private mutating func apply(_ words: ModWords, of table: ModTable) throws(FormatError) -> Wording {
        switch table {
        case .ordinances: try wordOrdinance(words)
        case .zones: try wordZone(words)
        case .places: try wordPlace(words)
        case .advisors: try wordAdvisor(words)
        case .topics: try wordTopic(words)
        case .petitioners: try wordPetitioner(words)
        case .services: try wordService(words)
        case .neighbours: try wordNeighbour(words)
        }
    }

    private mutating func wordOrdinance(_ words: ModWords) throws(FormatError) -> Wording {
        // The residents ask for a tax cut as they do for an ordinance, and it goes by an id of its own.
        if words.id == Petition.taxCutID {
            return words.part == "petition" ? try Self.word(&economy.taxCut, words, of: "a tax cut") : .unknownPart
        }
        guard let index = ordinances.firstIndex(where: { $0.id == words.id }) else { throw words.isNot("an ordinance") }
        switch words.part {
        case "name": ordinances[index].name = try words.name()
        case "description": ordinances[index].description = try words.line()
        case "petition": return try Self.word(&ordinances[index].petition, words, of: "this ordinance")
        default: return .unknownPart
        }
        return .used
    }

    private static func word(_ petition: inout PetitionSpec?, _ words: ModWords, of what: String) throws(FormatError) -> Wording {
        let headline = try words.line()
        guard petition != nil else { return .ignored("nobody asks for \(what)") }
        petition?.headline = headline
        return .used
    }

    private mutating func wordZone(_ words: ModWords) throws(FormatError) -> Wording {
        if let use = SpecFormat.use(words.id, in: SpecFormat.zoneIds) { return try Self.word(&zones[use]!, words) }
        guard var type = zoneTypes[words.id] else { throw words.isNot("a zone") }
        let wording = try Self.word(&type, words)
        try setZoneType(type)
        return wording
    }

    // Everything built that isn't a zone. A mod can give a building an id the game has for something
    // else, and then only the XML can say which is meant.
    private mutating func wordPlace(_ words: ModWords) throws(FormatError) -> Wording {
        let id = words.id
        let building = buildings.firstIndex { $0.id == id }
        let plant = SpecFormat.use(id, in: SpecFormat.plantIds), service = SpecFormat.use(id, in: SpecFormat.serviceIds)
        let facility = SpecFormat.use(id, in: SpecFormat.facilityIds)
        let isInfrastructure = SpecFormat.infrastructureIds.contains(id)
        guard building == nil || (plant == nil && service == nil && facility == nil && !isInfrastructure) else {
            throw FormatError("\(words.entry): '\(id)' is a mod's building and one of the game's own, so its words have to be in the XML.")
        }
        if let building {
            guard words.part == "petition" else { return try Self.word(&buildings[building], words) }
            var petition = buildings[building].deal?.petition
            let wording = try Self.word(&petition, words, of: "this building")
            if let petition { buildings[building].deal?.petition = petition }
            return wording
        }
        if let plant { return try Self.word(&plants[plant]!, words) }
        if let service { return try Self.word(&services[service]!, words) }
        if let facility { return try Self.word(&facilities[facility]!, words) }
        guard isInfrastructure else { throw words.isNot("a building or infrastructure") }
        guard words.part == "description" else { return .unknownPart }
        let description = try words.line()
        guard !SpecFormat.infrastructureWithoutNotes.contains(id) else { return .ignored("\(id) isn't a place in the city") }
        infrastructure.notes[id, default: PlaceNotes()].description = description
        return .used
    }

    private static func word(_ place: inout some NamedPlace, _ words: ModWords) throws(FormatError) -> Wording {
        switch words.part {
        case "name": place.name = try words.name()
        case "description": place.notes.description = try words.line()
        default: return .unknownPart
        }
        return .used
    }

    // `opinion` is what they think of any ordinance, `opinion.` and an id, what they think of one, and
    // `aside.` and an id, something they say in passing.
    private mutating func wordAdvisor(_ words: ModWords) throws(FormatError) -> Wording {
        guard let index = advisors.firstIndex(where: { $0.id == AdvisorSpec.currentID(words.id) }) else { throw words.isNot("an advisor") }
        switch words.part {
        case "name": advisors[index].name = try words.name()
        case "role": advisors[index].role = try words.name()
        case "introduction": advisors[index].introduction = try words.speech()
        case "opinion": try advisors[index].think(try words.speech(), of: nil, at: words.entry)
        case let part where part.hasPrefix("opinion."):
            let id = try Self.opinionId(String(part.dropFirst("opinion.".count)), at: words.entry)
            try advisors[index].think(try words.speech(), of: id, at: words.entry)
        case let part where part.hasPrefix("aside."):
            let id = try Self.validId(String(part.dropFirst("aside.".count)), at: words.entry)
            try advisors[index].mention(try words.speech(), as: id, at: words.entry)
        default: return .unknownPart
        }
        return .used
    }

    private mutating func wordTopic(_ words: ModWords) throws(FormatError) -> Wording {
        guard let index = advisorTopics.firstIndex(where: { $0.id == words.id }) else { throw words.isNot("a topic") }
        guard ["headline", "advice"].contains(words.part) else { return .unknownPart }
        // The game's own words aren't in the definitions, so one it words starts with neither half.
        var both = advisorTopics[index].words ?? AdvisorTopic.Words(headline: "", advice: "")
        if words.part == "headline" { both.headline = try words.line() } else { both.advice = try words.speech() }
        advisorTopics[index].words = both
        return .used
    }

    private mutating func wordService(_ words: ModWords) throws(FormatError) -> Wording {
        guard let index = publicServices.firstIndex(where: { $0.id == words.id }) else { throw words.isNot("a public service") }
        guard words.part == "name" else { return .unknownPart }
        publicServices[index].name = try words.name()
        return .used
    }

    private mutating func wordNeighbour(_ words: ModWords) throws(FormatError) -> Wording {
        guard let index = neighbours.firstIndex(where: { $0.id == words.id }) else { throw words.isNot("a neighbour") }
        switch words.part {
        case "name": neighbours[index].name = try SpecFormat.townName(try words.name(), at: words.entry)
        case "mayor": neighbours[index].mayor = try words.name()
        case "greeting": neighbours[index].greeting = try words.speech()
        case "grudge": neighbours[index].grudge = try words.speech()
        default: return .unknownPart
        }
        return .used
    }

    private mutating func wordPetitioner(_ words: ModWords) throws(FormatError) -> Wording {
        guard let index = petitioners.firstIndex(where: { $0.id == words.id }) else { throw words.isNot("a petitioner") }
        switch words.part {
        case "name": petitioners[index].name = try words.name()
        case "group": petitioners[index].group = try words.name()
        case "plea": petitioners[index].plea = try words.speech()
        case "thanks": petitioners[index].thanks = try words.speech()
        case "grumble": petitioners[index].grumble = try words.speech()
        default: return .unknownPart
        }
        return .used
    }
}
