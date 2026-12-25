import CityLimitsCore
import Nightwing

/// A mod's script beside a city. It's told what happens, and answers with commands for whoever runs the
/// city to give it, as they'd give a player's. It never touches the city, so a replay or another player's
/// copy needs only the commands.
///
/// A script hears of something by having a function for it, such as `on_year` for `year`, which takes one
/// value. In it, `city.order("tax 9")` asks for a command, written as a log or a server takes it. What's
/// in the global `memory` is what it remembers.
///
/// One that fails is stopped for good, and `failure` says why. Nothing it asked for as it failed is done.
public final class CityScript {
    /// How many commands one answer may have.
    public static let mostOrders = 100
    /// How many lines one answer may print, and how long each may be. The rest is dropped.
    public static let mostLines = 100
    public static let longestLine = 1000

    // A script runs between two frames, so it gets less than Nightwing would give it. When it's stopped for
    // taking too long, that's after a quarter of a second at the least.
    private static let limits = Lua.Limits(steps: 100_000, memory: 1 << 20)
    private static let memoryName = "memory"

    /// What errors call it, such as its mod and its file.
    public let name: String
    /// Why it was stopped, starting with its name, or nil while it's running.
    public private(set) var failure: String?
    /// What it remembers, as of the last time it answered without failing.
    public private(set) var memory: ScriptValue

    private var lua: Lua?
    // What it has asked for and printed in the answer it's giving. It has no orders while it's being read.
    private var orders: [CityCommand]?
    private var lines = 0

    /// Reads a script, with what it remembered the last time, or nil for one that hasn't run in this city.
    /// `onPrint` is given each line it prints.
    public init(name: String, source: String, memory: ScriptValue = nil, onPrint: @escaping (String) -> Void = { _ in }) {
        (self.name, self.memory) = (name, memory)
        attempt {
            let lua = try Lua(limits: Self.limits)
            self.lua = lua
            lua.onPrint = { [weak self] line in
                guard let self, self.lines < Self.mostLines else { return }
                self.lines += 1
                onPrint(String(line.prefix(Self.longestLine)))
            }
            try lua.register("city.order") { [weak self] (line: String) in try self?.order(line) }
            try lua.set(Self.memoryName, to: memory)
            try lua.run(source, name: name)
            self.memory = try lua.value(of: Self.memoryName)
        }
    }

    /// Tells the script of something, and returns the commands it asks for, in order. There are none from one
    /// that doesn't listen for it, or has been stopped.
    public func tell(_ event: String, _ details: ScriptValue = nil) -> [CityCommand] {
        var asked: [CityCommand] = []
        attempt {
            let function = "on_\(event)"
            guard let lua, try lua.hasFunction(function) else { return }
            (orders, lines) = ([], 0)
            defer { orders = nil }
            try lua.call(function, details)
            memory = try lua.value(of: Self.memoryName)
            asked = orders ?? []
        }
        return asked
    }

    // What it throws, the script can catch.
    private func order(_ line: String) throws {
        // A city runs the script again each time it's opened, and would be given these each time.
        guard let orders else { throw LuaError.badValue("city.order only works in a function that's told of something") }
        guard orders.count < Self.mostOrders else { throw LuaError.badValue("a script can't order more than \(Self.mostOrders) things at once") }
        let command = try CityCommand(line: line)
        guard !command.isHostOnly, !command.isOfflineOnly else { throw LuaError.badValue("a script can't order '\(line)'") }
        self.orders?.append(command)
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch {
            var reason = "\(error)"
            // Nightwing has no words for one that's stopped as it asks for a lot of memory at once.
            if reason.isEmpty { reason = "too many steps" }
            failure = reason.hasPrefix(name) ? reason : "\(name): \(reason)"
            lua = nil
        }
    }
}
