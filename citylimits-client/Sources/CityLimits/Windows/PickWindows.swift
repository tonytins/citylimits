import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The saved cities, newest first, and then the game's own, in a modal window. Picking one reads it,
/// to show its map and what it holds; Open, or a double-click, hands it to `onOpen` with its file.
@MainActor
final class LoadWindow {
    let frame: WindowFrame
    private let view = Interface.view("loadgame", fallbackSize: Vector2(x: 660, y: 400))
    private let preview = MapPreview()
    private let folders: [URL]
    private let definitions: () -> CityDefinitions
    private var cities: [SavedCitySummary] = []
    private var picked: (file: URL?, loaded: LoadedCity)?
    /// Given the city, and its file, or nil for one of the game's own, which isn't saved over.
    var onOpen: ((LoadedCity, URL?) -> Void)?

    /// Lists the cities in `folders`, read with the definitions the game would play them with.
    init(folders: [URL], definitions: @escaping () -> CityDefinitions) {
        self.folders = folders
        self.definitions = definitions
        frame = WindowFrame(view: view, title: gameText.string(LoadText.title))
    }

    /// Whether there's any saved city to load, as of the last look.
    var hasCities: Bool { !cities.isEmpty }

    /// Looks at the folder again, or takes what was found there already.
    func refreshList(_ found: [SavedCitySummary]? = nil) {
        cities = found ?? folders.flatMap(CityFiles.list)
    }

    /// The player's city in a file of this name, as of the last look.
    func city(inFileNamed name: String) -> SavedCitySummary? { cities.first { !$0.isBuiltIn && $0.file.lastPathComponent == name } }

    func open(in windows: WindowManager) {
        refreshList()
        view.list(named: "cities")?.items = cities.map(Self.line)
        view.list(named: "cities")?.selectedIndex = nil
        view.setHidden(!cities.isEmpty, named: "empty")
        picked = nil
        preview.show(note: cities.isEmpty ? "" : gameText.string(LoadText.pick))
        show(stats: "", problem: "")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.selected(control: "cities", let index, item: _)):
                pick(index)
            case .view(.pressed(control: "open")), .view(.submitted(control: "cities", text: _)):
                guard let picked else { return }
                windows.close(frame)
                onOpen?(picked.loaded, picked.file)
            default:
                break
            }
        }
    }

    private static func line(_ city: SavedCitySummary) -> String {
        guard !city.isUnreadable else { return "\(city.file.lastPathComponent)   \(gameText.string(LoadText.unreadable))" }
        let kind: String? = switch city.file.pathExtension.lowercased() {
        case _ where city.isBuiltIn: gameText.string(LoadText.builtIn)
        case MicropolisImport.fileExtension: gameText.string(LoadText.micropolis)
        case _ where Autosave.isAutosave(city.file): gameText.string(LoadText.autosave)
        case _ where LoanBackup.isBackup(city.file): gameText.string(LoadText.backup)
        default: nil
        }
        let line = gameText.string(LoadText.city, city.name, Figures.month(city.date), Figures.count(city.population))
        return kind.map { "\(line)   \($0)" } ?? line
    }

    private func pick(_ index: Int) {
        guard cities.indices.contains(index) else { return }
        let chosen = cities[index]
        do throws(FormatError) {
            let loaded = try CityFiles.read(chosen.file, definitions: definitions())
            // Each opened from a built-in one is a city of its own.
            if chosen.isBuiltIn { loaded.city.renewID() }
            picked = (chosen.isBuiltIn ? nil : chosen.file, loaded)
            preview.show(loaded.city.map)
            let city = loaded.city
            var stats = [
                "\(city.name)",
                Figures.monthAndAge(city),
                gameText.string(SharedText.population, Figures.count(city.census.cityPopulation)),
                gameText.string(SharedText.fundsAndTax, Figures.money(city.treasury.funds), city.budget.taxRate),
            ]
            if !chosen.isBuiltIn { stats.append(gameText.string(LoadText.saved, Self.stamp(chosen.saved))) }
            if let challenge = city.challenge { stats.append(gameText.string(LoadText.challenge, challenge.name)) }
            show(stats: stats.joined(separator: "\n"), problem: "")
        } catch {
            picked = nil
            preview.show(note: gameText.string(SharedText.noMapFile))
            show(stats: "", problem: "\(chosen.file.lastPathComponent): \(error.message)")
        }
    }

    private func show(stats: String, problem: String) {
        view.setText(stats, named: "stats")
        view.setWrapped(problem, named: "problem", fontSize: 12)
        view.setDisabled(picked == nil, named: "open")
    }

    // When it was saved, in the machine's time, as 2026-11-12 09:14.
    private static func stamp(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        func two(_ value: Int?) -> String { String(format: "%02d", value ?? 0) }
        return "\(parts.year ?? 0)-\(two(parts.month))-\(two(parts.day)) \(two(parts.hour)):\(two(parts.minute))"
    }

    /// Draws the map of the city picked waiting, if any. Call before `BeginDrawing`.
    func refresh() { preview.refresh() }

    /// Draws the window and the map of the city picked.
    func draw(in bounds: Rectangle) {
        frame.draw(in: bounds)
        let content = WindowFrame.content(in: bounds)
        if let region = view.bounds(named: "preview", at: Vector2(x: content.x, y: content.y)) { preview.draw(in: region) }
    }

    func unload() { preview.unload() }
}

/// The challenges, the game's own and then the player's, in a modal window. Picking one shows its
/// map and what it asks; Play, or a double-click, hands the city it starts to `onPlay`.
@MainActor
final class ScenarioWindow {
    let frame: WindowFrame
    private let view = Interface.view("scenarios", fallbackSize: Vector2(x: 660, y: 400))
    private let preview = MapPreview()
    private let catalog: ScenarioCatalog
    private var listed: [(file: URL, scenario: Scenario?, problem: String?)] = []
    private var picked: Scenario?
    var onPlay: ((CitySimulation) -> Void)?
    /// Asked to start a new scenario.
    var onNew: (() -> Void)?
    /// Asked to edit the scenario in a file.
    var onEdit: ((URL) -> Void)?
    private var pickedFile: URL?
    /// Told when a challenge couldn't start, and why.
    var onProblem: ((String) -> Void)?

    init(folders: [URL]) {
        catalog = ScenarioCatalog(folders: folders)
        frame = WindowFrame(view: view, title: gameText.string(ScenarioText.title))
    }

    /// Whether there's any challenge to list, as of the last look.
    var hasScenarios: Bool { !listed.isEmpty }

    /// Looks at the folders again, or takes what was found there already.
    func refreshList(_ found: [(file: URL, scenario: Scenario?, problem: String?)]? = nil) {
        listed = found ?? catalog.challenges()
    }

    func open(in windows: WindowManager) {
        refreshList()
        view.list(named: "scenarios")?.items = listed.map(Self.line)
        view.list(named: "scenarios")?.selectedIndex = nil
        view.setHidden(!listed.isEmpty, named: "empty")
        picked = nil
        pickedFile = nil
        view.setDisabled(true, named: "edit")
        preview.show(note: listed.isEmpty ? "" : gameText.string(ScenarioText.pick))
        view.setText(listed.isEmpty ? "" : gameText.string(ScenarioText.pickToRead), named: "briefing")
        view.setDisabled(true, named: "play")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.selected(control: "scenarios", let index, item: _)):
                pick(index)
            case .view(.pressed(control: "new")):
                windows.close(frame)
                onNew?()
            case .view(.pressed(control: "edit")):
                guard let pickedFile else { return }
                windows.close(frame)
                onEdit?(pickedFile)
            case .view(.pressed(control: "play")), .view(.submitted(control: "scenarios", text: _)):
                guard let picked, picked.hasGoals else { return }
                do throws(FormatError) {
                    let city = try CitySimulation.begin(picked)
                    windows.close(frame)
                    onPlay?(city)
                } catch {
                    onProblem?(error.message)
                    view.setText(error.message, named: "briefing")
                }
            default:
                break
            }
        }
    }

    private static func line(_ entry: (file: URL, scenario: Scenario?, problem: String?)) -> String {
        guard let scenario = entry.scenario else { return gameText.string(ScenarioText.cannotPlay, entry.file.lastPathComponent) }
        let goals = scenario.goals.count
        let asks = !scenario.hasGoals
            ? gameText.string(ScenarioText.draft)
            : goals == 1 ? gameText.string(ScenarioText.oneGoal) : gameText.string(ScenarioText.goals, goals)
        return gameText.string(ScenarioText.scenario, scenario.name, scenario.date(at: 0), scenario.date(at: scenario.ticks), asks)
    }

    private func pick(_ index: Int) {
        guard listed.indices.contains(index) else { return }
        let entry = listed[index]
        guard let scenario = entry.scenario else {
            picked = nil
            pickedFile = nil
            view.setDisabled(true, named: "edit")
            preview.show(note: gameText.string(SharedText.noMapFile))
            let problem = entry.problem ?? gameText.string(ScenarioText.unreadable)
            view.setText(gameText.string(ScenarioText.cannotPlayBecause, problem), named: "briefing")
            view.setDisabled(true, named: "play")
            return
        }
        picked = scenario
        pickedFile = entry.file
        view.setDisabled(false, named: "edit")
        if let file = scenario.cityFile {
            do throws(FormatError) {
                preview.show(try CityFiles.read(file).city.map)
            } catch {
                preview.show(note: gameText.string(ScenarioText.noMapCity))
            }
        } else {
            preview.show(TerrainGenerator.generate(seed: scenario.seed, width: scenario.mapWidth, height: scenario.mapHeight))
        }
        var briefing = scenario.description.map { [$0, ""] } ?? []
        if scenario.hasGoals {
            briefing.append(gameText.string(ScenarioText.goalsBy, scenario.date(at: scenario.ticks)))
            briefing += scenario.goals.map { "  \($0.text)" }
        } else {
            briefing.append(gameText.string(ScenarioText.draftBriefing))
        }
        view.setText(briefing.joined(separator: "\n"), named: "briefing")
        view.setDisabled(!scenario.hasGoals, named: "play")
    }

    func refresh() { preview.refresh() }

    func draw(in bounds: Rectangle) {
        frame.draw(in: bounds)
        let content = WindowFrame.content(in: bounds)
        if let region = view.bounds(named: "preview", at: Vector2(x: content.x, y: content.y)) { preview.draw(in: region) }
    }

    func unload() { preview.unload() }
}
