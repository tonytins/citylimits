import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// A region's land drawn small, with lines between its quarters.
@MainActor
final class LandPreview {
    private let preview = MapPreview()
    private var shown: Int32?

    /// Grows the land from a seed, if it isn't the one that's shown.
    func show(_ seed: Int32) {
        guard seed != shown else { return }
        shown = seed
        preview.show(RegionLand(seed: seed).map)
    }

    /// Shows a line in place of the land.
    func show(note: String) {
        shown = nil
        preview.show(note: note)
    }

    /// Draws the land that's waiting, if any. Call before `BeginDrawing`.
    func refresh() { preview.refresh() }

    /// Where a quarter is, in the land drawn over `bounds`.
    static func bounds(of quarter: RegionLand.Quarter, in bounds: Rectangle) -> Rectangle {
        let (width, height) = (bounds.width / Float(RegionLand.across), bounds.height / Float(RegionLand.across))
        return Rectangle(x: bounds.x + Float(quarter.column) * width, y: bounds.y + Float(quarter.row) * height, width: width, height: height)
    }

    func draw(in bounds: Rectangle) {
        preview.draw(in: bounds)
        guard shown != nil, preview.note == nil else { return }
        let line = Fade(Interface.theme.inputBackground, 0.7)
        DrawRectangleRec(Rectangle(x: bounds.x + bounds.width / 2 - 1, y: bounds.y, width: 2, height: bounds.height), line)
        DrawRectangleRec(Rectangle(x: bounds.x, y: bounds.y + bounds.height / 2 - 1, width: bounds.width, height: 2), line)
    }

    /// Releases what it drew with. Call before `CloseWindow`.
    func unload() {
        shown = nil
        preview.unload()
    }
}

/// Names a city that's about to be founded in a quarter of a region's land.
@MainActor
final class FoundWindow {
    let frame: WindowFrame
    private let view = Interface.view("foundcity", fallbackSize: Vector2(x: 300, y: 124))
    private var quarter = RegionLand.Quarter.northwest
    var onStart: ((String, RegionLand.Quarter) -> Void)?

    init() { frame = WindowFrame(view: view, title: gameText.string(RegionText.foundTitle)) }

    func open(for quarter: RegionLand.Quarter, in windows: WindowManager) {
        self.quarter = quarter
        if view.text(named: "name")?.isEmpty != false { view.setText(CitySimulation.defaultName, named: "name") }
        windows.open(frame, at: view.middleOfScreen, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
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
        view.textField(named: "name")?.setFocused(true)
    }

    private func start(in windows: WindowManager) {
        let name = view.text(named: "name") ?? ""
        guard CitySimulation.isValidName(name) else { return }
        windows.close(frame)
        onStart?(name.trimmingCharacters(in: .whitespaces), quarter)
    }

    /// Says what's still missing. Call each frame while it's open.
    func refresh() {
        let isNamed = CitySimulation.isValidName(view.text(named: "name"))
        view.setText(isNamed ? "" : gameText.string(SharedText.cityNameLength, CitySimulation.maxNameLength), named: "problem")
        view.setDisabled(!isNamed, named: "start")
    }
}

/// The land for a region that's about to be made, or for an older one that has to move to one.
/// Its button says what comes next, Play or Host, and `onStart` gets the seed.
@MainActor
final class LandWindow {
    let frame: WindowFrame
    private let view = Interface.view("land", fallbackSize: Vector2(x: 388, y: 500))
    private let land = LandPreview()
    private var onStart: ((Int32) -> Void)?

    init() { frame = WindowFrame(view: view) }

    /// Opens it for a region by its name. `isMoving` says that it has cities to move, and
    /// `isHosting` that it's to be hosted rather than played alone.
    func open(for region: String, isMoving: Bool, isHosting: Bool, in windows: WindowManager, then begin: @escaping (Int32) -> Void) {
        onStart = begin
        view.setText(gameText.string(isHosting ? RegionText.host : .play), named: "start")
        frame.title = gameText.string(isMoving ? RegionText.newLandTitle : .landTitle, region)
        view.setWrapped(gameText.string(isMoving ? RegionText.newLandAbout : .landAbout), named: "about", fontSize: Interface.theme.textSizes.tooltip)
        pickSeed()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.pressed(control: "generate")):
                pickSeed()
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

    private func pickSeed() { view.setText(String(Int32.random(in: 0...Int32.max)), named: "seed") }

    private var seed: Int32? { Int32((view.text(named: "seed") ?? "").trimmingCharacters(in: .whitespaces)) }

    private func start(in windows: WindowManager) {
        guard let seed else { return }
        windows.close(frame)
        onStart?(seed)
    }

    /// Grows the land for a seed that changed. Call each frame while it's open, before
    /// `BeginDrawing`.
    func refresh() {
        if let seed { land.show(seed) } else { land.show(note: gameText.string(NewCityText.noMap)) }
        land.refresh()
        view.setText(seed == nil ? gameText.string(NewCityText.badSeed) : "", named: "problem")
        view.setDisabled(seed == nil, named: "start")
    }

    func draw(in bounds: Rectangle) {
        frame.draw(in: bounds)
        let content = WindowFrame.content(in: bounds)
        if let place = view.bounds(named: "land", at: Vector2(x: content.x, y: content.y)) { land.draw(in: place) }
    }

    func unload() { land.unload() }
}
