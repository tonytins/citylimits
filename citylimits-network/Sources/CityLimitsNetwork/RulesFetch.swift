import CityLimitsCore
import Foundation

/// A player's side of getting what a region runs on: the rules, which the host sends as soon as
/// the player is in, then whatever art they name that isn't here yet. The rules have to come
/// whole, as the player's copy of the city runs on them. Art that doesn't come, or isn't what it
/// should be, is done without.
struct RulesFetch {
    /// How many files are asked for before the first of them is here.
    static let asksAtOnce = 8

    private let art: ArtCache
    private let size: Int
    private var rules = Data()
    private var read: CityDefinitions?
    private var wanted: [String] = []
    private var asked: [String] = []
    private var count = 0
    private var artBytes = 0
    private var arriving: (size: Int, data: Data)?

    init(size: Int, art: ArtCache) throws(FormatError) {
        guard (1...SpecFormat.maxFileBytes).contains(size) else { throw FormatError("The host's rules are too big.") }
        (self.size, self.art) = (size, art)
    }

    /// What the region runs on, once everything that's coming is here.
    var definitions: CityDefinitions? { wanted.isEmpty && asked.isEmpty ? read : nil }

    /// How much is here, from 0 to 1.
    var share: Double {
        guard read != nil else { return 0 }
        guard count > 0 else { return 1 }
        let part = arriving.map { Double($0.data.count) / Double($0.size) } ?? 0
        return (Double(count - wanted.count - asked.count) + part) / Double(count)
    }

    /// Takes the next bytes of what's coming, and returns the art to ask for now.
    mutating func add(_ data: Data) throws(FormatError) -> [String] {
        if let (size, _) = arriving {
            guard arriving!.data.count + data.count <= size else { throw Self.tooMuch }
            arriving!.data.append(data)
            guard let whole = arriving?.data, whole.count == size else { return [] }
            arriving = nil
            _ = art.keep(whole, as: asked.removeFirst())
            return askForMore()
        }
        guard read == nil, rules.count + data.count <= size else { throw Self.tooMuch }
        rules.append(data)
        guard rules.count == size else { return [] }
        guard let text = String(validating: rules, as: UTF8.self) else { throw FormatError("The host's rules aren't text.") }
        let definitions: CityDefinitions
        do throws(FormatError) {
            definitions = try CityDefinitions(rules: text, art: art.folder)
        } catch {
            throw FormatError("The host's rules can't be used: \(error.message)")
        }
        var seen = Set<String>()
        for type in definitions.zoneTypes.values.sorted(by: { $0.id < $1.id }) {
            for path in type.artFiles {
                let name = URL(fileURLWithPath: path).lastPathComponent
                if seen.insert(name).inserted, art.read(name) == nil { wanted.append(name) }
            }
        }
        (read, count) = (definitions, wanted.count)
        return askForMore()
    }

    /// A file that was asked for begins to come.
    mutating func begin(_ name: String, size: Int) throws(FormatError) {
        guard arriving == nil, asked.first == name, (1...RegionRules.maxArtFileBytes).contains(size) else { throw Self.unasked }
        artBytes += size
        guard artBytes <= RegionRules.maxArtBytes else { throw Self.tooMuch }
        arriving = (size, Data())
    }

    /// The host doesn't have a file that was asked for.
    mutating func goWithout(_ name: String) throws(FormatError) -> [String] {
        guard arriving == nil, asked.first == name else { throw Self.unasked }
        asked.removeFirst()
        return askForMore()
    }

    private mutating func askForMore() -> [String] {
        let more = Array(wanted.prefix(Self.asksAtOnce - asked.count))
        wanted.removeFirst(more.count)
        asked += more
        return more
    }

    private static let tooMuch = FormatError("The host sent more than it said it would.")
    private static let unasked = FormatError("The host sent art nobody asked for.")
}
