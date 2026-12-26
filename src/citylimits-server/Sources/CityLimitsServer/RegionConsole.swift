import CityLimitsCore
import CityLimitsNetwork

/// Drives a region with lines of JSON: an object asks for one thing, and is answered with one.
/// `docs/server.md` lists them.
public struct RegionConsole {
    static let maxLineBytes = 8192

    private let region: Region
    // Who's connected, when the region has players, and the port it listens on, or 0 without one.
    private let host: RegionHost?
    private let port: Int
    /// Whether it was asked to stop.
    public private(set) var isDone = false

    public init(_ region: Region) { self.init(region, host: nil, port: 0) }

    init(_ region: Region, host: RegionHost?, port: Int) {
        (self.region, self.host, self.port) = (region, host, port)
    }

    /// Stops as the `stop` line does.
    mutating func stop() { isDone = true }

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
            try fields.finish(noun: noun)
            guard let quarter = RegionLand.Quarter(rawValue: id) else {
                throw FormatError("city: '\(id)' isn't a quarter, which is \(region.land.size.quarters.map(\.rawValue).joined(separator: ", ")).")
            }
            if let host { try host.found(quarter, name: name) } else { try region.found(quarter, name: name) }
            return time
        case "command":
            let id = try fields.requiredString("city")
            let command = try CityCommand(line: fields.requiredString("command"))
            guard !command.isRegionOnly else { throw FormatError("command: only the region itself tells a city of the others.") }
            guard !command.isScriptOnly else { throw FormatError("command: only a mod's script gives a city that.") }
            guard !command.isOfflineOnly else { throw FormatError("command: '\(command.line)' is only for a city outside a region.") }
            try fields.finish(noun: noun)
            let result = if let host { try host.perform(command, in: id) } else { try region.perform(command, in: id) }
            switch result {
            case .done: return [("taken", .bool(true))]
            case .built(let result) where result.changed: return [("taken", .bool(true)), ("cost", .int(result.cost))]
            case .built(let result): return [("taken", .bool(false)), ("reason", .string("\(result.reason)"))]
            case .refused(let reason): return [("taken", .bool(false)), ("reason", .string("\(reason)"))]
            }
        case "run":
            let steps = try fields.requiredInt("steps", in: 0...Region.maxSteps)
            try fields.finish(noun: noun)
            guard host == nil else { throw FormatError("The clock runs by itself while the region listens. Set its speed instead.") }
            try region.run(steps: steps)
            try region.mark()
            return time
        case "save":
            try fields.finish(noun: noun)
            return [("unsaved", .array(try region.save().map(JSON.string)))]
        case "status":
            try fields.finish(noun: noun)
            return time + [
                ("seed", .int(Int(region.land.seed))), ("definitions", .string(region.definitions.checksum().hex)),
                ("mods", .array(region.definitions.mods.map(mod))), ("cities", .array(region.cities.map(status))),
            ]
        case "invite":
            let host = try listening()
            let address = try fields.requiredString("address")
            let port = try fields.int("port", in: 1...65535) ?? port
            let role = try fields.string("as").map { name throws(FormatError) in try RegionRole.named(name, at: "as") } ?? .mayor
            try fields.finish(noun: noun)
            return [("invite", .string(try host.invite(address: address, port: port, as: role).text))]
        case "players":
            let host = try listening()
            try fields.finish(noun: noun)
            return [("players", .array(host.players.map(player)))]
        case "trust":
            let host = try listening()
            let player = try fields.requiredString("player")
            try fields.finish(noun: noun)
            try host.trust(player)
            return []
        case "remove":
            let host = try listening()
            let player = try fields.requiredString("player")
            try fields.finish(noun: noun)
            try host.remove(player)
            return []
        case "elect":
            let host = try listening()
            let (player, city) = (try fields.requiredString("player"), try fields.requiredString("city"))
            try fields.finish(noun: noun)
            try host.elect(player, mayorOf: city)
            return []
        case "say":
            let host = try listening()
            let text = try fields.requiredString("text")
            try fields.finish(noun: noun)
            try host.announce(text)
            return []
        case "set":
            let host = try listening()
            let speed = try fields.string("speed").map { name throws(FormatError) in try GameSpeed.named(name, at: "speed") }
            let disasters = try fields.string("disasters").map { text throws(FormatError) in try HostBook.disasters(text) }
            let requiresHybrid = try fields.bool("requiresHybrid")
            let agents = try fields.string("agents").map { name throws(FormatError) in try AgentAccess.named(name, at: "agents") }
            try fields.finish(noun: noun)
            if let speed { try host.set(speed: speed) }
            if let disasters { try host.set(disasters: disasters) }
            if let requiresHybrid { try host.set(requiresHybrid: requiresHybrid) }
            if let agents { try host.set(agents: agents) }
            return [
                ("speed", .string("\(host.speed)")), ("disasters", .string(HostBook.text(host.disasters))), ("requiresHybrid", .bool(host.requiresHybrid)),
                ("agents", .string(host.agents.rawValue)),
            ]
        case "stop":
            try fields.finish(noun: noun)
            isDone = true
            return []
        case let other:
            throw FormatError("do: '\(other)' isn't one of found, command, run, save, status, stop, invite, players, trust, remove, elect, say, set.")
        }
    }

    private func listening() throws(FormatError) -> RegionHost {
        guard let host else { throw FormatError("The region doesn't listen. Start it with --listen.") }
        return host
    }

    private func player(_ player: RegionHost.Player) -> JSON {
        .object(
            [("player", .string(player.fingerprint)), ("name", .string(player.name)), ("role", .string(player.role.rawValue)), ("state", .string(player.state.rawValue))]
                + (player.city.map { [("city", .string($0))] } ?? []))
    }

    private var time: [(key: String, value: JSON)] { [("step", .int(region.step)), ("date", .string("\(region.date)"))] }

    private func mod(_ mod: AppliedMod) -> JSON {
        .object([("id", .string(mod.id)), ("name", .string(mod.name))] + (mod.author.map { [("author", .string($0))] } ?? []))
    }

    private func status(_ city: RegionCity) -> JSON {
        .object([
            ("city", .string(city.id)), ("name", .string(city.city.name)), ("population", .int(city.city.census.cityPopulation)),
            ("funds", .int(city.city.treasury.funds)), ("disaster", .bool(city.city.holdsSaving)), ("savedStep", .int(city.savedStep)),
            ("checksum", .string(city.city.checksum().hex)),
        ])
    }
}
