import CityLimitsFiles
import Foundation

/// A city that has been opened, with what the player should be told about it.
public struct LoadedCity {
    public let city: CitySimulation
    /// Things the player should hear, such as parts this version left out.
    public let notes: [String]
}

extension CitySimulation {
    // MARK: Writing

    /// The city as its file: the Micropolis city, then a box for each part that has something to
    /// say, and last the boxes a newer version left in it. Throws for a map of another size,
    /// and during a disaster.
    func file() throws(FormatError) -> CityContainer {
        let body = try CityBody.micropolis(self)
        var boxes: [CityContainer.Box] = []
        for (shape, value) in parts() {
            let value = shape.type == CityBoxes.city.type ? value.with("id", .string(id.uuidString.lowercased())) : value
            boxes.append(try shape.box(value, keeping: keptFields[shape.name]))
        }
        return try CityContainer(.city, body: body, boxes: boxes + keptBoxes)
    }

    /// The city as a challenge's file starts with it: nobody's yet, with nothing that ties it to
    /// where it was played. `scenario` says what the challenge is.
    func file(startingAs scenario: CityContainer.Box) throws(FormatError) -> CityContainer {
        let body = try CityBody.micropolis(self)
        var boxes = [scenario]
        for (shape, value) in parts() where shape.type != CityBoxes.challenge.type {
            var value = value
            if shape.type == CityBoxes.city.type { value = value.with("mayor", .null) }
            if shape.type == CityBoxes.neighbours.type {
                for each in ["nextDoor", "money", "contracts"] { value = value.with(each, .array([])) }
            }
            boxes.append(try shape.box(value, keeping: keptFields[shape.name]))
        }
        return try CityContainer(.challenge, body: body, boxes: boxes + keptBoxes)
    }

    // MARK: Reading

    /// Opens a city from its file, refusing it whole on the first problem. `fileName` is the city's
    /// name when it has none.
    static func open(_ file: CityContainer, fileName: String, definitions: CityDefinitions) throws(FormatError) -> LoadedCity {
        let contents = try CityBoxes.read(file)
        let loaded = try open(CityBody(file.body), contents.values, fileName: fileName, definitions: definitions)
        (loaded.city.keptBoxes, loaded.city.keptFields) = (contents.unknown, contents.newer)
        // Every city begun from a challenge is one of its own.
        if file.kind == .city, case .string(let text)? = contents.values["city"]?.field("id") {
            guard let id = UUID(uuidString: text) else { throw FormatError("city.id: isn't a UUID.") }
            loaded.city.id = id
        }
        return LoadedCity(city: loaded.city, notes: contents.notes + loaded.notes)
    }

    /// Opens a city from the body alone, as a plain Micropolis city has.
    static func open(_ body: MicropolisBody, fileName: String, seed: Int32, definitions: CityDefinitions) throws(FormatError) -> LoadedCity {
        let loaded = try open(CityBody(body), [:], fileName: fileName, seed: seed, definitions: definitions)
        let city = loaded.city
        // Micropolis writes its funding levels, but opens every city at full funding.
        city.budget.roadFunding = CityBudget.fullFunding
        city.budget.fireFunding = CityBudget.fullFunding
        city.budget.policeFunding = CityBudget.fullFunding
        return loaded
    }

    /// What Load Game's list says of a city, without opening it.
    static func summary(_ file: CityContainer, fileName: String) throws(FormatError) -> (name: String, cityTime: Int, population: Int, funds: Int) {
        let contents = try CityBoxes.read(file)
        let body = CityBody(file.body)
        var name = cityName(fileName)
        if case .string(let own)? = contents.values["city"]?.field("name") { name = own }
        var population = body.residents + body.commerce + body.industry
        if let resume = contents.values["resume"] {
            var census = try JSONFields(resume.field("census"), at: "resume.census")
            population = 0
            for key in ["residentPopulation", "commercialPopulation", "industrialPopulation"] {
                population += try census.requiredInt(key, in: 0...Int(Int32.max))
            }
        }
        return (name, body.cityTime, population, body.funds)
    }
}

extension JSON {
    /// An object with one of its fields changed.
    func with(_ name: String, _ value: JSON) -> JSON {
        guard case .object(let fields) = self else { return self }
        return .object(fields.map { ($0.key, $0.key == name ? value : $0.value) })
    }

    /// An object without one of its fields.
    func without(_ name: String) -> JSON {
        guard case .object(let fields) = self else { return self }
        return .object(fields.filter { $0.key != name })
    }
}
