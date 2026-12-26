import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Shaping the land a new city, a new scenario, or a region starts on, before anyone lives on it: the
/// whole of it on the screen, with a panel for what it's grown with and what to paint it with. Nothing on it
/// runs or costs anything.
@MainActor
final class LandSession {
    enum Leave {
        case accepted
        case back
        case quit
    }

    /// What the land is for. A region goes by its name, and has room for so many cities.
    enum Purpose {
        case city
        case scenario
        case region(String, RegionLand.Size)
    }

    let draft: LandDraft
    private let region: RegionLand.Size?
    private(set) var leaving: Leave?
    // Only for the map's drawings, which are of a city: nobody lives in it, and it never runs.
    private let city: CitySimulation
    private let view: CityView
    private let panel: LandPanel
    private let windows = WindowManager()
    private lazy var wholeWindows = WholeWindows(windows)
    private let confirm = ConfirmWindow()
    private let leaveWindow = LeaveWindow()
    // The tile the brush was last on, while it's painting.
    private var lastPainted: (x: Int, y: Int)?

    init(_ purpose: Purpose, seed: Int32, assets: GameAssets) {
        let title: String
        if case .region(let name, let size) = purpose {
            (region, title) = (size, gameText.string(RegionText.landTitle, name))
        } else {
            (region, title) = (nil, gameText.string(LandText.title))
        }
        draft = LandDraft(seed: seed, region: region)
        city = CitySimulation(map: draft.map, seed: seed)
        view = CityView(orders: CityOrders(city: city), assets: assets)
        panel = LandPanel(draft: draft, city: city, title: title)
        panel.onGenerate = { [unowned self] in
            askIfPainted(.againTitle, .againQuestion, yes: gameText.string(NewCityText.generate)) { [unowned self] in
                // Picking a seed is outside the simulation, so the system's random numbers may.
                draft.startAgain(seed: Int32.random(in: 0...Int32.max))
                panel.showSeed()
            }
        }
        panel.onBack = { [unowned self] in goBack() }
        panel.onAccept = { [unowned self] in leaving = .accepted }
        panel.open(in: windows)
        view.showAll(beside: panelPixels)
    }

    // What the panel takes of the map, which is in the screen's pixels.
    private var panelPixels: Float { panel.width * Interface.scale.factor }

    /// Releases what it drew with. Call before `CloseWindow`.
    func unload() {
        view.unload()
        panel.unload()
    }

    /// Asks before the game quits, as when the window's close button is pressed.
    func askToQuit() {
        let quit = { [unowned self] in leaving = .quit }
        guard draft.isPainted else { return leaveWindow.askToQuit(in: windows, then: quit) }
        leaveWindow.ask(gameText.string(AlertText.quitTitle), gameText.string(LandText.leaveQuestion), to: .quitUnsavable, in: windows, save: nil, then: quit)
    }

    private func goBack() {
        askIfPainted(.leaveTitle, .leaveQuestion, yes: gameText.string(ButtonText.back)) { [unowned self] in leaving = .back }
    }

    // Land that's only grown can be grown again, so only paint is worth a question.
    private func askIfPainted(_ title: LandText, _ question: LandText, yes: String, then act: @escaping () -> Void) {
        guard draft.isPainted else { return act() }
        confirm.ask(gameText.string(title), gameText.string(question), yes: yes, no: gameText.string(ButtonText.cancel), in: windows) { isYes in
            if isYes { act() }
        }
    }

    // MARK: Each frame

    func update() {
        // Where the pointer is on the land, and among the windows.
        let (pointer, point) = (GetMousePosition(), Interface.pointer)
        let hadKeys = panel.takesKeys
        wholeWindows.update()
        panel.refresh()
        panel.movePicture(view, in: windows)
        if windows.hasModal {
            lastPainted = nil
            if IsKeyPressed(.escape), !windows.tookInput { windows.close(leaveWindow.frame) }
        } else {
            let wheel = GetMouseWheelMove()
            if wheel != 0, !windows.contains(point) { view.camera.zoom(at: pointer, by: wheel) }
            if !panel.takesKeys {
                view.panWithKeys(elapsed: GetFrameTime())
                view.zoomWithKeys(at: Vector2(x: (Float(GetScreenWidth()) - panelPixels) / 2, y: Float(GetScreenHeight()) / 2))
            }
            if IsKeyPressed(.escape), !windows.tookInput {
                if hadKeys { panel.dropKeys() } else if panel.brush != nil { panel.putBrushDown() } else { goBack() }
            }
            paint(pointer, isOverWindow: windows.contains(point))
        }
        view.update(covered: 0, beside: panelPixels)
    }

    // A stroke begins on the land, and goes on until it's let go, whatever it's dragged across.
    private func paint(_ pointer: Vector2, isOverWindow: Bool) {
        guard let brush = panel.brush, IsMouseButtonDown(.left) else {
            lastPainted = nil
            return
        }
        let tile = view.anyTile(at: pointer)
        if IsMouseButtonPressed(.left) { lastPainted = isOverWindow ? nil : tile }
        guard let last = lastPainted else { return }
        if tile != last || IsMouseButtonPressed(.left) { draft.paint(brush, from: last, to: tile, size: panel.brushSize) }
        lastPainted = tile
    }

    func snapshot() -> ScreenSnapshot {
        var snapshot = ScreenSnapshot(session: .land, windows: windows.snapshot())
        snapshot.map = view.snapshot(bottom: Float(GetScreenHeight()))
        return snapshot
    }

    func draw() {
        view.refresh()
        BeginDrawing()
        ClearBackground(Palette.background)
        let hover = panel.brush == nil || windows.hasModal || windows.contains(Interface.pointer) ? nil : view.tile(at: GetMousePosition())
        view.drawMap(hover: hover, hoverSize: panel.brushSize)
        if let region {
            let (corner, end) = (view.camera.screenPoint(forWorldPoint: .zero), view.camera.screenPoint(forWorldPoint: view.mapSize))
            region.drawLines(over: Rectangle(x: corner.x, y: corner.y, width: end.x - corner.x, height: end.y - corner.y))
        }
        Interface.scale.apply { drawWindows() }
        EndDrawing()
    }

    private func drawWindows() {
        for frame in windows.windows {
            guard let bounds = windows.bounds(of: frame) else { continue }
            if frame === panel.frame {
                panel.draw(in: bounds, outlining: view, quartersOf: region, in: windows)
            } else {
                Interface.dim()
                frame.draw(in: bounds)
            }
        }
        windows.drawTooltip()
        FrameRate.draw()
    }
}
