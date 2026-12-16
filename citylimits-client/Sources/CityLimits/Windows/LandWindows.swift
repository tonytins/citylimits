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

/// Founding a city in a region: its name, and the quarter it has of the region's land.
@MainActor
final class QuarterWindow {
    private static let labelSize = 12

    let frame: WindowFrame
    private let view = Interface.view("quarter", fallbackSize: Vector2(x: 388, y: 452))
    private let land = LandPreview()
    private var settled: [RegionLand.Quarter: String] = [:]
    private var picked: RegionLand.Quarter?
    var onStart: ((String, RegionLand.Quarter) -> Void)?
    /// Told when the window is closed without founding.
    var onBack: (() -> Void)?

    init() { frame = WindowFrame(view: view, title: gameText.string(RegionText.foundTitle)) }

    func open(in windows: WindowManager) {
        if view.text(named: "name")?.isEmpty != false { view.setText(CitySimulation.defaultName, named: "name") }
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
                onBack?()
            case .view(.pressed(control: "start")):
                start(in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
                start(in: windows)
            case .view(.pressed(control: let name)):
                if let quarter = RegionLand.Quarter(rawValue: name) { picked = quarter }
            default:
                break
            }
        }
    }

    private func start(in windows: WindowManager) {
        let name = view.text(named: "name") ?? ""
        guard CitySimulation.isValidName(name), let picked, settled[picked] == nil else { return }
        windows.close(frame)
        onStart?(name.trimmingCharacters(in: .whitespaces), picked)
    }

    /// Shows the region's land and who has what of it, as it may change while it's open, and says
    /// what's still missing. Call each frame while it's open, before `BeginDrawing`.
    func refresh(seed: Int32, settled: [RegionLand.Quarter: String]) {
        land.show(seed)
        land.refresh()
        self.settled = settled
        if let taken = picked, settled[taken] != nil { picked = nil }
        for quarter in RegionLand.Quarter.allCases {
            view.setDisabled(settled[quarter] != nil, named: quarter.rawValue)
            view.setSelected(quarter == picked, named: quarter.rawValue)
        }
        let problem = if settled.count == RegionLand.Quarter.allCases.count {
            gameText.string(RegionText.noQuarters)
        } else if !CitySimulation.isValidName(view.text(named: "name")) {
            gameText.string(SharedText.cityNameLength, CitySimulation.maxNameLength)
        } else {
            picked == nil ? gameText.string(RegionText.needsQuarter) : ""
        }
        view.setText(problem, named: "problem")
        view.setDisabled(!problem.isEmpty, named: "start")
    }

    /// Draws the window, with the land over the buttons for its quarters.
    func draw(in bounds: Rectangle) {
        frame.draw(in: bounds)
        let content = WindowFrame.content(in: bounds)
        guard let place = view.bounds(named: "land", at: Vector2(x: content.x, y: content.y)) else { return }
        land.draw(in: place)
        for quarter in RegionLand.Quarter.allCases {
            let tile = LandPreview.bounds(of: quarter, in: place)
            if let name = settled[quarter] {
                DrawRectangleRec(tile, Interface.theme.overlay)
                drawName(name, in: tile)
            } else if quarter == picked {
                DrawRectangleLinesEx(tile, 5, Interface.theme.inputBackground)
                DrawRectangleLinesEx(tile, 3, Interface.theme.accent)
            } else if CheckCollisionPointRec(GetMousePosition(), tile) {
                DrawRectangleLinesEx(tile, 1, Interface.theme.accent)
            }
        }
    }

    private func drawName(_ name: String, in tile: Rectangle) {
        let theme = Interface.theme
        // A long name is cut short rather than run into the next quarter.
        var text = name
        while text.count > 1, Float(theme.textWidth(of: text, size: Self.labelSize)) > tile.width - 20 { text = String(text.dropLast(text.hasSuffix("…") ? 2 : 1)) + "…" }
        let width = Float(theme.textWidth(of: text, size: Self.labelSize))
        let label = Rectangle(x: tile.x + (tile.width - width) / 2 - 6, y: tile.y + tile.height / 2 - 10, width: width + 12, height: 20)
        DrawRectangleRec(label, theme.inputBackground)
        theme.drawText(text, x: Int(label.x + 6), y: Int(label.y + 4), size: Self.labelSize, color: theme.text)
    }

    func unload() { land.unload() }
}

/// The land for a region that's about to be made, or for an older one that has to move to one.
/// `onHost` gets the seed.
@MainActor
final class LandWindow {
    let frame: WindowFrame
    private let view = Interface.view("land", fallbackSize: Vector2(x: 388, y: 500))
    private let land = LandPreview()
    private var onHost: ((Int32) -> Void)?

    init() { frame = WindowFrame(view: view) }

    /// Opens it for a region by its name. `isMoving` says that it has cities to move.
    func open(for region: String, isMoving: Bool, in windows: WindowManager, then host: @escaping (Int32) -> Void) {
        onHost = host
        frame.title = gameText.string(isMoving ? RegionText.newLandTitle : .landTitle, region)
        view.setWrapped(gameText.string(isMoving ? RegionText.newLandAbout : .landAbout), named: "about", fontSize: Interface.theme.textSizes.tooltip)
        pickSeed()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.pressed(control: "generate")):
                pickSeed()
            case .view(.pressed(control: "host")):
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
        onHost?(seed)
    }

    /// Grows the land for a seed that changed. Call each frame while it's open, before
    /// `BeginDrawing`.
    func refresh() {
        if let seed { land.show(seed) } else { land.show(note: gameText.string(NewCityText.noMap)) }
        land.refresh()
        view.setText(seed == nil ? gameText.string(NewCityText.badSeed) : "", named: "problem")
        view.setDisabled(seed == nil, named: "host")
    }

    func draw(in bounds: Rectangle) {
        frame.draw(in: bounds)
        let content = WindowFrame.content(in: bounds)
        if let place = view.bounds(named: "land", at: Vector2(x: content.x, y: content.y)) { land.draw(in: place) }
    }

    func unload() { land.unload() }
}
