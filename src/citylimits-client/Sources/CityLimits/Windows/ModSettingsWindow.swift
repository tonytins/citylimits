import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// What the player picks about one mod (`Interface/modsettings.uix`), in a modal window over the settings. A pick
/// applies at once, through `onPick`.
@MainActor
final class ModSettingsWindow {
    let frame: WindowFrame
    private let view = Interface.view("modsettings", fallbackSize: Vector2(x: 440, y: 200))
    private var settings: [ModSetting] = []
    private var onPick: ((ModSetting, String) -> Void)?

    init() { frame = Interface.frame(view) }

    /// Opens it on a mod, with what each of its settings is, by its id.
    func open(_ mod: ModManifest, values: [String: String], in windows: WindowManager, onPick: @escaping (ModSetting, String) -> Void) {
        (settings, self.onPick) = (mod.settings, onPick)
        frame.title = mod.name
        for index in 0..<ModSetting.mostPerMod {
            let setting = settings.indices.contains(index) ? settings[index] : nil
            view.setHidden(setting == nil, named: "setting\(index)")
            view.setHidden(setting?.isSwitch != true, named: "switch\(index)")
            view.setHidden(setting?.isSwitch != false, named: "choice\(index)")
            view.setHidden(setting?.description == nil, named: "about\(index)")
            guard let setting else { continue }
            let value = setting.value(picked: values[setting.id])
            view.setText(setting.description ?? "", named: "about\(index)")
            if setting.isSwitch {
                view.setText(setting.name, named: "switch\(index)")
                view.setSelected(value == ModSetting.on, named: "switch\(index)")
            } else {
                view.setText(setting.name, named: "name\(index)")
                view.setRows(setting.options.map { PopupRow(name: $0.id, title: $0.name) }, named: "pick\(index)")
                view.setPicked(value, named: "pick\(index)")
            }
        }
        view.fitHeight()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested: windows.close(frame)
            case .view(.toggled(control: let name, isOn: let isOn)): pick(isOn ? ModSetting.on : ModSetting.off, "switch", name)
            case .view(.selected(control: let name, index: _, item: .some(let option))): pick(option, "pick", name)
            default: break
            }
        }
    }

    private func pick(_ value: String, _ part: String, _ control: String) {
        guard let index = settings.indices.first(where: { control == "\(part)\($0)" }) else { return }
        onPick?(settings[index], value)
    }
}
