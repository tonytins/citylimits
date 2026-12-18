import Hudini
import Raylib

/// The switch between the region and the city in it (`Interface/regionswitch.uix`), in the same
/// place over both: the left end of the strip the tools are on, on top of the bar.
@MainActor
final class RegionSwitch {
    private let view = Interface.view("regionswitch", fallbackSize: Vector2(x: 160, y: 38))

    /// Told which side the player pressed: the region, or else the city.
    var onPick: ((_ region: Bool) -> Void)?

    /// How much of the screen its strip takes.
    var height: Float { view.windowSize.y }

    /// Shows which side is on the screen, and whether there's a city to go to.
    func show(region: Bool, hasCity: Bool) {
        view.setSelected(region, named: "region")
        view.setSelected(!region, named: "city")
        view.setDisabled(!hasCity, named: "city")
    }

    private func origin(bottom: Float) -> Vector2 { Vector2(x: 0, y: bottom - height) }

    /// Answers a press. `bottom` is where the strip ends.
    func update(bottom: Float) {
        for case .pressed(let name) in view.update(at: origin(bottom: bottom)) { onPick?(name == "region") }
    }

    /// Its controls, for the screen's snapshot.
    func snapshot(bottom: Float) -> [ControlSnapshot] { view.snapshot(at: origin(bottom: bottom)) }

    func draw(bottom: Float) { view.draw(at: origin(bottom: bottom)) }

    /// Draws it with a strip of its own, where there are no tools.
    func drawAlone(bottom: Float) {
        Interface.drawStrip(top: bottom - height, height: height)
        draw(bottom: bottom)
    }
}
