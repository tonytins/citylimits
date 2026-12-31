import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Names a city that's about to be founded in a quarter of a region's land.
@MainActor
final class FoundWindow {
    let frame: WindowFrame
    private let view = Interface.view("foundcity", fallbackSize: Vector2(x: 300, y: 124))
    private var quarter = RegionLand.Quarter.northwest
    var onStart: ((String, RegionLand.Quarter) -> Void)?

    init() { frame = Interface.frame(view, title: gameText.string(RegionText.foundTitle)) }

    func open(for quarter: RegionLand.Quarter, in windows: WindowManager) {
        self.quarter = quarter
        if view.text(named: "name")?.isEmpty != false { view.setText(gameText.string(MenuText.gameName), named: "name") }
        windows.open(frame, at: view.middleOfScreen, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.submittedForm(form: "foundForm", texts: _)):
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
