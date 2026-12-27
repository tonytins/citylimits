import CityLimitsCore

/// The scripts of the mods a city runs on, for whoever runs its clock. Each thing that happens is told to
/// each script in the order the mods apply, and what one orders is done before the next is told. What
/// they remember is kept in the city.
///
/// They're told after the step it happened in. What happens between steps, by a player's hand, waits for
/// `catchUp`, or for the next step. So does the city opening, which is the first thing they're told.
///
/// The city's `onStep` is this one's for as long as it's here. It listens to `onEvent` along with whoever
/// did when it was made, so set that first.
public final class CityScripts {
    /// How many things in a row the scripts' own orders may bring about. A script that goes past it, such
    /// as one that answers each disaster with another, is stopped.
    public static let mostCaused = 100

    /// What comes of the scripts, for whoever runs the city to log and show. The city has done it already.
    public enum News {
        /// Something one printed, or an order of its that was refused, as a line that names the mod.
        case said(String)
        /// One was stopped, for this reason.
        case stopped(AppliedMod, String)
        /// The city took an order of a script's.
        case ordered(AppliedMod, CityCommand)
        /// What a script remembers from now on, or nil for nothing.
        case remembers(AppliedMod, String?)
        /// One has a headline for the ticker.
        case headline(AppliedMod, String)
        /// One has asked the mayor something, or changed what it asked.
        case asked(AppliedMod, ModQuestion)
        /// A mod's window shows this from now on, or is gone, for nil.
        case window(AppliedMod, ModSheet?)
        /// They've all had their say, for now.
        case answered
    }

    /// Why each script that was stopped was, by its mod's id.
    public private(set) var failures: [String: String] = [:]

    /// What each mod's window shows, by the mod's id. It isn't saved, so a script shows it again as its city opens.
    public private(set) var windows: [String: ModSheet] = [:]

    private let city: CitySimulation
    private let scripts: [(mod: AppliedMod, script: CityScript)]
    private let onNews: (News) -> Void
    private let onRun: (Int) -> String?
    private let canAsk: Bool

    private var waiting: [ScriptEvent] = []
    // Where the disaster struck that the next message reports.
    private var struck: (message: CityMessage, x: Int, y: Int)?
    // The mods with something going in the city and no script now to end it, until `catchUp` does.
    private var abandoned: [AppliedMod] = []
    private var isTelling = false
    // The script whose order is being carried out.
    private var ordering: Int?
    private var caused = 0
    // How many people the city had at the last step, to tell when it grows past a milestone.
    private var people: Int

    /// Reads the scripts of the mods the city runs on. `onRun` is given how many months a script would run
    /// the city on by, and says why not, or nil when it will. Left out, it's refused, as in a region, whose
    /// clock is everyone's. So are questions unless they `canAsk`, as nobody may be there to answer.
    public convenience init(
        of city: CitySimulation, canAsk: Bool = false, onRun: @escaping (Int) -> String? = { _ in "notHere" }, onNews: @escaping (News) -> Void
    ) {
        self.init(of: city, city.definitions.mods, canAsk: canAsk, onRun: onRun, onNews: onNews)
    }

    init(
        of city: CitySimulation, _ mods: [AppliedMod], canAsk: Bool = false, onRun: @escaping (Int) -> String? = { _ in "notHere" }, onNews: @escaping (News) -> Void
    ) {
        (self.city, self.canAsk, self.onRun, self.onNews, people) = (city, canAsk, onRun, onNews, city.census.cityPopulation)
        scripts = mods.compactMap { mod in
            mod.script.map { source in
                (mod, CityScript(
                    name: SpecFolders.script, mod: mod.id, source: source, parts: mod.scriptParts, savedMemory: city.scriptMemories[mod.id],
                    read: { [unowned city] name in try city.reading(name, by: mod.id) }, tile: { [unowned city] x, y in city.tile(x, y) },
                    onPrint: { onNews(.said("\(mod.name)'s script: \($0)")) }))
            }
        }
        for index in self.scripts.indices { noteFailure(of: index) }
        abandoned = mods.filter { mod in mod.script == nil && city.modEffects.contains { $0.mod == mod.id } }
        guard !self.scripts.isEmpty else { return }
        city.onStep = { [weak self] in self?.hearStep() }
        let watcher = city.onEvent
        city.onEvent = { [weak self] event in
            watcher?(event)
            self?.hear(event)
        }
        if scripts.contains(where: { $0.script.hears("open") }) { waiting.append(ScriptEvent("open", date)) }
    }

    private var date: ScriptValue { ["year": .integer(city.date.year), "month": .integer(city.date.month)] }

    /// Tells the scripts what has happened since they were last told. Call it after a player's commands, so
    /// that a paused city's scripts answer too and nothing they've yet to hear is missing from a save.
    public func catchUp() {
        guard !isTelling, !waiting.isEmpty || !abandoned.isEmpty else { return }
        isTelling = true
        defer { isTelling = false }
        caused = 0
        liftAbandoned()
        // What their orders bring about joins the end, until `mostCaused`.
        while !waiting.isEmpty { tell(waiting.removeFirst()) }
        for (mod, script) in scripts where script.savedMemory != city.scriptMemories[mod.id] {
            city.remember(script.savedMemory, forScriptOf: mod.id)
            onNews(.remembers(mod, script.savedMemory))
        }
        onNews(.answered)
    }

    // MARK: The mayor's side

    /// The questions that wait for an answer. One whose script isn't running is left out, as nobody would hear the
    /// answer, and is back once the script is.
    public var questions: [ModQuestion] {
        guard canAsk, !city.modQuestions.isEmpty else { return [] }
        let running = Set(scripts.filter { $0.script.failure == nil }.map(\.mod.id))
        return city.modQuestions.filter { running.contains($0.mod) }
    }

    /// Answers a question with one of its buttons, and tells the script. False when the question is gone, or has
    /// no such answer to pick.
    public func answer(_ id: String, of mod: String, with button: String) -> Bool {
        guard let question = questions.first(where: { $0.mod == mod && $0.id == id }), question.sheet.canPress(button) else { return false }
        city.withdrawQuestion(id, of: mod)
        waiting.append(.answer(button, to: question))
        catchUp()
        return true
    }

    /// Presses a button in a mod's window, and tells the script. False when there's no such button to press.
    public func press(_ button: String, of mod: String) -> Bool {
        guard windows[mod]?.canPress(button) == true else { return false }
        waiting.append(.press(button, of: mod))
        catchUp()
        return true
    }

    // MARK: Telling them

    // Whoever switched a mod's scripts off, or took its script away, would have its effects for good.
    private func liftAbandoned() {
        for mod in abandoned {
            for effect in city.modEffects where effect.mod == mod.id {
                let lift = CityCommand.liftEffect(effect.id, of: mod.id)
                if city.perform(lift).wasTaken { onNews(.ordered(mod, lift)) }
            }
        }
        abandoned = []
    }

    private func hearStep() {
        if city.hasTurnedMonth { waiting.insert(contentsOf: monthsNews, at: waiting.first?.name == "open" ? 1 : 0) }
        people = city.census.cityPopulation
        catchUp()
    }

    // What a new month brings, before what else happened in its step, such as its petitions.
    private var monthsNews: [ScriptEvent] {
        var news = [ScriptEvent("month", date)]
        if city.hasTurnedYear { news.insert(ScriptEvent("year", date), at: 0) }
        let now = city.census.cityPopulation
        if let passed = Headlines.populationMilestones.last(where: { people < $0 && $0 <= now }) { news.append(ScriptEvent("milestone", ["people": .integer(passed)])) }
        if city.isBlackedOut {
            news.append(ScriptEvent("blackout", ["unpowered": .integer(city.power.unpoweredBuildings), "powered": .integer(city.power.poweredBuildings)]))
        }
        return news
    }

    private func hear(_ event: CityEvent) {
        switch event {
        case .struck(let message, let x, let y): struck = (message, x, y)
        case .message(let message):
            let place = struck?.message == message ? struck.map { (x: $0.x, y: $0.y) } : nil
            struck = nil
            if message.isDisaster { wait(ScriptEvent(message, at: place)) }
        case .unlocked(let names):
            for name in names { wait(ScriptEvent(unlocked: name, in: city)) }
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
        for index in scripts.indices where event.mod == nil || event.mod == scripts[index].mod.id {
            let refused = carryOut(answer(of: index, to: event), of: index)
            // What's refused as it answers these is only logged, or it could go on forever.
            for refusal in refused { _ = carryOut(answer(of: index, to: refusal), of: index) }
        }
    }

    private func answer(of index: Int, to event: ScriptEvent) -> [ScriptOrder] {
        let script = scripts[index].script
        guard script.failure == nil else { return [] }
        let orders = script.tell(event.name, event.details)
        noteFailure(of: index)
        return orders
    }

    // Gives back what to tell the script of the orders that were refused.
    private func carryOut(_ orders: [ScriptOrder], of index: Int) -> [ScriptEvent] {
        ordering = index
        defer { ordering = nil }
        let mod = scripts[index].mod
        var refused: [ScriptEvent] = []
        for order in orders where scripts[index].script.failure == nil {
            guard let (line, reason) = refusal(of: order, by: mod) else { continue }
            onNews(.said("\(mod.name)'s script ordered '\(line)', which was refused: \(reason)"))
            refused.append(ScriptEvent("refused", ["order": .string(line), "reason": .string(reason)]))
        }
        return refused
    }

    // Does it, or says why it wasn't done, by the names the console and the server's lines give.
    private func refusal(of order: ScriptOrder, by mod: AppliedMod) -> (line: String, reason: String)? {
        switch order {
        case .run(let months): return onRun(months).map { ("run \(months)", $0) }
        case .city(let command):
            let result = city.perform(command)
            if result.wasTaken { onNews(.ordered(mod, command)) }
            switch result {
            case .done: return nil
            case .built(let built): return built.changed ? nil : (command.line, "\(built.reason)")
            case .refused(let reason): return (command.line, "\(reason)")
            }
        case .headline(let text):
            onNews(.headline(mod, text))
            return nil
        case .ask(let question):
            guard canAsk else { return ("ask \(question.id)", "notHere") }
            guard isSomeone(question.sheet.from) else { return ("ask \(question.id)", "nobodyThere") }
            let isNew = !city.modQuestions.contains(question)
            guard city.ask(question) else { return ("ask \(question.id)", "tooManyQuestions") }
            if isNew { onNews(.asked(mod, question)) }
            return nil
        case .withdraw(let id):
            return city.withdrawQuestion(id, of: mod.id) ? nil : ("withdraw \(id)", "noQuestion")
        case .window(let sheet):
            guard isSomeone(sheet?.from) else { return ("window", "nobodyThere") }
            show(sheet, of: mod)
            return nil
        }
    }

    // Whether who a sheet is from is in the city's definitions. One from nobody is fine.
    private func isSomeone(_ id: String?) -> Bool { id.map(city.definitions.hasSomeone) ?? true }

    private func show(_ sheet: ModSheet?, of mod: AppliedMod) {
        guard windows[mod.id] != sheet else { return }
        windows[mod.id] = sheet
        onNews(.window(mod, sheet))
    }

    private func noteFailure(of index: Int) {
        let (mod, script) = scripts[index]
        guard let failure = script.failure, failures[mod.id] == nil else { return }
        failures[mod.id] = failure
        onNews(.stopped(mod, failure))
        // Its buttons would do nothing.
        show(nil, of: mod)
    }
}
