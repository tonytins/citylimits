import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// What a city outside a region calls its mayor: `Mayor Ann`, or `Mayor` for one with no name.
enum MayorTitle {
    static func of(_ name: String?) -> String {
        name.map { gameText.string(RegionText.mayor, RegionRole.withoutIcons($0)) } ?? gameText.string(CityPanelText.mayor)
    }

    /// A mayor's name alone, as a file keeps it: with no title, and none of the icons a player may have typed. Nil
    /// when that leaves nothing.
    static func plain(_ name: String) -> String? {
        let name = RegionRole.withoutIcons(name).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// A name typed for a mayor: nil when it's blank, and false when it can't be one.
    static func typed(_ text: String?) -> (name: String?, isValid: Bool) {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return (nil, true) }
        return (trimmed, CitySimulation.isValidName(trimmed))
    }
}

/// Names the mayor of a city outside a region, in a modal window over the city panel. A blank
/// name takes the name away. `onNamed` hears of a name the city took.
@MainActor
final class MayorWindow {
    let frame: WindowFrame
    private let view = Interface.view("mayor", fallbackSize: Vector2(x: 300, y: 124))
    private let orders: CityOrders
    var onNamed: ((String) -> Void)?

    init(orders: CityOrders) {
        self.orders = orders
        frame = WindowFrame(view: view, title: gameText.string(CityPanelText.mayor))
    }

    func open(in windows: WindowManager) {
        view.setText(orders.city.mayor ?? "", named: "mayor")
        view.setText("", named: "problem")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "cancel")):
                windows.close(frame)
            // A blank name submits too, and takes the name away.
            case .view(.submittedForm(form: "mayorForm", texts: _)):
                name(in: windows)
            default:
                break
            }
        }
        view.textField(named: "mayor")?.setFocused(true)
    }

    /// Says what's wrong with the name, if anything. Call each frame while it's open.
    func refresh() {
        let isValid = MayorTitle.typed(view.text(named: "mayor")).isValid
        view.setText(isValid ? "" : gameText.string(CityPanelText.mayorLength, CitySimulation.maxNameLength), named: "problem")
        view.setDisabled(!isValid, named: "ok")
    }

    private func name(in windows: WindowManager) {
        let typed = MayorTitle.typed(view.text(named: "mayor"))
        guard typed.isValid else { return }
        windows.close(frame)
        orders.give(.setMayor(typed.name)) { [weak self] result in
            if result?.wasTaken == true, let name = typed.name { self?.onNamed?(name) }
        }
    }
}
