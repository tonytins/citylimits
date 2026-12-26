import CityLimitsCore
import Nightwing

/// A mod's script beside a city. It's told what happens, and answers with orders for whoever runs the
/// city to give it, as they'd give a player's, or the developer console's cheats. It never touches the city, so a replay or another player's
/// copy needs only the commands.
///
/// A script hears of something by having a function for it, such as `on_year` for `year`, which takes one
/// value. In it, `city.order("tax 9")` asks for a command, written as the console takes it, and
/// `city.read("funds")` and `city.tile(10, 12)` give what whoever made it lets it read. What's in the global `memory` is what
/// it remembers. `city.effect("festival", { ... })` sets something of its mod's going, and `city.lift("festival")` ends it.
///
/// It speaks to the mayor with `city.headline("...")`, `city.ask("shoot", { ... })`, whose answer comes to `on_answer`, and
/// `city.window({ ... })`, whose buttons come to `on_press`.
///
/// One that fails is stopped for good, and `failure` says why. Nothing it asked for as it failed is done.
public final class CityScript {
    /// How many orders one answer may have.
    public static let mostOrders = 100
    /// How many lines one answer may print, and how long each may be. The rest is dropped.
    public static let mostLines = 100
    public static let longestLine = 1000
    /// How long a headline may be, as in a mod's files.
    public static let longestHeadline = 120
    /// How much it may remember, in bytes of the text that's saved.
    public static let mostMemory = 64 * 1024
    /// Gives it what it asks for by a name, or throws why there's nothing.
    public typealias Reader = (_ name: String) throws -> ScriptValue
    /// Gives it what's on a tile, or nil off the map.
    public typealias TileReader = (_ x: Int, _ y: Int) -> ScriptValue

    // A script runs between two frames, so it gets less than Nightwing would give it. When it's stopped for
    // taking too long, that's after a quarter of a second at the least.
    private static let limits = Lua.Limits(steps: 100_000, memory: 1 << 20)
    private static let memoryName = "memory"

    private static let partName = "scriptPart"
    // Lua's own, but over the mod's files alone: each is run once, the first time it's asked for, and what it
    // returns is kept.
    private static let require = """
        do
          local find, load, pcall, error, type, gsub = scriptPart, load, pcall, error, type, string.gsub
          local kept, running = {}, {}
          scriptPart = nil
          function require(name)
            if type(name) ~= "string" then error("require needs the name of a file", 2) end
            if kept[name] ~= nil then return kept[name] end
            if running[name] then error("'" .. name .. "' needs itself, by way of what it requires", 2) end
            local text = find(name)
            if not text then error("this mod has no file for '" .. name .. "'", 2) end
            local run, problem = load(text, "=" .. gsub(name, "%.", "/") .. ".lua")
            if not run then error(problem, 0) end
            running[name] = true
            local worked, result = pcall(run, name)
            running[name] = nil
            if not worked then error(result, 0) end
            if result == nil then result = true end
            kept[name] = result
            return result
          end
        end
        """

    // What errors in its other files start with.
    private let partFiles: [String]
    // The id of the mod whose it is, which its effects go by.
    private let mod: String
    /// What errors call it, such as its mod and its file.
    public let name: String
    /// Why it was stopped, starting with its name, or nil while it's running.
    public private(set) var failure: String?
    /// What it remembers, as of the last time it answered without failing.
    public private(set) var memory: ScriptValue
    /// The same as text to save, or nil for nothing.
    public private(set) var savedMemory: String?

    private var lua: Lua?
    // What it has asked for and printed in the answer it's giving. It has no orders while it's being read.
    private var orders: [ScriptOrder]?
    private var lines = 0
    // What it has read in the answer it's giving. The city stands still for that long, so nothing is
    // worked out twice, however often it asks.
    private var known: [String: ScriptValue] = [:]

    /// Reads a script, with the other `parts` it can `require`, by name, and the text of what it remembered the last time, or nil for one that hasn't run in
    /// this city. `onPrint` is given each line it prints.
    public init(
        name: String, mod: String, source: String, parts: [String: String] = [:], savedMemory: String? = nil, read: @escaping Reader = { _ in nil }, tile: @escaping TileReader = { _, _ in nil },
        onPrint: @escaping (String) -> Void = { _ in }
    ) {
        (self.name, self.mod, self.savedMemory, memory) = (name, mod, savedMemory, nil)
        partFiles = parts.keys.map { $0.split(separator: ".").joined(separator: "/") + ".lua" }
        attempt {
            if let savedMemory { memory = try ScriptValue(saved: savedMemory) }
            let lua = try Lua(limits: Self.limits)
            self.lua = lua
            lua.onPrint = { [weak self] line in
                guard let self, self.lines < Self.mostLines else { return }
                self.lines += 1
                onPrint(String(line.prefix(Self.longestLine)))
            }
            try lua.register("city.order") { [weak self] (line: String) in try self?.order(line) }
            try lua.register("city.effect") { [weak self] (id: String, what: ScriptValue) in
                guard let self else { return }
                try self.add(.city(.setEffect(ModEffect(id, of: self.mod, what))))
            }
            try lua.register("city.lift") { [weak self] (id: String) in
                guard let self else { return }
                try self.add(.city(.liftEffect(id, of: self.mod)))
            }
            try lua.register("city.headline") { [weak self] (text: String) in
                guard ModSheet.isLine(text, upTo: Self.longestHeadline) else {
                    throw LuaError.badValue("a headline needs 1 to \(Self.longestHeadline) characters, on one line, with no space around it")
                }
                try self?.add(.headline(text))
            }
            try lua.register("city.ask") { [weak self] (id: String, what: ScriptValue) in
                guard let self else { return }
                let question = ModQuestion(mod: self.mod, id: id, try ModSheet(what, for: "question '\(id)'"))
                if let problem = question.problem { throw LuaError.badValue("question '\(id)': \(problem)") }
                try self.add(.ask(question))
            }
            try lua.register("city.withdraw") { [weak self] (id: String) in try self?.add(.withdraw(id)) }
            try lua.register("city.window") { [weak self] (what: ScriptValue) in
                try self?.add(.window(what == nil ? nil : ModSheet(what, for: "city.window")))
            }
            try lua.register("city.read") { [weak self] (name: String) in try self?.look(up: name, read) ?? nil }
            try lua.register("city.tile") { (x: Int, y: Int) in tile(x, y) }
            try lua.register(Self.partName) { (name: String) in parts[name] }
            try lua.run(Self.require, name: "require")
            try lua.set(Self.memoryName, to: memory)
            try lua.run(source, name: name)
            try remember(lua.value(of: Self.memoryName))
        }
    }

    /// Whether it has a function for something it may be told of.
    func hears(_ event: String) -> Bool { (try? lua?.hasFunction("on_\(event)")) == true }

    /// Tells the script of something, and returns what it orders, in turn.
    /// There's nothing from one that doesn't listen for it, or has been stopped.
    public func tell(_ event: String, _ details: ScriptValue = nil) -> [ScriptOrder] {
        var asked: [ScriptOrder] = []
        attempt {
            let function = "on_\(event)"
            guard let lua, try lua.hasFunction(function) else { return }
            (orders, lines, known) = ([], 0, [:])
            defer { orders = nil }
            try lua.call(function, details)
            try remember(lua.value(of: Self.memoryName))
            asked = orders ?? []
        }
        return asked
    }

    // What it throws, the script can catch.
    private func order(_ line: String) throws {
        switch try ConsoleLine(line) {
        case .run(let months): try add(.run(months))
        case .city(let command) where Self.isAllowed(command): try add(.city(command))
        default: throw LuaError.badValue("a script can't order '\(line)'")
        }
    }

    private func add(_ order: ScriptOrder) throws {
        // A city runs the script again each time it's opened, and would be given these each time.
        guard let orders else { throw LuaError.badValue("a script can only order things in a function that's told of something") }
        guard orders.count < Self.mostOrders else { throw LuaError.badValue("a script can't order more than \(Self.mostOrders) things at once") }
        self.orders?.append(order)
    }

    // What a player could do in a region too, and every cheat. Its effects have functions of their own, so that one
    // mod can't give another's.
    private static func isAllowed(_ command: CityCommand) -> Bool { command.isCheat || !command.isHostOnly && !command.isOfflineOnly }

    /// Stops it for something it did that it can't see itself.
    func stop(_ reason: String) { fail("\(name): \(reason)") }

    private func look(up name: String, _ read: Reader) throws -> ScriptValue {
        if let value = known[name] { return value }
        let value = try read(name)
        known[name] = value
        return value
    }

    private func remember(_ value: ScriptValue) throws {
        guard value != memory else { return }
        let saved = try value.saved
        guard saved?.utf8.count ?? 0 <= Self.mostMemory else {
            throw LuaError.badValue("its memory is more than \(Self.mostMemory / 1024) KB")
        }
        (memory, savedMemory) = (value, saved)
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch {
            var reason = "\(error)"
            // Nightwing has no words for one that's stopped as it asks for a lot of memory at once.
            if reason.isEmpty { reason = "too many steps" }
            // One in another file starts with that file's name.
            let isPlaced = reason.hasPrefix(name) || partFiles.contains { reason.hasPrefix($0 + ":") }
            fail(isPlaced ? reason : "\(name): \(reason)")
        }
    }

    private func fail(_ reason: String) { (failure, lua) = (reason, nil) }
}
