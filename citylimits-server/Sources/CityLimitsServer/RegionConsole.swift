import CityLimitsCore

/// Drives a region with lines of JSON: an object asks for one thing, and is answered with one.
/// `docs/server.md` lists them.
public struct RegionConsole {
    static let maxLineBytes = 8192

    private let region: Region
    /// Whether it was asked to stop.
    public private(set) var isDone = false

    public init(_ region: Region) {
        self.region = region
    }

    /// Does what a line asks, and returns the answer's line.
    public mutating func answer(_ line: String) -> String {
        do throws(FormatError) {
            guard line.utf8.count <= Self.maxLineBytes else { throw FormatError("A line is at most \(Self.maxLineBytes) bytes.") }
            return JSON.object([("ok", .bool(true))] + (try carryOut(line))).line()
        } catch {
            return JSON.object([("ok", .bool(false)), ("error", .string(error.message))]).line()
        }
    }

    private mutating func carryOut(_ line: String) throws(FormatError) -> [(key: String, value: JSON)] {
        let request: JSON
        do throws(FormatError) { request = try JSON.parse(line) } catch { throw FormatError("The line isn't valid JSON.") }
        guard case .object = request else { throw FormatError("A line is an object, such as {\"do\":\"status\"}.") }
        var fields = try JSONFields(request, at: "")
        let noun = "'do' takes here"
        switch try fields.requiredString("do") {
        case "found":
            let id = try fields.requiredString("city")
            let name = try fields.requiredString("name")
            let seed = try fields.requiredInt("seed", in: Int(Int32.min)...Int(Int32.max))
            try fields.finish(noun: noun)
            try region.found(id, name: name, seed: Int32(seed))
            return time
        case "command":
            let id = try fields.requiredString("city")
            let command = try CityCommand(line: fields.requiredString("command"))
            try fields.finish(noun: noun)
            switch try region.perform(command, in: id) {
            case .done: return [("taken", .bool(true))]
            case .built(let result) where result.changed: return [("taken", .bool(true)), ("cost", .int(result.cost))]
            case .built(let result): return [("taken", .bool(false)), ("reason", .string("\(result.reason)"))]
            case .refused(let reason): return [("taken", .bool(false)), ("reason", .string("\(reason)"))]
            }
        case "run":
            let steps = try fields.requiredInt("steps", in: 0...Region.maxSteps)
            try fields.finish(noun: noun)
            try region.run(steps: steps)
            return time
        case "save":
            try fields.finish(noun: noun)
            return [("unsaved", .array(try region.save().map(JSON.string)))]
        case "status":
            try fields.finish(noun: noun)
            return time + [("cities", .array(region.cities.map(status)))]
        case "stop":
            try fields.finish(noun: noun)
            isDone = true
            return []
        case let other:
            throw FormatError("do: '\(other)' isn't one of found, command, run, save, status, stop.")
        }
    }

    private var time: [(key: String, value: JSON)] { [("step", .int(region.step)), ("date", .string("\(region.date)"))] }

    private func status(_ city: RegionCity) -> JSON {
        .object([
            ("city", .string(city.id)), ("name", .string(city.city.name)), ("population", .int(city.city.census.cityPopulation)),
            ("funds", .int(city.city.treasury.funds)), ("disaster", .bool(city.city.holdsSaving)), ("savedStep", .int(city.savedStep)),
            ("checksum", .string(city.city.checksum().hex)),
        ])
    }
}
