import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// What a city outside a region calls its mayor: `Mayor Ann`, or `Mayor` for one with no name.
enum MayorTitle {
    static func of(_ name: String?) -> String {
        name.map { gameText.string(RegionText.mayor, RegionRole.withoutIcons($0)) } ?? gameText.string(CityPanelText.mayor)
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
            case .view(.pressed(control: "ok")):
                name(in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
                name(in: windows)
            default:
                break
            }
        }
        view.textField(named: "mayor")?.setFocused(true)
    }

    /// Says what's wrong with the name, if anything, and takes Enter in a blank field, which Hudini
    /// doesn't submit. Call each frame while it's open.
    func refresh(in windows: WindowManager) {
        let typed = MayorTitle.typed(view.text(named: "mayor"))
        if typed.name == nil, IsKeyPressed(.enter), view.textField(named: "mayor")?.isFocused == true { return name(in: windows) }
        let isValid = typed.isValid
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
