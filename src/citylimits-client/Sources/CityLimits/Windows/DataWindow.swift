import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The simulation's maps, one at a time, in a window that stays open beside the city and minimizes
/// (`Interface/dataviews.uix`). A press or a drag on its map moves the view there.
@MainActor
final class DataWindow {
    private static let swatch: Float = 14
    private static let line: Float = 20

    let frame: WindowFrame
    private let view = Interface.view("dataviews", fallbackSize: Vector2(x: 392, y: 280))
    private let picture: CityPicture
    private let city: CitySimulation
    // Each button's map, by the button's name in the document.
    private let maps: [(button: String, map: CityPicture.Map)]
    private static let mostServices = 8

    /// The data views of `city`. Call after `InitWindow`.
    init(city: CitySimulation) {
        self.city = city
        picture = CityPicture(city: city, pixelsPerTile: 2)
        let services = city.definitions.publicServices.prefix(Self.mostServices)
        maps = Self.gamesMaps + services.enumerated().map { ("service\($0.offset + 1)", .service($0.element.id)) }
        frame = Interface.frame(view, title: gameText.string(DataText.title))
        frame.showsMinimizeButton = true
        layOut()
        choose(.power)
    }

    // A map is named after its button.
    private static let gamesMaps: [(button: String, map: CityPicture.Map)] = [
        ("power", .power), ("fire", .fire), ("police", .police), ("crime", .crime), ("value", .value), ("people", .people), ("traffic", .traffic),
        ("pollution", .pollution),
    ]

    // Names the public services' buttons, and ends the window under the last.
    private func layOut() {
        // A mod's name can be too long for its button.
        Interface.whenResized(view, "services") { [weak self] _ in self?.layOut() }
        var bottom = view.bounds(named: "pollution", at: .zero).map { $0.y + $0.height } ?? 0
        for index in 0..<Self.mostServices {
            let button = "service\(index + 1)", services = city.definitions.publicServices
            view.setHidden(!services.indices.contains(index), named: button)
            guard services.indices.contains(index), let place = view.bounds(named: button, at: .zero) else { continue }
            view.setText(
                Interface.shortened(services[index].name, size: Interface.theme.textSizes.body, to: place.width - 8, theme: Interface.theme), named: button)
            bottom = place.y + place.height
        }
        view.setWindowSize(Vector2(x: view.windowSize.x, y: bottom + 12))
    }

    /// Releases its picture. Call before `CloseWindow`.
    func unload() { picture.unload() }

    private func choose(_ map: CityPicture.Map) {
        picture.map = map
        for each in maps {
            view.setSelected(each.map == map, named: each.button)
            if each.map == map { view.setText(view.text(named: each.button) ?? "", named: "shown") }
        }
        showResidents()
    }

    private func showResidents() {
        let reached = if case .service(let id)? = picture.map { gameText.string(DataText.residents, city.cover(of: id)) } else { "" }
        view.setText(reached, named: "residents")
    }

    /// Opens it, or closes it when it's on the screen.
    func toggle(in windows: WindowManager) {
        if isShown(in: windows) {
            windows.close(frame)
            return
        }
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event, let map = maps.first(where: { $0.button == name })?.map { choose(map) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    private func region(_ name: String, window: Rectangle) -> Rectangle {
        let content = WindowFrame.content(in: window)
        return view.bounds(named: name, at: Vector2(x: content.x, y: content.y)) ?? Rectangle()
    }

    /// Moves the city's view to the place under the pointer, when that's on this window's map.
    func update(_ city: CityView, bottom: Float, in windows: WindowManager) {
        guard isShown(in: windows), let window = windows.bounds(of: frame) else { return }
        let takesPress = windows.window(at: Interface.pointer) === frame
        picture.drag(city, over: region("map", window: window), bottom: bottom, takesPress: takesPress)
    }

    /// Redraws its map when the city has changed. Call before `BeginDrawing`.
    func refresh(in windows: WindowManager) {
        guard isShown(in: windows) else { return }
        picture.refresh()
        showResidents()
    }

    /// Draws the window, and the map and what its colours mean into their regions.
    func draw(in window: Rectangle, outlining city: CityView, bottom: Float) {
        frame.draw(in: window)
        picture.draw(in: region("map", window: window), outlining: city, bottom: bottom)
        let legend = region("legend", window: window)
        for (index, (color, meaning)) in Self.legend(of: picture.map).enumerated() {
            let y = legend.y + Float(index) * Self.line
            let box = Rectangle(x: legend.x, y: y, width: Self.swatch, height: Self.swatch)
            DrawRectangleRec(box, color)
            DrawRectangleLinesEx(box, 1, Interface.theme.border)
            guard let meaning else { continue }
            let size = Interface.theme.textSizes.tooltip
            Interface.theme.drawText(
                gameText.string(meaning), x: Int(legend.x + Self.swatch + 6), y: Int(y + (Self.swatch - Float(size)) / 2), size: size,
                color: Interface.theme.secondaryText)
        }
    }

    // The simulation's scores have no unit, so only the ends of the scale are named.
    private static func legend(of map: CityPicture.Map?) -> [(Color, DataText?)] {
        if map == .power { return [(Palette.dataPowered, .powered), (Palette.dataUnpowered, .noPower), (Palette.dataLine, .powerLine)] }
        let bands = Palette.dataBands
        return bands.indices.reversed().map { (bands[$0], $0 == bands.count - 1 ? .high : $0 == 0 ? .low : nil) }
    }
}
