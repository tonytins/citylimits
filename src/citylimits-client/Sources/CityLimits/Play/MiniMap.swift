import CityLimitsCore
import Hudini
import Raylib

/// The mini map in the bottom-right corner (`Interface/minimap.uix`): the whole city, with what the
/// main view shows outlined. A press or a drag on it moves the view there.
@MainActor
final class MiniMap {
    private static let margin: Float = 8

    private let picture: CityPicture
    private let view = Interface.view("minimap", fallbackSize: Vector2(x: 128, y: 108))

    /// The mini map of `city`. Call after `InitWindow`.
    init(city: CitySimulation) { picture = CityPicture(city: city, pixelsPerTile: 1) }

    /// Releases its picture. Call before `CloseWindow`.
    func unload() { picture.unload() }

    /// How much room there is beside the bar.
    var sideRoom: () -> Float = { 0 }

    /// Where it is: in the screen's corner when there's room beside the bar, or over the tools, whose top is at `bottom`.
    func bounds(bottom: Float) -> Rectangle {
        let size = view.windowSize
        let floor = sideRoom() >= size.x + Self.margin * 2 ? Interface.screen.y : bottom
        return Rectangle(x: Interface.screen.x - size.x - Self.margin, y: floor - size.y - Self.margin, width: size.x, height: size.y)
    }

    private func map(bottom: Float) -> Rectangle {
        let panel = bounds(bottom: bottom)
        return view.bounds(named: "map", at: Vector2(x: panel.x, y: panel.y)) ?? Rectangle()
    }

    /// Moves the view to the place under the pointer. `takesPress` is whether a press here is for it.
    func update(_ city: CityView, bottom: Float, takesPress: Bool) {
        picture.drag(city, over: map(bottom: bottom), bottom: bottom, takesPress: takesPress)
    }

    /// Its controls, for the screen's snapshot.
    func snapshot(bottom: Float) -> [ControlSnapshot] {
        let panel = bounds(bottom: bottom)
        return view.snapshot(at: Vector2(x: panel.x, y: panel.y))
    }

    /// Redraws its picture when the city has changed. Call before `BeginDrawing`.
    func refresh() { picture.refresh() }

    func draw(_ city: CityView, bottom: Float) {
        let panel = bounds(bottom: bottom)
        Interface.theme.fillRectangle(panel, Interface.theme.panel)
        Interface.theme.outlineRectangle(panel, Interface.theme.border)
        picture.draw(in: map(bottom: bottom), outlining: city, bottom: bottom)
    }
}
