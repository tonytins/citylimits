import CityLimitsCore

/// The scripts of the mods a city runs on, for whoever runs its clock. Each thing that happens is told to
/// each script in the order the mods apply, and what one orders is done before the next is told. What
/// they remember is kept in the city.
///
/// They're told after the step it happened in. What happens between steps, by a player's hand, waits for
/// `catchUp`, or for the next step.
///
/// The city's `onStep` is this one's for as long as it's here. It listens to `onEvent` along with whoever
/// did when it was made, so set that first.
public final class CityScripts {
    /// How many things in a row the scripts' own orders may bring about. A script that goes past it, such
    /// as one that answers each disaster with another, is stopped.
    public static let mostCaused = 100

    /// Why each script that was stopped was, by its mod's id.
    public private(set) var failures: [String: String] = [:]

    private let city: CitySimulation
    private let scripts: [(mod: ModScript, script: CityScript)]
    private let onLog: (String) -> Void
    private let onStop: (ModScript, String) -> Void
    private let onRun: (Int) -> String?

    private var waiting: [ScriptEvent] = []
    // Where the disaster struck that the next message reports.
    private var struck: (message: CityMessage, x: Int, y: Int)?
    private var isTelling = false
    // The script whose order is being carried out.
    private var ordering: Int?
    private var caused = 0

    /// Reads the scripts of the mods the city runs on, and leaves the others. `onLog` is given what they
    /// print and what they're refused, and `onStop` each script that's stopped, with why. `onRun` is given
    /// how many months a script would run the city on by, and says why not, or nil when it will.
    public init(
        of city: CitySimulation, _ scripts: [ModScript], onLog: @escaping (String) -> Void = { _ in }, onRun: @escaping (Int) -> String? = { _ in "notHere" },
        onStop: @escaping (ModScript, String) -> Void
    ) {
        let mods = Set(city.definitions.mods.map(\.id))
        (self.city, self.onLog, self.onRun, self.onStop) = (city, onLog, onRun, onStop)
        self.scripts = scripts.filter { mods.contains($0.mod) }.map { mod in
            (mod, CityScript(
                name: ModScript.file, source: mod.source, savedMemory: city.scriptMemories[mod.mod],
                read: { [unowned city] name in try city.reading(name) }, onPrint: { onLog("\(mod.name)'s script: \($0)") }))
        }
        for index in self.scripts.indices { noteFailure(of: index) }
        guard !self.scripts.isEmpty else { return }
        city.onStep = { [weak self] in self?.hearStep() }
        let watcher = city.onEvent
        city.onEvent = { [weak self] event in
            watcher?(event)
            self?.hear(event)
        }
    }

    /// Tells the scripts what has happened since they were last told. Call it after a player's commands, so
    /// that a paused city's scripts answer too and nothing they've yet to hear is missing from a save.
    public func catchUp() {
        guard !isTelling else { return }
        isTelling = true
        defer { isTelling = false }
        caused = 0
        // What their orders bring about joins the end, until `mostCaused`.
        while !waiting.isEmpty { tell(waiting.removeFirst()) }
    }

    private func hearStep() {
        if city.hasTurnedMonth {
            let date: ScriptValue = ["year": .integer(city.date.year), "month": .integer(city.date.month)]
            waiting.insert(ScriptEvent("month", date), at: 0)
            if city.hasTurnedYear { waiting.insert(ScriptEvent("year", date), at: 0) }
        }
        catchUp()
    }

    private func hear(_ event: CityEvent) {
        switch event {
        case .struck(let message, let x, let y): struck = (message, x, y)
        case .message(let message):
            let place = struck?.message == message ? struck.map { (x: $0.x, y: $0.y) } : nil
            struck = nil
            if message.isDisaster { wait(ScriptEvent(message, at: place)) }
        default:
            if let event = ScriptEvent(event, in: city) { wait(event) }
        }
    }

    private func wait(_ event: ScriptEvent) {
        waiting.append(event)
        guard let ordering else { return }
        caused += 1
        guard caused > Self.mostCaused else { return }
        scripts[ordering].script.stop("its orders led to more than \(Self.mostCaused) things in a row")
        noteFailure(of: ordering)
        // The next script that orders something may have had no part in it.
        caused = 0
    }

    private func tell(_ event: ScriptEvent) {
        for index in scripts.indices {
            let refused = carryOut(answer(of: index, to: event), of: index)
            // What's refused as it answers these is only logged, or it could go on forever.
            for refusal in refused { _ = carryOut(answer(of: index, to: refusal), of: index) }
        }
    }

    private func answer(of index: Int, to event: ScriptEvent) -> [ConsoleLine] {
        let (mod, script) = scripts[index]
        guard script.failure == nil else { return [] }
        let orders = script.tell(event.name, event.details)
        noteFailure(of: index)
        if script.failure == nil, script.savedMemory != city.scriptMemories[mod.mod] { city.remember(script.savedMemory, forScriptOf: mod.mod) }
        return orders
    }

    // Gives back what to tell the script of the orders that were refused.
    private func carryOut(_ orders: [ConsoleLine], of index: Int) -> [ScriptEvent] {
        ordering = index
        defer { ordering = nil }
        var refused: [ScriptEvent] = []
        for order in orders where scripts[index].script.failure == nil {
            guard let (line, reason) = refusal(of: order) else { continue }
            onLog("\(scripts[index].mod.name)'s script ordered '\(line)', which was refused: \(reason)")
            refused.append(ScriptEvent("refused", ["order": .string(line), "reason": .string(reason)]))
        }
        return refused
    }

    // Does it, or says why it wasn't done, by the names the console and the server's lines give.
    private func refusal(of order: ConsoleLine) -> (line: String, reason: String)? {
        switch order {
        case .run(let months): return onRun(months).map { ("run \(months)", $0) }
        case .city(let command):
            switch city.perform(command) {
            case .done: return nil
            case .built(let result): return result.changed ? nil : (command.line, "\(result.reason)")
            case .refused(let reason): return (command.line, "\(reason)")
            }
        // `CityScript` takes no other.
        default: return nil
        }
    }

    private func noteFailure(of index: Int) {
        let (mod, script) = scripts[index]
        guard let failure = script.failure, failures[mod.mod] == nil else { return }
        failures[mod.mod] = failure
        onStop(mod, failure)
    }
}

extension CitySimulation {
    /// How the city stands on something, by the name petitions and the news have for it.
    fileprivate func reading(_ name: String) throws(FormatError) -> ScriptValue {
        guard let condition = CityCondition(rawValue: name) else { throw FormatError("there's no '\(name)' to read") }
        guard condition.isKnown(to: definitions) else { throw FormatError("'\(name)' isn't about a public service there is") }
        let standing = standing(on: condition)
        return condition.isYesOrNo ? .boolean(standing != 0) : .integer(standing)
    }
}
