/// What a mod has the Query window say of something in the city, beside what the game says of it.
/// It's only told, and changes nothing in the city.
public struct PlaceNotes: Hashable, Sendable {
    public struct Reading: Hashable, Sendable {
        public enum Source: Hashable, Sendable {
            /// The mod's own words.
            case words(String)
            /// A number for each level a zone's building has, from level 1 up.
            case levels([Int])
            /// One of the city's own numbers.
            case city(CityCondition)
        }

        public var label: String
        public var source: Source
    }

    public var description: String?
    public var readings: [Reading] = []
}

extension CityDefinitions {
    /// What mods say of a tile, given the centre of what's there.
    func notes(of state: TileState, on map: TileMap) -> PlaceNotes {
        if state.isZoned { return zone(of: state, on: map).notes }
        if let building = building(of: state, on: map) { return building.notes }
        if let plant = plants[state.use] { return plant.notes }
        if let service = services[state.use] { return service.notes }
        if let facility = facilities[state.use] { return facility.notes }
        // A crossing is told of as its rail, or else its road, as it's named.
        let id: String? = if state.isRail { state.isTunnel ? "tunnel" : "rail" }
            else if state.isRoad { state.isBridge ? "bridge" : "road" }
            else if state.use == .powerLine { state.kind == .water ? "underwaterPowerLine" : "powerLine" }
            else if state.use == .park { "park" }
            else { nil }
        return id.flatMap { infrastructure.notes[$0] } ?? PlaceNotes()
    }
}

// MARK: Reading and writing

extension SpecFormat {
    /// The most readings one kind of building can have from mods.
    public static let maxReadings = 4
    /// The longest a reading's label and words may be, to fit the window.
    static let maxReadingLength = 20
    /// What isn't a place in the city, so has nowhere to be told of.
    static let infrastructureWithoutNotes = ["bulldozer", "clearing"]
}

extension PlaceNotes {
    /// Takes an entry's `<description>` and `<readings>`, each only when it's given. The readings
    /// replace those there whole, and an empty `<readings/>` clears them. `levels` is how many
    /// levels a zone's building has, or nil for what has none. Returns whether either was given.
    @discardableResult
    mutating func change(_ entry: inout XMLFields, levels: Int? = nil) throws(FormatError) -> Bool {
        let given = try entry.lineOfText("description")
        if let given { description = given }
        guard let items = try entry.entries("readings", of: "reading") else { return given != nil }
        guard items.count <= SpecFormat.maxReadings else {
            throw FormatError("\(entry.path): has \(items.count) readings; the most is \(SpecFormat.maxReadings).")
        }
        var readings: [Reading] = []
        for var item in items {
            let label = try SpecFormat.line(item.requiredString("label"), atMost: SpecFormat.maxReadingLength, at: item.at("label"))
            guard !readings.contains(where: { $0.label == label }) else { throw FormatError("\(item.at("label")): '\(label)' is given twice.") }
            readings.append(Reading(label: label, source: try Self.source(&item, levels: levels)))
            item.finish()
        }
        self.readings = readings
        return true
    }

    private static func source(_ item: inout XMLFields, levels: Int?) throws(FormatError) -> Reading.Source {
        let words = item.string("value")
        let numbers = try item.ints("levels", in: 0...SpecFormat.maxPrice)
        let city = item.string("of")
        switch (words, numbers, city) {
        case (let words?, nil, nil):
            return .words(try SpecFormat.line(words, atMost: SpecFormat.maxReadingLength, at: item.at("value")))
        case (nil, let numbers?, nil):
            guard let levels else { throw FormatError("\(item.at("levels")): only a zone has levels.") }
            guard numbers.count == levels else {
                throw FormatError("\(item.at("levels")): needs \(levels) numbers, one for each level, not \(numbers.count).")
            }
            return .levels(numbers)
        case (nil, nil, let name?):
            guard let condition = CityCondition(rawValue: name) else {
                throw FormatError("\(item.at("of")): '\(name)' is not one of \(CityCondition.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            return .city(condition)
        default: throw FormatError("\(item.path): needs one of value, levels, or of.")
        }
    }

    /// The elements that say this, to go inside the element of what it's about.
    var tags: [XMLTag] {
        var tags = description.map { [XMLTag("description", text: $0)] } ?? []
        if !readings.isEmpty {
            tags.append(XMLTag("readings", children: readings.map { reading in
                let source: (String, String?) = switch reading.source {
                case .words(let words): ("value", words)
                case .levels(let numbers): ("levels", numbers.map(String.init).joined(separator: " "))
                case .city(let condition): ("of", condition.rawValue)
                }
                return XMLTag("reading", [("label", reading.label), source])
            }))
        }
        return tags
    }
}
