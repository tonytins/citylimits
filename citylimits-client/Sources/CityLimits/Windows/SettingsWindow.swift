import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The settings, in a modal window with a page for each kind. A change applies at once through
/// `onChange`, as Restore Defaults does once it's confirmed. Closing the window calls `onClose`,
/// which writes them, so a crash later can't lose them.
@MainActor
final class SettingsWindow {
    // A setting's controls in the document are its name with "Label", "About", and each option's number.
    private struct Setting {
        let name: String
        let options: Int
        let get: (GameSettings) -> Int
        let set: (inout GameSettings, Int) -> Void

        var controls: [String] { [name + "Label", name + "About"] + (0..<options).map { "\(name)\($0)" } }
    }

    private enum Row {
        case heading(String)
        case setting(Setting)

        var controls: [String] {
            switch self {
            case .heading(let name): [name]
            case .setting(let setting): setting.controls
            }
        }
    }

    private static func toggle(_ name: String, _ path: WritableKeyPath<GameSettings, Bool>) -> Row {
        .setting(Setting(name: name, options: 2, get: { $0[keyPath: path] ? 1 : 0 }, set: { $0[keyPath: path] = $1 == 1 }))
    }

    // The one held down is the player's choice, even where the window is too small to show it.
    private static let interfaceSize = Setting(
        name: "interfaceSize", options: Interface.sizes.count,
        get: { settings in Interface.sizes.lastIndex { $0 <= settings.interfaceSize } ?? 0 }, set: { $0.interfaceSize = Interface.sizes[$1] })

    private static let kindsOfDisaster: [Row] = [
        toggle("fires", \.fires), toggle("floods", \.floods), toggle("earthquakes", \.earthquakes), toggle("meltdowns", \.meltdowns),
        toggle("airCrashes", \.airCrashes), toggle("shipwrecks", \.shipwrecks), toggle("tornadoes", \.tornadoes), toggle("monsters", \.monsters),
    ]
    private static let pages: [(name: String, rows: [Row])] = [
        ("gamePage", [
            .heading("savingHeading"),
            .setting(Setting(name: "autosave", options: 3, get: { $0.autosaveSlots }, set: { $0.autosaveSlots = $1 })),
            .heading("speedHeading"), toggle("slowForDisasters", \.slowForDisasters),
            .heading("tipsHeading"), toggle("tipWindow", \.tipWindow), toggle("tickerTips", \.tickerTips),
        ]),
        ("displayPage", [
            .heading("windowHeading"), toggle("fullscreen", \.fullscreen),
            .heading("interfaceHeading"), .setting(interfaceSize),
            .heading("mainMenuHeading"), toggle("movingSkyline", \.movingSkyline), toggle("skipIntro", \.skipIntro),
        ]),
        ("disastersPage", [.heading("randomHeading"), toggle("disasters", \.disasters), .heading("kindsHeading")] + kindsOfDisaster),
    ]

    let frame: WindowFrame
    private let confirm = ConfirmWindow()
    private let view = Interface.view("settings", fallbackSize: Vector2(x: 470, y: 408))
    private let modsPage: ModsPage
    private var modsFolder: ModsFolder?
    private var missingMods: MissingMods?
    private var stoppedScripts: [String: String] = [:]
    private var settings = GameSettings()
    var onChange: ((GameSettings) -> Void)?
    var onClose: ((GameSettings) -> Void)?

    init() {
        frame = Interface.frame(view, title: gameText.string(SettingsText.title))
        modsPage = ModsPage(view)
    }

    /// Opens it, with the mods missing from the city being played, if there's one, and why each script
    /// stopped in it was, by its mod's id.
    func open(_ keeper: SettingsKeeper, missing: MissingMods? = nil, stoppedScripts: [String: String] = [:], in windows: WindowManager) {
        settings = keeper.settings
        modsFolder = keeper.mods
        (missingMods, self.stoppedScripts) = (missing, stoppedScripts)
        modsPage.show(keeper.mods, off: settings.modsOff, missing: missing, stoppedScripts: stoppedScripts)
        view.setSelected(true, named: Self.pages[0].name)
        for page in Self.pages.map(\.name) + ["modsPage"] { view.scrollToTop(named: page + "Scroll") }
        showChoices()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested:
                windows.close(frame)
                onClose?(settings)
            case .view(.pressed(control: "restore")):
                askToRestore(in: windows)
            case .view(.pressed(control: let name)):
                if let mod = modsPage.removal(for: name) { askToRemove(mod, in: windows) } else { choose(name) }
            default:
                break
            }
        }
    }

    /// Call once a frame while it's open, after the window manager's update, which scrolls the pages.
    func refresh() {
        modsPage.refresh()
        for (option, size) in Interface.sizes.enumerated() {
            view.setDisabled(!Interface.fits(size, onScreen: GetScreenWidth(), GetScreenHeight()), named: "interfaceSize\(option)")
        }
    }

    private static let settings: [Setting] = pages.flatMap(\.rows).compactMap { if case .setting(let setting) = $0 { setting } else { nil } }

    private func choose(_ button: String) {
        if let (folder, isOn) = modsPage.choice(for: button), let modsFolder {
            if isOn { settings.modsOff.remove(folder) } else { settings.modsOff.insert(folder) }
            // Switching one off can break another that builds on it, so they're all looked at again.
            modsPage.show(modsFolder, off: settings.modsOff, missing: missingMods, stoppedScripts: stoppedScripts)
            onChange?(settings)
            return
        }
        for setting in Self.settings {
            guard let option = (0..<setting.options).first(where: { button == "\(setting.name)\($0)" }) else { continue }
            setting.set(&settings, option)
            showChoices()
            onChange?(settings)
            return
        }
    }

    private func askToRestore(in windows: WindowManager) {
        confirm.ask(
            gameText.string(SettingsText.restoreTitle), gameText.string(SettingsText.restoreQuestion),
            yes: gameText.string(SettingsText.restoreYes), no: gameText.string(ButtonText.cancel), in: windows
        ) { [unowned self] isSure in
            guard isSure else { return }
            settings = settings.withDefaults
            showChoices()
            onChange?(settings)
        }
    }

    private func askToRemove(_ mod: MissingMod, in windows: WindowManager) {
        confirm.ask(
            gameText.string(SettingsText.removeTitle, ModsPage.name(of: mod)), ModsPage.losses(of: mod),
            yes: gameText.string(SettingsText.removeYes), no: gameText.string(ButtonText.cancel), in: windows
        ) { [unowned self] isSure in
            guard isSure, let modsFolder else { return }
            missingMods?.remove(mod)
            modsPage.show(modsFolder, off: settings.modsOff, missing: missingMods, stoppedScripts: stoppedScripts)
        }
    }

    private func showChoices() {
        view.setDisabled(settings == settings.withDefaults, named: "restore")
        for setting in Self.settings {
            let chosen = setting.get(settings)
            for option in 0..<setting.options { view.setSelected(option == chosen, named: "\(setting.name)\(option)") }
        }
        // A disaster can't happen with Disasters off, whatever its own row says.
        for row in Self.kindsOfDisaster {
            for control in row.controls { view.setDisabled(!settings.disasters, named: control) }
        }
    }

    /// Adds it to a city's screen, with the question it asks.
    func add(to screen: CityScreen) {
        screen.add(frame, dims: true)
        screen.add(confirm.frame, dims: true, closesWithEscape: false)
    }
}
