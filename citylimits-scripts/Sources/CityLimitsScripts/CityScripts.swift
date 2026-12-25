import CityLimitsCore

/// The scripts of the mods a city runs on, for whoever runs its clock. After a step that turns the month
/// or the year, each is told in the order the mods apply, and what it orders is done before the next one
/// is told. What they remember is kept in the city.
///
/// The city's `onStep` is this one's for as long as it's here.
public final class CityScripts {
    /// Why each script that was stopped was, by its mod's id.
    public private(set) var failures: [String: String] = [:]

    private let city: CitySimulation
    private let scripts: [(mod: ModScript, script: CityScript)]
    private let onLog: (String) -> Void
    private let onStop: (ModScript, String) -> Void

    /// Reads the scripts of the mods the city runs on, and leaves the others. `onLog` is given what's only
    /// for a log, and `onStop` each script that's stopped, with why.
    public init(
        of city: CitySimulation, _ scripts: [ModScript], onLog: @escaping (String) -> Void = { _ in }, onStop: @escaping (ModScript, String) -> Void
    ) {
        let mods = Set(city.definitions.mods.map(\.id))
        (self.city, self.onLog, self.onStop) = (city, onLog, onStop)
        self.scripts = scripts.filter { mods.contains($0.mod) }.map { mod in
            (mod, CityScript(
                name: ModScript.file, source: mod.source, savedMemory: city.scriptMemories[mod.mod],
                read: { [unowned city] name in try city.reading(name) }, onPrint: { onLog("\(mod.name)'s script: \($0)") }))
        }
        for (mod, script) in self.scripts { noteFailure(of: script, mod) }
        if !self.scripts.isEmpty { city.onStep = { [weak self] in self?.hearStep() } }
    }

    private func hearStep() {
        guard city.hasTurnedMonth else { return }
        let date: ScriptValue = ["year": .integer(city.date.year), "month": .integer(city.date.month)]
        if city.hasTurnedYear { tell("year", date) }
        tell("month", date)
    }

    private func tell(_ event: String, _ details: ScriptValue) {
        for (mod, script) in scripts where script.failure == nil {
            let commands = script.tell(event, details)
            noteFailure(of: script, mod)
            if script.failure == nil, script.savedMemory != city.scriptMemories[mod.mod] { city.remember(script.savedMemory, forScriptOf: mod.mod) }
            for command in commands {
                let reason: String
                switch city.perform(command) {
                case .done: continue
                case .built(let result) where result.changed: continue
                case .built(let result): reason = "\(result.reason)"
                case .refused(let refusal): reason = "\(refusal)"
                }
                onLog("\(mod.name)'s script ordered '\(command.line)', which was refused: \(reason)")
            }
        }
    }

    private func noteFailure(of script: CityScript, _ mod: ModScript) {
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
