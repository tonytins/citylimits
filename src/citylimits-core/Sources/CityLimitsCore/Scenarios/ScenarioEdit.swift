import Foundation

/// Writes scenarios as the XML `ScenarioLoader` reads, so a scenario written reads back the same.
public enum ScenarioWriter {
    /// The scenario as a `<scenario>` element. `citySaved` leaves out the seed, map, money, and
    /// start, for one whose city goes in a `.scn` with it, as a scenario that already starts from
    /// a saved city does.
    static func tag(_ scenario: Scenario, citySaved: Bool = false) throws(FormatError) -> XMLTag {
        var root = XMLTag("scenario", [("name", scenario.name)])
        var children: [XMLTag] = []
        func set(_ name: String, _ value: String) { root.attributes.append(XMLTag.Attribute(name: name, value: value)) }

        if let description = scenario.description, !description.isEmpty { children.append(XMLTag("description", text: description)) }
        if !citySaved, scenario.cityFile == nil {
            set("seed", "\(scenario.seed)")
            set("funds", "\(scenario.funds)")
            set("start", "\(scenario.startYear)")
            children.append(XMLTag("map", [("width", "\(scenario.mapWidth)"), ("height", "\(scenario.mapHeight)")]))
        }
        let ends = try date(scenario, scenario.ticks, at: "ends")
        guard ends.week == 1 else { throw FormatError("ends: tick \(scenario.ticks) isn't the start of a month, so it can't be written as one.") }
        set("ends", month(ends))
        if scenario.disasters { set("disasters", "true") }
        if let definitions = scenario.definitionsTag { children.append(definitions) }

        func list(_ name: String, _ entries: [XMLTag]) { if !entries.isEmpty { children.append(XMLTag(name, children: entries)) } }
        list("events", try scenario.events.map { event throws(FormatError) in
            let when = try dated(scenario, event.tick, at: "events[\(event.index)]")
            var strikes: [XMLTag] = []
            if let weeks = event.repeatWeeks, let times = event.repeatTimes { strikes = [XMLTag("repeat", [("weeks", "\(weeks)"), ("times", "\(times)")])] }
            return XMLTag("disaster", when + [("kind", event.disaster.fileName)], children: strikes)
        })
        list("goals", scenario.goals.map { goal in
            XMLTag("goal", [
                ("measure", goal.measure.fileName), ("atLeast", goal.atLeast.map { "\($0)" }), ("atMost", goal.atMost.map { "\($0)" }),
            ], text: GoalDetails(of: goal).text ?? "")
        })
        list("actions", try scenario.actions.map { action throws(FormatError) in
            let when = try dated(scenario, action.tick, at: "actions[\(action.index)]")
            let moves = action.toX != action.fromX || action.toY != action.fromY
            return XMLTag("stroke", when + [
                ("tool", action.tool.fileName), ("zoneType", action.tool.laysZones ? action.type : nil),
                ("building", action.tool.namesBuilding ? action.type : nil),
                ("expect", action.expectStatus.map { $0.fileName + (action.expectReason.map { ":" + $0.fileName } ?? "") }),
            ], children: [point("from", action.fromX, action.fromY)] + (moves ? [point("to", action.toX, action.toY)] : []))
        })
        list("checks", try scenario.checks.map { check throws(FormatError) in
            let when = try dated(scenario, check.tick, at: "checks[\(check.index)]")
            let amounts: [(String, String?)] = [
                ("equals", check.equals.map { "\($0)" }), ("atLeast", check.atLeast.map { "\($0)" }), ("atMost", check.atMost.map { "\($0)" }),
            ]
            switch check.subject {
            case .tile(let x, let y):
                return XMLTag("tile", when + [
                    ("kind", check.kind?.fileName), ("use", check.use?.fileName), ("zoneType", check.zoneType), ("building", check.building),
                    ("development", check.development.map { "\($0)" }), ("developmentAtLeast", check.developmentAtLeast.map { "\($0)" }),
                    ("developmentAtMost", check.developmentAtMost.map { "\($0)" }), ("served", check.served.map { "\($0)" }),
                    ("powered", check.powered.map { "\($0)" }),
                ], children: [point("where", x, y)])
            case .count(let subject): return XMLTag("count", when + [("of", subject.fileName)] + amounts)
            case .funds: return XMLTag("funds", when + amounts)
            }
        })
        root.attributes = XMLTag("", SchemaLinks.attributes(for: "scenario")).attributes + root.attributes
        root.children = children
        return root
    }

    public static func text(_ scenario: Scenario, citySaved: Bool = false) throws(FormatError) -> String {
        try tag(scenario, citySaved: citySaved).document()
    }

    static func month(_ date: ScenarioDate) -> String {
        let year = String(date.year)
        return String(repeating: "0", count: max(0, 4 - year.count)) + year + (date.month < 10 ? "-0\(date.month)" : "-\(date.month)")
    }

    private static func point(_ name: String, _ x: Int, _ y: Int) -> XMLTag { XMLTag(name, [("x", "\(x)"), ("y", "\(y)")]) }

    // A time as the file names it: a month, and its week when that isn't the first. A time between
    // the calendar's weeks can't be written as a date.
    private static func date(_ scenario: Scenario, _ tick: Int, at: String) throws(FormatError) -> ScenarioDate {
        guard scenario.startStep + tick >= 0 else { throw FormatError("\(at): is before \(CityCalendar.startYear), when the calendar starts.") }
        let date = scenario.date(at: tick)
        guard date.step - scenario.startStep == tick else {
            throw FormatError("\(at): tick \(tick) falls between the calendar's weeks, so it can't be written as a date.")
        }
        return date
    }

    private static func dated(_ scenario: Scenario, _ tick: Int, at: String) throws(FormatError) -> [(String, String?)] {
        let date = try date(scenario, tick, at: at)
        return [("at", month(date)), ("week", date.week == 1 ? nil : "\(date.week)")]
    }
}

/// A goal as the editor shows it: words of its own, or nil to word it from its measure.
public struct GoalDetails: Hashable, Sendable {
    public var measure: GoalMeasure
    public var atLeast: Int?
    public var atMost: Int?
    public var text: String?

    public init(measure: GoalMeasure, atLeast: Int? = nil, atMost: Int? = nil, text: String? = nil) {
        (self.measure, self.atLeast, self.atMost, self.text) = (measure, atLeast, atMost, text)
    }

    /// A goal's details; words that are the ones the loader would give it count as none.
    public init(of goal: ScenarioGoal) {
        let worded = ScenarioGoal.text(goal.measure, atLeast: goal.atLeast, atMost: goal.atMost)
        self.init(measure: goal.measure, atLeast: goal.atLeast, atMost: goal.atMost, text: goal.text == worded ? nil : goal.text)
    }
}

/// A disaster as the editor shows it: its date, and maybe how often it strikes again.
public struct EventDetails: Hashable, Sendable {
    public var at: ScenarioDate
    public var disaster: Disaster
    public var repeatWeeks: Int?
    public var repeatTimes: Int?

    public init(at: ScenarioDate, disaster: Disaster, repeatWeeks: Int? = nil, repeatTimes: Int? = nil) {
        (self.at, self.disaster, self.repeatWeeks, self.repeatTimes) = (at, disaster, repeatWeeks, repeatTimes)
    }
}

/// What the editor's details window changes: a scenario's name, briefing, dates, money, goals, and
/// disasters. Its strokes and checks, which the editor doesn't show, stay as they are.
public struct ScenarioDetails: Hashable, Sendable {
    public var name: String
    public var description: String?
    public var startYear: Int
    /// The month the goals are judged in.
    public var ends: ScenarioDate
    public var funds: Int
    public var goals: [GoalDetails]
    public var events: [EventDetails]

    public init(
        name: String, description: String?, startYear: Int, ends: ScenarioDate, funds: Int, goals: [GoalDetails], events: [EventDetails]
    ) {
        (self.name, self.description, self.startYear, self.ends, self.funds) = (name, description, startYear, ends, funds)
        (self.goals, self.events) = (goals, events)
    }

    public init(of scenario: Scenario) {
        self.init(
            name: scenario.name, description: scenario.description,
            startYear: scenario.cityFile == nil ? scenario.startYear : scenario.date(at: 0).year,
            ends: scenario.date(at: scenario.ticks), funds: scenario.funds,
            goals: scenario.goals.map(GoalDetails.init(of:)),
            events: scenario.events.map { EventDetails(at: scenario.date(at: $0.tick), disaster: $0.disaster, repeatWeeks: $0.repeatWeeks, repeatTimes: $0.repeatTimes) })
    }
}

/// A scenario being edited, with its city: what it was read or last saved as, to tell whether it
/// has changed; the city before a test began, to put it back; and where it's saved, as a `.scn`
/// in the player's scenarios folder.
public final class ScenarioEdit {
    public static let newFunds = 20_000
    public static let newYears = 10

    public private(set) var scenario: Scenario
    /// The scenario's file, where it was read from or will be saved to.
    public private(set) var file: URL
    public let saveFolder: URL

    // A new scenario's land as it was shaped, which its city starts on until it's saved with one.
    private var land: TileMap?
    // The city as it was when the test began, nil while it isn't tested.
    private var checkpoint: CitySnapshot?
    // The scenario and its city as last read or saved; nil for a new scenario not saved yet, or
    // a city not yet opened.
    private var savedScenario: String?
    private var savedCity: CitySnapshot?
    /// What to tell the player about the city last opened, as Load Game does.
    public private(set) var notes: [String] = []

    public var isTesting: Bool { checkpoint != nil }

    public init(scenario: Scenario, file: URL, saveFolder: URL) {
        self.scenario = scenario
        self.file = file
        self.saveFolder = saveFolder
        savedScenario = try? ScenarioWriter.text(scenario)
    }

    /// Opens a scenario file to edit.
    public static func open(_ file: URL, saveFolder: URL) throws(FormatError) -> ScenarioEdit {
        ScenarioEdit(scenario: try ScenarioLoader.load(file), file: file, saveFolder: saveFolder)
    }

    /// A new scenario, from a seed and the land shaped from it, if any, starting in 1900 with the
    /// usual money and running ten years.
    public static func new(name: String, seed: Int32, land: TileMap? = nil, saveFolder: URL) throws(FormatError) -> ScenarioEdit {
        var made = Scenario(
            name: name, description: nil, seed: seed, mapWidth: TileMap.defaultWidth, mapHeight: TileMap.defaultHeight, funds: newFunds,
            ticks: newYears * CityCalendar.stepsPerYear)
        made.startStep = (made.startYear - CityCalendar.startYear) * CityCalendar.stepsPerYear
        // Checked as a file would be.
        let scenario = try ScenarioLoader.read(ScenarioWriter.tag(made), folder: saveFolder)
        let file = saveFolder.appendingPathComponent(try fileName(scenario.name, ScenarioLoader.challengeExtension))
        let edit = ScenarioEdit(scenario: scenario, file: file, saveFolder: saveFolder)
        edit.savedScenario = nil
        edit.land = land?.ground()
        return edit
    }

    /// The scenario's city as it starts, built on for free. A saved city's start and money,
    /// changed since it was saved, are put on it, as they will be when it's saved again.
    public func openCity() throws(FormatError) -> CitySimulation {
        checkpoint = nil
        let opened = try ScenarioRunner.open(scenario, land: land)
        let city = opened.city
        notes = opened.notes
        city.builder.buildsForFree = true
        if scenario.cityFile != nil, city.isAtFounding {
            if city.foundedYear != scenario.startYear { city.moveFounding(to: scenario.startYear) }
            city.treasury.restore(scenario.funds)
        }
        // The first city opened is the one the scenario was read with; a new scenario's has never
        // been saved.
        if savedScenario != nil, savedCity == nil { savedCity = CitySnapshot(of: city) }
        return city
    }

    public func hasChanges(_ city: CitySimulation) -> Bool {
        guard let savedScenario, let savedCity else { return true }
        return (try? ScenarioWriter.text(scenario)) != savedScenario
            || CitySnapshot(of: city) != savedCity
    }

    /// Whether the scenario's start and money can move: always from a seed, and from a saved
    /// city only while the city hasn't run.
    public func canMoveStart(_ city: CitySimulation) -> Bool { scenario.cityFile == nil || city.isAtFounding }

    /// The scenario with these details, checked as a file would be, without changing anything.
    public func change(_ details: ScenarioDetails, city: CitySimulation) throws(FormatError) -> Scenario {
        let years = CityCalendar.startYear...CityCalendar.latestStartYear
        guard years.contains(details.startYear) else {
            throw FormatError("The start needs a year from \(years.lowerBound) to \(years.upperBound), not \(details.startYear).")
        }
        let folder = file.deletingLastPathComponent()
        let moved = details.startYear - scenario.startYear
        var savedCity: ScenarioLoader.SavedCity?
        if let cityFile = scenario.cityFile {
            guard canMoveStart(city) || (moved == 0 && details.funds == scenario.funds) else {
                throw FormatError("Its city has run since it was founded, so its start and its money are its own.")
            }
            let copy = try CitySnapshot(of: city).city(definitions: city.definitions).city
            copy.treasury.restore(details.funds)
            if moved != 0 { copy.moveFounding(to: details.startYear) }
            savedCity = (cityFile, { _ in copy })
        }
        // The strokes and checks the editor doesn't show are counted from the start, so they move
        // with it, keeping their place in the scenario's story, as its city does.
        var changed = scenario
        changed.startYear = details.startYear
        changed.startStep += moved * CityCalendar.stepsPerYear
        changed.name = details.name
        changed.description = details.description?.trimmingWhitespace
        changed.funds = details.funds
        changed.ticks = ScenarioDate(year: details.ends.year, month: details.ends.month).step - changed.startStep
        changed.goals = details.goals.enumerated().map { index, goal in
            let text = goal.text.flatMap { $0.isEmpty ? nil : $0 } ?? ScenarioGoal.text(goal.measure, atLeast: goal.atLeast, atMost: goal.atMost)
            return ScenarioGoal(index: index, measure: goal.measure, atLeast: goal.atLeast, atMost: goal.atMost, text: text)
        }
        changed.events = details.events.enumerated().map { index, event in
            ScenarioEvent(
                index: index, tick: event.at.step - changed.startStep, disaster: event.disaster, repeatWeeks: event.repeatWeeks,
                repeatTimes: event.repeatTimes)
        }
        return try ScenarioLoader.read(ScenarioWriter.tag(changed), folder: folder, savedCity: savedCity)
    }

    /// Takes changed details on, moving the city's start and money with them. Not while testing.
    public func accept(_ changed: Scenario, city: CitySimulation) {
        precondition(!isTesting, "a scenario's details can't change while it's being tested")
        if changed.startYear != scenario.startYear { city.moveFounding(to: changed.startYear) }
        city.treasury.restore(changed.funds)
        scenario = changed
    }

    /// Where saving puts the scenario: the player's scenarios folder, under its name.
    public func savePath() throws(FormatError) -> URL {
        saveFolder.appendingPathComponent(try Self.fileName(scenario.name, ScenarioLoader.challengeExtension))
    }

    /// Saves the scenario with its city as it stands, which it then starts from, as one `.scn`.
    /// Not while testing. A file there that can't be read here is copied first, and the copy returned.
    @discardableResult
    public func save(_ city: CitySimulation) throws(FormatError) -> URL? {
        guard !isTesting else { throw FormatError("A scenario can't be saved while it's tested: reset it first.") }
        let path = try savePath()
        let container = try ChallengeFile.container(scenario, city: city)
        // Read back before it's written, so a file that wouldn't open never replaces one that does.
        let saved: Scenario
        do throws(FormatError) {
            saved = try ScenarioLoader.read(container, file: path)
        } catch {
            throw FormatError("\(path.lastPathComponent) wasn't saved, since it wouldn't open again: \(error.message)")
        }
        let kept = try CityFiles.replaceKeeping(path, with: container.encoded())
        (scenario, file) = (saved, path)
        savedScenario = try? ScenarioWriter.text(saved)
        savedCity = CitySnapshot(of: city)
        return kept
    }

    /// Starts testing: the city as it stands is kept, and the scenario runs on it as a challenge.
    public func beginTest(_ city: CitySimulation) {
        precondition(!isTesting, "the scenario is already being tested")
        checkpoint = CitySnapshot(of: city)
        city.challenge = Challenge.begin(scenario, on: city)
    }

    /// Ends a test, giving back the city as it was when the test began.
    public func endTest() throws(FormatError) -> CitySimulation {
        guard let checkpoint else { throw FormatError("The scenario isn't being tested.") }
        let city: CitySimulation
        do throws(FormatError) {
            city = try checkpoint.city(definitions: scenario.definitions).city
        } catch {
            throw FormatError("The city from before the test couldn't be read back: \(error.message)")
        }
        self.checkpoint = nil
        city.builder.buildsForFree = true
        return city
    }

    // A file name from the scenario's name, made safe as a city's is.
    static func fileName(_ name: String, _ extension: String) throws(FormatError) -> String {
        guard let file = CityFiles.fileName(for: String(name.prefix(CitySimulation.maxNameLength)), extension: `extension`) else {
            throw FormatError("'\(name)' can't be a file's name.")
        }
        return file
    }
}
