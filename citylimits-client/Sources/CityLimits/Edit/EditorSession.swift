import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Editing a scenario: its city on the screen, built on for free, with the editor's rules around
/// it. It opens paused; playing tests the scenario as a challenge on the city as it stands, and
/// the Escape menu resets the test or starts over. Ctrl+S saves the scenario with its city beside
/// it, the city panel's Edit Scenario opens its details, and it never autosaves or opens another
/// city. Playing is a session of its own beside this one.
@MainActor
final class EditorSession {
    enum Leave {
        case toMenu
        case quit
    }

    private(set) var screen: CityScreen
    let edit: ScenarioEdit
    private let assets: GameAssets
    private let settings: SettingsKeeper
    private let menu = EditorMenuWindow()
    private let leaveWindow = LeaveWindow()
    private let settingsWindow = SettingsWindow()
    private let details = ScenarioDetailsWindow()
    private(set) var leaving: Leave?

    private var city: CitySimulation { screen.city }

    /// Edits a scenario, starting from the city `edit.openCity()` gave.
    init(edit: ScenarioEdit, city: CitySimulation, assets: GameAssets, settings: SettingsKeeper) {
        self.edit = edit
        self.assets = assets
        self.settings = settings
        screen = CityScreen(city: city, assets: assets, speed: .paused, words: gameText.ticker())
        menu.onChoice = { [unowned self] choice in choose(choice) }
        settingsWindow.onChange = { [unowned self] chosen in
            settings.settings = chosen
            // The city on the screen now, which a reset or a fresh start replaces.
            self.city.perform(.setDisasters(chosen.randomDisasters))
        }
        settingsWindow.onClose = { [unowned settings] _ in settings.save() }
        details.onApply = { [unowned self] chosen in apply(chosen) }
        attach()
        screen.advise(gameText.string(EditorText.opened, edit.scenario.name))
        for note in edit.notes { screen.advise(note) }
    }

    // Puts the editor's windows and rules on the screen, which is new after a reset.
    private func attach() {
        screen.leaveOutAdvisors()
        screen.add(menu.frame, dims: true)
        screen.add(leaveWindow.frame, dims: true)
        settingsWindow.add(to: screen)
        screen.add(details.frame, dims: true)
        screen.onEscape = { [unowned self] in menu.open(testing: edit.isTesting, in: screen.windows) }
        screen.onSettings = { [unowned self] in settingsWindow.open(settings, in: screen.windows) }
        screen.onClosedByEscape = { [unowned self] frame in if frame === settingsWindow.frame { settings.save() } }
        screen.isTyping = { [unowned self] in details.isTyping }
        screen.cityPanel.onEditScenario = { [unowned self] in
            guard !edit.isTesting else { return }
            details.open(edit.scenario, canMoveStart: edit.canMoveStart(city), in: screen.windows)
        }
        settings.onProblem = { [unowned self] problem in tell(.settingsNotSavedTitle, problem) }
        city.perform(.setDisasters(settings.settings.randomDisasters))
        refreshDraft()
    }

    // The city panel shows the scenario as a challenge not yet begun, until a test begins one.
    private func refreshDraft() {
        screen.cityPanel.draft = edit.isTesting ? nil : Challenge.begin(edit.scenario, on: city)
    }

    /// Releases what the session drew with. Call before `CloseWindow`.
    func unload() {
        settings.onProblem = nil
        screen.unload()
    }

    // MARK: Each frame

    func update() {
        let elapsed = GetFrameTime()
        screen.barName = edit.isTesting ? gameText.string(EditorText.testingBar, city.name) : gameText.string(EditorText.editingBar, city.name)
        screen.handleInput(elapsed)
        if screen.windows.isOpen(settingsWindow.frame) { settingsWindow.refresh(in: screen.windows) }
        if screen.takesKeys {
            let control = IsKeyDown(.leftControl) || IsKeyDown(.rightControl)
            if control, IsKeyPressed(.s) { save(confirmed: false) }
            if control, IsKeyPressed(.o) { screen.advise(gameText.string(EditorText.noOtherCity)) }
        }
        // Playing tests the scenario, from the city as it stands.
        if screen.speed != .paused, !edit.isTesting, !screen.windows.hasModal { beginTest() }
        screen.run(elapsed)
    }

    func draw() { screen.draw() }

    private func beginTest() {
        screen.view.cancelStroke()
        edit.beginTest(city)
        refreshDraft()
        screen.advise(gameText.string(EditorText.testBegan, edit.scenario.name))
    }

    // MARK: The menu

    private func choose(_ choice: EditorMenuWindow.Choice) {
        switch choice {
        case .save:
            save(confirmed: false)
        case .reset:
            guard edit.isTesting else { return }
            screen.confirm.ask(
                gameText.string(EditorText.resetTitle), gameText.string(EditorText.resetWarning),
                yes: gameText.string(EditorText.reset), no: gameText.string(ButtonText.stay), in: screen.windows
            ) { [unowned self] isYes in
                if isYes { reopen("reset the test", saying: .didReset) { () throws(FormatError) in try edit.endTest() } }
            }
        case .startOver:
            screen.confirm.ask(
                gameText.string(EditorText.startOverTitle, edit.scenario.name), gameText.string(EditorText.startOverWarning),
                yes: gameText.string(EditorText.startOver), no: gameText.string(ButtonText.stay), in: screen.windows
            ) { [unowned self] isYes in
                if isYes { reopen("started over", saying: .didStartOver) { () throws(FormatError) in try edit.openCity() } }
            }
        case .settings:
            settingsWindow.open(settings, in: screen.windows)
        case .mainMenu:
            leaveOrAsk(.toMenu)
        case .quit:
            askToQuit()
        }
    }

    // Puts another city on the screen, looked at from where the last one was.
    private func reopen(_ what: String, saying done: EditorText, _ open: () throws(FormatError) -> CitySimulation) {
        let opened: CitySimulation
        do throws(FormatError) {
            opened = try open()
        } catch {
            warn("Editing \(edit.scenario.name): couldn't have \(what): \(error.message)")
            screen.advise(error.message)
            return
        }
        let old = screen
        old.unload()
        screen = CityScreen(city: opened, assets: assets, speed: .paused, words: gameText.ticker())
        screen.look(as: old.look)
        attach()
        screen.advise(gameText.string(done, edit.scenario.name))
    }

    // MARK: Details, saving, and leaving

    private func apply(_ chosen: ScenarioDetails) -> String? {
        do throws(FormatError) {
            let changed = try edit.change(chosen, city: city)
            edit.accept(changed, city: city)
            refreshDraft()
            return nil
        } catch {
            return error.message
        }
    }

    /// Saves the scenario, its city with it, to the player's scenarios folder. Saving over
    /// its own file is plain saving; replacing another scenario of the same name asks first.
    /// `then` is done once it's saved, and not if it isn't.
    private func save(confirmed: Bool, then: @escaping () -> Void = {}) {
        guard !edit.isTesting else {
            tell(.notSavedTitle, gameText.string(EditorText.notWhileTesting))
            return
        }
        let path: URL
        do throws(FormatError) {
            path = try edit.savePath()
        } catch {
            tell(.notSavedTitle, error.message)
            return
        }
        if !confirmed, FileManager.default.fileExists(atPath: path.path), path.standardizedFileURL != edit.file.standardizedFileURL {
            screen.confirm.ask(
                gameText.string(EditorText.replaceTitle), gameText.string(EditorText.replace, path.lastPathComponent),
                yes: gameText.string(ButtonText.replace), no: gameText.string(ButtonText.cancel), in: screen.windows
            ) { [unowned self] isYes in
                if isYes { save(confirmed: true, then: then) }
            }
            return
        }
        let kept: URL?
        do throws(FormatError) {
            kept = try edit.save(city)
        } catch {
            warn(error.message)
            tell(.notSavedTitle, error.message)
            return
        }
        refreshDraft()
        if kept != nil {
            screen.advise(gameText.string(AlertText.savedKeepingOld, edit.scenario.name, edit.file.lastPathComponent, CityFiles.oldSavesFolder))
        } else {
            screen.advise(gameText.string(AlertText.saved, edit.scenario.name, edit.file.lastPathComponent))
        }
        then()
    }

    private func tell(_ title: AlertText, _ problem: String) {
        screen.view.cancelStroke()
        screen.notice.show(gameText.string(title), problem, in: screen.windows)
    }

    /// Asks before the game quits, as when the window's close button is pressed.
    func askToQuit() {
        if edit.hasChanges(city) { return leaveOrAsk(.quit) }
        screen.view.cancelStroke()
        leaveWindow.askToQuit(in: screen.windows) { [unowned self] in leaving = .quit }
    }

    // Leaving with changes since the last save asks whether to save first. A test has to be reset
    // before that, so during one it can only be left.
    private func leaveOrAsk(_ leave: Leave) {
        guard edit.hasChanges(city) else {
            leaving = leave
            return
        }
        let name = edit.scenario.name
        screen.view.cancelStroke()
        leaveWindow.ask(
            leave == .quit ? gameText.string(AlertText.quitTitle) : gameText.string(AlertText.leaveForMenu, name),
            edit.isTesting
                ? gameText.string(AlertText.unsaved) + " " + gameText.string(EditorText.notWhileTesting) : gameText.string(AlertText.hasChanges, name),
            to: leave == .quit ? .quit : .elsewhere, in: screen.windows,
            save: edit.isTesting ? nil : { [unowned self] in save(confirmed: false) { [unowned self] in leaving = leave } }
        ) { [unowned self] in leaving = leave }
    }
}
