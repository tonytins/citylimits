import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// A new city's name, its mayor's, and its seed, with the map the seed grows. `onStart` gets the
/// name, the seed or nil for any, and the mayor's name or nil for none. A new scenario has no mayor.
@MainActor
final class NewCityWindow {
    let frame: WindowFrame
    private let view = Interface.view("newcity", fallbackSize: Vector2(x: 420, y: 388))
    private let preview = MapPreview()
    private var shownSeed: String?
    var onStart: ((String, Int32?, String?) -> Void)?
    private var asksForMayor = false
    /// Told when the window is closed without starting.
    var onBack: (() -> Void)?

    init() {
        frame = WindowFrame(view: view)
    }

    /// Opens it titled `title`, with a name to start from, as New scenario uses it too. `mayor` is
    /// the name the mayor's starts as, and nil leaves the mayor out.
    func open(
        title: String = gameText.string(NewCityText.title), name: String = CitySimulation.defaultName, mayor: String?, seed: Int32?,
        in windows: WindowManager
    ) {
        frame.title = title
        asksForMayor = mayor != nil
        view.setText(name, named: "name")
        view.setText(mayor ?? "", named: "mayor")
        for control in ["mayorLabel", "mayor"] { view.setHidden(!asksForMayor, named: control) }
        let nameWidth: Float = asksForMayor ? 192 : 392
        view.setBounds(Rectangle(x: 14, y: 11, width: nameWidth, height: 12), named: "nameLabel")
        view.setBounds(Rectangle(x: 14, y: 26, width: nameWidth, height: 28), named: "name")
        view.setText(seed.map(String.init) ?? "", named: "seed")
        shownSeed = nil
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
                onBack?()
            case .view(.pressed(control: "generate")):
                view.setText(String(Int32.random(in: 0...Int32.max)), named: "seed")
            case .view(.pressed(control: "start")):
                start(in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
                start(in: windows)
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
        let mayor = MayorTitle.typed(asksForMayor ? view.text(named: "mayor") : nil)
        guard CitySimulation.isValidName(name), mayor.isValid, let seed else { return }
        windows.close(frame)
        onStart?(name.trimmingCharacters(in: .whitespaces), seed, mayor.name)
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
        let mayorOK = !asksForMayor || MayorTitle.typed(view.text(named: "mayor")).isValid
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
