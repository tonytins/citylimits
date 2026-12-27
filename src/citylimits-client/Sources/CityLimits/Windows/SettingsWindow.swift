import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The settings, in a modal window with a page for each kind. A change applies at once through
/// `onChange`, as Restore Defaults does once it's confirmed. Closing the window calls `onClose`,
/// which writes them, so a crash later can't lose them.
@MainActor
final class SettingsWindow {
    // One with more than two choices. Its buttons in the document are its name with each option's number.
    private struct Setting {
        let name: String
        let options: Int
        let get: (GameSettings) -> Int
        let set: (inout GameSettings, Int) -> Void
    }

    // One that's on or off, with a checkbox by its name, and what it does by that and "About".
    private typealias Toggle = (name: String, path: WritableKeyPath<GameSettings, Bool>)

    // The one held down is the player's choice, even where the window is too small to show it.
    private static let interfaceSize = Setting(
        name: "interfaceSize", options: Interface.sizes.count,
        get: { settings in Interface.sizes.lastIndex { $0 <= settings.interfaceSize } ?? 0 }, set: { $0.interfaceSize = Interface.sizes[$1] })

    private static let settings = [
        Setting(name: "autosave", options: 3, get: { $0.autosaveSlots }, set: { $0.autosaveSlots = $1 }), interfaceSize,
    ]
    private static let kindsOfDisaster: [Toggle] = [
        ("fires", \.fires), ("floods", \.floods), ("earthquakes", \.earthquakes), ("meltdowns", \.meltdowns),
        ("airCrashes", \.airCrashes), ("shipwrecks", \.shipwrecks), ("tornadoes", \.tornadoes), ("monsters", \.monsters),
    ]
    private static let toggles: [Toggle] = kindsOfDisaster + [
        ("slowForDisasters", \.slowForDisasters), ("tipWindow", \.tipWindow), ("tickerTips", \.tickerTips), ("fullscreen", \.fullscreen),
        ("slidingMenus", \.slidingMenus), ("movingSkyline", \.movingSkyline), ("skipIntro", \.skipIntro), ("disasters", \.disasters),
        ("mods", \.mods.mods), ("scripts", \.mods.scripts),
    ]
    private static let pages = ["gamePage", "displayPage", "disastersPage", "modsPage"]

    let frame: WindowFrame
    private let confirm = ConfirmWindow()
    private let modSettings = ModSettingsWindow()
    private let view = Interface.view("settings", fallbackSize: Vector2(x: 470, y: 408))
    private let modsPage: ModsPage
    private var modsFolder: ModsFolder?
    private var missingMods: MissingMods?
    private var stoppedScripts: [String: String] = [:]
    private var settings = GameSettings()
    private var wasFront = true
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
        modsPage.closeAll()
        showMods()
        view.setSelected(true, named: Self.pages[0])
        for page in Self.pages { view.scrollToTop(named: page + "Scroll") }
        showChoices()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested:
                windows.close(frame)
                onClose?(settings)
            case .view(.pressed(control: "restore")):
                askToRestore(in: windows)
            case .view(.pressed(control: "openMods")):
                modsPage.openFolder()
            case .view(.pressed(control: let name)):
                if let mod = modsPage.removal(for: name) {
                    askToRemove(mod, in: windows)
                } else if let mod = modsPage.settings(for: name) {
                    openSettings(of: mod, in: windows)
                } else if !modsPage.turn(name) {
                    choose(name)
                }
            case .view(.toggled(control: let name, let isOn)):
                switchTo(isOn, name)
            default:
                break
            }
        }
    }

    /// Call once a frame while it's open, after the window manager's update, which scrolls the pages.
    func refresh() {
        modsPage.refresh()
        // Mods may have come or gone while the player was in another program, such as the folder's.
        let isFront = IsWindowFocused()
        if isFront, !wasFront { showMods() }
        wasFront = isFront
        for (option, size) in Interface.sizes.enumerated() {
            view.setDisabled(!Interface.fits(size, onScreen: GetScreenWidth(), GetScreenHeight()), named: "interfaceSize\(option)")
        }
    }

    private func showMods() {
        guard let modsFolder else { return }
        modsPage.show(modsFolder, settings.mods, missing: missingMods, stoppedScripts: stoppedScripts)
    }

    private func switchTo(_ isOn: Bool, _ name: String) {
        if let folder = modsPage.mod(switchedBy: name) {
            if isOn { settings.mods.off.remove(folder) } else { settings.mods.off.insert(folder) }
        } else if let toggle = Self.toggles.first(where: { $0.name == name }) {
            settings[keyPath: toggle.path] = isOn
        }
        // Switching one mod off can break another that builds on it, so they're all looked at again.
        if view.isSelected(named: "modsPage") { showMods() }
        showChoices()
        onChange?(settings)
    }

    private func openSettings(of mod: InstalledMod, in windows: WindowManager) {
        guard let info = mod.info else { return }
        modSettings.open(info, values: settings.mods.picks[mod.folder] ?? [:], in: windows) { [unowned self] setting, value in
            settings.mods.pick(value, for: setting, in: mod.folder)
            onChange?(settings)
        }
    }

    private func choose(_ button: String) {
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
            guard isSure else { return }
            missingMods?.remove(mod)
            showMods()
        }
    }

    private func showChoices() {
        view.setDisabled(settings == settings.withDefaults, named: "restore")
        for setting in Self.settings {
            let chosen = setting.get(settings)
            for option in 0..<setting.options { view.setSelected(option == chosen, named: "\(setting.name)\(option)") }
        }
        for toggle in Self.toggles { view.setSelected(settings[keyPath: toggle.path], named: toggle.name) }
        // A disaster can't happen with Disasters off, whatever its own row says, nor a script run without mods.
        for kind in Self.kindsOfDisaster { setDisabled(!settings.disasters, kind.name) }
        setDisabled(!settings.mods.mods, "scripts")
    }

    private func setDisabled(_ isDisabled: Bool, _ toggle: String) {
        for control in [toggle, toggle + "About"] { view.setDisabled(isDisabled, named: control) }
    }

    /// Adds it to a city's screen, with the question it asks.
    func add(to screen: CityScreen) {
        screen.add(frame, dims: true)
        screen.add(modSettings.frame, dims: true)
        screen.add(confirm.frame, dims: true, closesWithEscape: false)
    }
}
