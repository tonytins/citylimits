import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// What a new city is to be, apart from its land.
struct NewCityChoice {
    let name: String
    /// The mayor's name, or nil for none.
    let mayor: String?
    let difficulty: Difficulty
    let startYear: Int
}

/// A new city's name, its mayor's, how hard it is, and when it starts, before its land. A new
/// scenario has only a name: its money and dates are among its details.
@MainActor
final class NewCityWindow {
    private static let years = [1900, 1950, 2000]

    let frame: WindowFrame
    private let view = Interface.view("newcity", fallbackSize: Vector2(x: 420, y: 226))
    var onStart: ((NewCityChoice) -> Void)?
    private var isForScenario = false
    private var difficulty = Difficulty.easy
    private var startYear = years[0]
    /// Told when the window is closed without starting.
    var onBack: (() -> Void)?

    init() {
        frame = Interface.frame(view)
    }

    /// Opens it for a new city. `mayor` is the name the mayor's starts as, and `startingFunds` the
    /// money the installed mods start a city with.
    func open(mayor: String, startingFunds: Int, in windows: WindowManager) {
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
        open(title: gameText.string(NewCityText.title), name: gameText.string(MenuText.gameName), in: windows)
    }

    /// Opens it for a new scenario.
    func openForScenario(in windows: WindowManager) {
        isForScenario = true
        open(title: gameText.string(ScenarioText.newTitle), name: gameText.string(ScenarioText.newName), in: windows)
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

    private func open(title: String, name: String, in windows: WindowManager) {
        frame.title = title
        view.setText(name, named: "name")
        for box in ["mayorBox", "difficultyBox", "yearBox"] { view.setHidden(isForScenario, named: box) }
        view.fitHeight()
        reopen(in: windows)
    }

    /// Opens it again as it was left, on the way back from the land.
    func reopen(in windows: WindowManager) {
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
                onBack?()
            case .view(.submittedForm(form: "newCityForm", texts: _)):
                start(in: windows)
            case .view(.pressed(control: let name)):
                choose(name)
            default:
                break
            }
        }
    }

    private func start(in windows: WindowManager) {
        let name = view.text(named: "name") ?? ""
        let mayor = MayorTitle.typed(isForScenario ? nil : view.text(named: "mayor"))
        guard CitySimulation.isValidName(name), mayor.isValid else { return }
        windows.close(frame)
        onStart?(NewCityChoice(
            name: name.trimmingCharacters(in: .whitespaces), mayor: mayor.name, difficulty: difficulty, startYear: startYear))
    }

    /// Says what's wrong, if anything. Call each frame while it's open.
    func refresh() {
        let nameOK = CitySimulation.isValidName(view.text(named: "name"))
        let mayorOK = isForScenario || MayorTitle.typed(view.text(named: "mayor")).isValid
        let problem = !nameOK
            ? gameText.string(SharedText.cityNameLength, CitySimulation.maxNameLength)
            : !mayorOK ? gameText.string(CityPanelText.mayorLength, CitySimulation.maxNameLength) : ""
        view.setText(problem, named: "problem")
        view.setDisabled(!problem.isEmpty, named: "start")
    }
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
        frame = Interface.frame(Interface.view("gamemenu", fallbackSize: Vector2(x: 220, y: 282)), title: gameText.string(MenuText.title))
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
