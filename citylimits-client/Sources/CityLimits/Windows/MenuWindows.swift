import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// What a new city is to be.
struct NewCityChoice {
    let name: String
    /// What its map grows from, or nil for any.
    let seed: Int32?
    /// The mayor's name, or nil for none.
    let mayor: String?
    let difficulty: Difficulty
    let startYear: Int
}

/// A new city's name, its mayor's, how hard it is, when it starts, and its seed, with the map the
/// seed grows. A new scenario has only a name and a seed: its money and dates are among its details.
@MainActor
final class NewCityWindow {
    private static let years = [1900, 1950, 2000]

    let frame: WindowFrame
    private let view = Interface.view("newcity", fallbackSize: Vector2(x: 420, y: 496))
    private let preview = MapPreview()
    private var shownSeed: String?
    var onStart: ((NewCityChoice) -> Void)?
    private var isForScenario = false
    private var difficulty = Difficulty.easy
    private var startYear = years[0]
    /// Told when the window is closed without starting.
    var onBack: (() -> Void)?

    init() {
        frame = WindowFrame(view: view)
    }

    /// Opens it for a new city. `mayor` is the name the mayor's starts as, and `startingFunds` the
    /// money the installed mods start a city with.
    func open(mayor: String, startingFunds: Int, seed: Int32?, in windows: WindowManager) {
        (isForScenario, difficulty, startYear) = (false, .easy, Self.years[0])
        view.setText(mayor, named: "mayor")
        for each in Difficulty.allCases {
            let words: NewCityText = switch each {
            case .easy: .easy
            case .medium: .medium
            case .hard: .hard
            }
            view.setText(gameText.string(words, Figures.money(each.funds(from: startingFunds))), named: "difficulty\(each.rawValue)")
        }
        for (index, year) in Self.years.enumerated() { view.setText(String(year), named: "year\(index)") }
        showChoices()
        open(title: gameText.string(NewCityText.title), name: CitySimulation.defaultName, seed: seed, in: windows)
    }

    /// Opens it for a new scenario.
    func openForScenario(seed: Int32?, in windows: WindowManager) {
        isForScenario = true
        open(title: gameText.string(ScenarioText.newTitle), name: gameText.string(ScenarioText.newName), seed: seed, in: windows)
    }

    private func showChoices() {
        for each in Difficulty.allCases { view.setSelected(each == difficulty, named: "difficulty\(each.rawValue)") }
        for (index, year) in Self.years.enumerated() { view.setSelected(year == startYear, named: "year\(index)") }
    }

    private func choose(_ button: String) {
        if let chosen = Difficulty.allCases.first(where: { button == "difficulty\($0.rawValue)" }) { difficulty = chosen }
        if let index = Self.years.indices.first(where: { button == "year\($0)" }) { startYear = Self.years[index] }
        showChoices()
    }

    private func open(title: String, name: String, seed: Int32?, in windows: WindowManager) {
        frame.title = title
        view.setText(name, named: "name")
        for box in ["mayorBox", "difficultyBox", "yearBox"] { view.setHidden(isForScenario, named: box) }
        view.fitHeight()
        view.setText(seed.map(String.init) ?? "", named: "seed")
        shownSeed = nil
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
                onBack?()
            case .view(.pressed(control: "generate")):
                view.setText(String(Int32.random(in: 0...Int32.max)), named: "seed")
            case .view(.submittedForm(form: "newCityForm", texts: _)):
                start(in: windows)
            case .view(.pressed(control: let name)):
                choose(name)
            default:
                break
            }
        }
    }

    // A blank seed is any seed; anything else must be a whole number a map can grow from.
    private var seed: Int32?? {
        let text = (view.text(named: "seed") ?? "").trimmingCharacters(in: .whitespaces)
        if text.isEmpty { return .some(nil) }
        return Int32(text).map { .some($0) }
    }

    private func start(in windows: WindowManager) {
        let name = view.text(named: "name") ?? ""
        let mayor = MayorTitle.typed(isForScenario ? nil : view.text(named: "mayor"))
        guard CitySimulation.isValidName(name), mayor.isValid, let seed else { return }
        windows.close(frame)
        onStart?(NewCityChoice(
            name: name.trimmingCharacters(in: .whitespaces), seed: seed, mayor: mayor.name, difficulty: difficulty, startYear: startYear))
    }

    /// Grows the map for a seed that changed, and says what's wrong, if anything. Call each frame
    /// while it's open, before `BeginDrawing`.
    func refresh() {
        let text = view.text(named: "seed") ?? ""
        if text != shownSeed {
            shownSeed = text
            switch seed {
            case .some(.some(let number)): preview.show(TerrainGenerator.generate(seed: number))
            case .some(.none): preview.show(note: gameText.string(NewCityText.seedPicked))
            case .none: preview.show(note: gameText.string(NewCityText.noMap))
            }
        }
        preview.refresh()
        let nameOK = CitySimulation.isValidName(view.text(named: "name"))
        let mayorOK = isForScenario || MayorTitle.typed(view.text(named: "mayor")).isValid
        let problem = !nameOK
            ? gameText.string(SharedText.cityNameLength, CitySimulation.maxNameLength)
            : !mayorOK ? gameText.string(CityPanelText.mayorLength, CitySimulation.maxNameLength)
            : seed == nil ? gameText.string(NewCityText.badSeed) : ""
        view.setText(problem, named: "problem")
        view.setDisabled(!problem.isEmpty, named: "start")
    }

    /// Draws the window and its map, which the document leaves to the game.
    func draw(in bounds: Rectangle) {
        frame.draw(in: bounds)
        let content = WindowFrame.content(in: bounds)
        if let region = view.bounds(named: "preview", at: Vector2(x: content.x, y: content.y)) { preview.draw(in: region) }
    }

    func unload() { preview.unload() }
}

/// The menu Escape opens over a city. What each choice does is the session's, through `onChoice`.
@MainActor
final class GameMenuWindow {
    enum Choice: String {
        case save, load, export, settings, mainMenu, quit
    }

    let frame: WindowFrame
    var onChoice: ((Choice) -> Void)?

    init() {
        frame = WindowFrame(view: Interface.view("gamemenu", fallbackSize: Vector2(x: 220, y: 282)), title: gameText.string(MenuText.title))
    }

    func open(in windows: WindowManager) {
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "resume")):
                windows.close(frame)
            case .view(.pressed(control: let name)):
                guard let choice = Choice(rawValue: name) else { return }
                windows.close(frame)
                onChoice?(choice)
            default:
                break
            }
        }
    }
}
