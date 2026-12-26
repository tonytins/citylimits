import CityLimitsContent
import CityLimitsCore
import CityLimitsScripts
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Playing a city: the city on its screen, with the rules of play around it. It saves with Ctrl+S
/// and autosaves, both held off while a disaster is under way; opens other cities; and asks before
/// leaving a city with unsaved changes. The editor is a session of its own beside this one.
@MainActor
final class PlaySession {
    /// How the player left the city.
    enum Leave {
        case toMenu
        case quit
        /// Opens another city, read from its file.
        case open(LoadedCity, file: URL?)
    }

    let screen: CityScreen
    private var city: CitySimulation { screen.city }
    private let gameMenu = GameMenuWindow()
    private let leaveWindow = LeaveWindow()
    private let settingsWindow = SettingsWindow()
    private let tipWindow: TipWindow
    private let load: LoadWindow
    private let settings: SettingsKeeper
    private let citiesFolder: URL
    private let exportsFolder: URL
    private let unsaved: UnsavedNote
    private let definitions: () -> CityDefinitions
    private var scripts: CityScripts?
    // FNN covers the city and its neighbours, for show, so its random numbers aren't the city's.
    private var cableDesk: RegionDesk
    private var newsRandom = SystemRandomNumberGenerator()
    // A player who leaves has chosen to, so the autosave isn't offered to them next time.
    private(set) var leaving: Leave? { didSet { forgetUnsaved() } }

    // The file Ctrl+S saves to, once the city has one, and the city as last saved, as a
    // snapshot, which later saves and leaving are compared with.
    private var cityFile: URL?
    private var savedCity: CitySnapshot?
    private var autosavedCity: CitySnapshot?
    private var autosave = Autosave()
    private var autosaveDue = false

    /// Plays a city: a new one, or one opened from `file`, which is then the file Ctrl+S saves to.
    init(
        city: CitySimulation, file: URL? = nil, assets: GameAssets, settings: SettingsKeeper, citiesFolder: URL, exportsFolder: URL, photosFolder: URL, unsaved: UnsavedNote,
        definitions: @escaping () -> CityDefinitions, words: TickerText
    ) {
        screen = CityScreen(city: city, assets: assets, speed: settings.settings.speed, words: words)
        screen.photosFolder = photosFolder
        tipWindow = TipWindow(assets: assets)
        load = LoadWindow(folders: [citiesFolder, GameContent.bundled.cities], definitions: definitions)
        self.settings = settings
        self.citiesFolder = citiesFolder
        self.exportsFolder = exportsFolder
        (self.unsaved, self.definitions) = (unsaved, definitions)
        cableDesk = RegionDesk(headlines: words.regionHeadlines)
        screen.add(gameMenu.frame, dims: true)
        screen.add(leaveWindow.frame, dims: true)
        settingsWindow.add(to: screen)
        screen.add(tipWindow.frame, dims: true)
        screen.add(load.frame, dims: true) { [unowned load] bounds in load.draw(in: bounds) }
        screen.cableNews = { [unowned self] in cableDesk.next(aroundAlone: self.city, random: &newsRandom) }
        screen.onEscape = { [unowned self] in gameMenu.open(in: screen.windows) }
        screen.onClosedByEscape = { [unowned self] frame in if frame === settingsWindow.frame { settings.save() } }
        screen.backUp = { [unowned self] goOn in backUp(then: goOn) }
        screen.findBackup = { [unowned self] in
            LoanBackup.find(in: self.citiesFolder, for: self.city).map { file in { [unowned self] in open(backup: file) } }
        }
        gameMenu.onChoice = { [unowned self] choice in choose(choice) }
        screen.offerConsole(isAlone: true) { [unowned self] command, answer in answer(self.city.perform(command)) }
        screen.slowsForDisasters = { [unowned settings] in settings.settings.slowForDisasters }
        screen.showsTips = { [unowned settings] in settings.settings.tickerTips }
        // The next start goes on from the last one read.
        tipWindow.onShow = { [unowned settings] number in settings.settings.nextTip = min(number + 1, GameSettings.tipNumbers.upperBound) }
        tipWindow.onChoice = { [unowned settings] shows in
            settings.settings.tipWindow = shows
            settings.save()
        }
        load.onOpen = { [unowned self] loaded, file in leaveOrAsk(.open(loaded, file: file)) }
        settingsWindow.onChange = { [unowned settings, unowned city] chosen in
            settings.settings = chosen
            city.perform(.setDisasters(chosen.randomDisasters))
        }
        settingsWindow.onClose = { [unowned settings] _ in settings.save() }
        settings.onProblem = { [unowned self] problem in tell(.settingsNotSavedTitle, problem) }
        city.perform(.setDisasters(settings.settings.randomDisasters))
        // A city copied out of a region has made-up neighbours again.
        city.neighbours.leaveRegion()
        if let file {
            cityFile = file
            savedCity = CitySnapshot(of: city)
            autosavedCity = savedCity
        }
        if let challenge = city.challenge, challenge.won == nil {
            screen.advise(gameText.string(AlertText.meetGoals, challenge.name, challenge.ends))
        }
        self.scripts = CityScripts(
            of: city, canAsk: true, onRun: { [unowned self] months in screen.runAhead(months: months) }
        ) { [unowned self] news in
            switch news {
            case .said(let line):
                gameLog.info("\(line)")
                screen.sayInConsole(line)
            case .stopped(let mod, let reason):
                let line = "\(mod.name)'s script was stopped: \(reason)"
                warn(line)
                screen.sayInConsole(line)
                advise(gameText.string(AlertText.scriptStopped, mod.name))
            case .headline(let mod, let text): screen.tellHeadline(text, of: mod.id)
            case .asked(_, let question): screen.tellOfQuestion(question)
            // The city has them, or the screen looks for itself, and nobody else needs to hear.
            case .ordered, .remembers, .window, .answered: break
            }
        }
        screen.listenToMods(ModTalk(
            windows: { [unowned self] in scripts?.windows ?? [:] },
            press: { [unowned self] button, mod in _ = scripts?.press(button, of: mod) },
            questions: { [unowned self] in scripts?.questions ?? [] },
            answer: { [unowned self] question, button in _ = scripts?.answer(question.id, of: question.mod, with: button) }))
    }

    /// Shows a tip over the city, and says whether it did: not when the player has turned them off,
    /// the mods in use leave none, or the city is a challenge, which has a briefing of its own.
    func showTip() -> Bool {
        let tips = screen.tips
        guard settings.settings.tipWindow, city.challenge == nil, !tips.isEmpty else { return false }
        tipWindow.open(tips, at: settings.settings.nextTip, in: screen.windows)
        return true
    }

    /// Puts a line from the game on the ticker, in yellow.
    func advise(_ text: String) { screen.advise(text) }

    /// Releases what the session drew with. Call before `CloseWindow`.
    func unload() {
        settings.settings.speed = screen.speed
        settings.onProblem = nil
        city.onStep = nil
        load.unload()
        screen.unload()
    }

    // MARK: Each frame

    func update() {
        let elapsed = GetFrameTime()
        screen.handleInput(elapsed)
        // What the player just did, before it can be saved.
        scripts?.catchUp()
        if screen.windows.isOpen(settingsWindow.frame) { settingsWindow.refresh() }
        if screen.takesKeys {
            // Ctrl+S saves, and Ctrl+O opens another city, with Command too.
            let isShortcut = ShortcutKeys.areHeld
            if isShortcut, IsKeyPressed(.s) { save(confirmed: false) }
            if isShortcut, IsKeyPressed(.o) { load.open(in: screen.windows) }
            screen.undoByKeys()
        }
        screen.run(elapsed)
        keepSaving(elapsed)
    }

    func draw() {
        screen.draw { load.refresh() }
    }

    // MARK: Saving and leaving

    private func choose(_ choice: GameMenuWindow.Choice) {
        switch choice {
        case .save: save(confirmed: false)
        case .load: load.open(in: screen.windows)
        case .export: export(confirmed: false)
        case .settings: settingsWindow.open(settings, missing: missingMods, stoppedScripts: scripts?.failures ?? [:], in: screen.windows)
        case .mainMenu: leaveOrAsk(.toMenu)
        case .quit: askToQuit()
        }
    }

    private var missingMods: MissingMods {
        MissingMods(find: { [unowned self] in city.missingMods }, isHeld: { [unowned self] in city.holdsSaving }) { [unowned self] mod in
            guard case .refused(let reason) = city.perform(.removeMod(mod.id)) else { return }
            advise(reason == .disasterUnderWay ? gameText.string(SettingsText.missingHeld) : reason.words)
        }
    }

    private var hasUnsavedChanges: Bool { savedCity == nil || CitySnapshot(of: city) != savedCity }

    /// Saves the city under its name. Saving over its own file is plain saving, an autosave's
    /// city counting as its own; replacing another city's file of the same name asks first. While
    /// a disaster is under way, it doesn't save at all, and a notice says so. `then` is done once
    /// the city is saved, and not if it isn't.
    private func save(confirmed: Bool, then: @escaping () -> Void = {}) {
        guard !noticeDisaster() else { return }
        guard let name = CityFiles.fileName(for: city.name) else {
            tell(.notSavedTitle, gameText.string(AlertText.badFileName, city.name))
            return
        }
        let file = citiesFolder.appendingPathComponent(name)
        let own: URL? = cityFile.flatMap { opened in
            if opened.pathExtension.lowercased() == MicropolisImport.fileExtension { return nil }
            guard Autosave.isAutosave(opened) else { return opened }
            // The file an autosave is named after may be another city's.
            let beside = Autosave.cityFile(for: opened)
            return CityFiles.isCity(city, in: beside) ? beside : nil
        }
        if !confirmed, FileManager.default.fileExists(atPath: file.path), file.standardizedFileURL != own?.standardizedFileURL {
            screen.confirm.ask(
                gameText.string(AlertText.replaceCityTitle), gameText.string(AlertText.replaceCity, name),
                yes: gameText.string(ButtonText.replace), no: gameText.string(ButtonText.cancel), in: screen.windows
            ) { [unowned self] isYes in
                if isYes { save(confirmed: true, then: then) }
            }
            return
        }
        let snapshot = CitySnapshot(of: city)
        let kept: URL?
        do throws(FormatError) {
            kept = try CityFiles.write(city, to: file)
        } catch {
            warn(error.message)
            tell(.notSavedTitle, error.message)
            return
        }
        (cityFile, savedCity, autosavedCity) = (file, snapshot, snapshot)
        forgetUnsaved()
        if let kept {
            gameLog.info("\(name) couldn't be read before it was replaced, and is kept as \(kept.path)")
            screen.advise(gameText.string(AlertText.savedKeepingOld, city.name, name, CityFiles.oldSavesFolder))
        } else {
            screen.advise(gameText.string(AlertText.saved, city.name, name))
        }
        then()
    }

    // What the player asked for wasn't done, and it could cost them the city, so it isn't left to
    // the ticker.
    private func tell(_ title: AlertText, _ problem: String) {
        screen.view.cancelStroke()
        screen.notice.show(gameText.string(title), problem, in: screen.windows)
    }

    // Says a city isn't written while a disaster is under way. False when there's none.
    private func noticeDisaster() -> Bool {
        guard city.holdsSaving else { return false }
        screen.notice.show(
            gameText.string(AlertText.notSavedTitle), gameText.string(AlertText.notSavedDuringDisaster), in: screen.windows)
        return true
    }

    /// Writes the city as Micropolis opens it, to the exports folder, asking before it replaces
    /// one there. It isn't a save: the file leaves out what Micropolis has no place for.
    /// A disaster holds it off as it does a save.
    private func export(confirmed: Bool) {
        guard !noticeDisaster() else { return }
        guard let name = CityFiles.fileName(for: city.name, extension: MicropolisImport.fileExtension) else {
            tell(.notExportedTitle, gameText.string(AlertText.badFileName, city.name))
            return
        }
        let file = exportsFolder.appendingPathComponent(name)
        if !confirmed, FileManager.default.fileExists(atPath: file.path) {
            screen.confirm.ask(
                gameText.string(AlertText.replaceExportTitle), gameText.string(AlertText.replaceExport, name),
                yes: gameText.string(ButtonText.replace), no: gameText.string(ButtonText.cancel), in: screen.windows
            ) { [unowned self] isYes in
                if isYes { export(confirmed: true) }
            }
            return
        }
        do throws(FormatError) {
            try CityFiles.write(city, to: file)
        } catch {
            warn(error.message)
            tell(.notExportedTitle, error.message)
            return
        }
        gameLog.info("Exported \(city.name) to \(file.path)")
        screen.advise(gameText.string(AlertText.exported, city.name, name))
    }

    // Counts play towards the next autosave, which waits out a disaster without a word: only a
    // player who tries to save is told that saving is held off.
    private func keepSaving(_ elapsed: Float) {
        let slots = settings.settings.autosaveSlots
        guard slots > 0 else { return }
        if autosave.advance(Double(elapsed), held: screen.windows.hasModal) { autosaveDue = true }
        guard autosaveDue, !city.holdsSaving else { return }
        autosaveDue = false
        autosaveNow(slots: slots)
    }

    // An autosave is a save beside the city's own, written only when the city has changed since it
    // was last saved either way. It doesn't count as the player saving, so leaving still asks.
    private func autosaveNow(slots: Int) {
        let snapshot = CitySnapshot(of: city)
        guard snapshot != savedCity, snapshot != autosavedCity else { return }
        let file: URL
        let kept: URL?
        do throws(FormatError) {
            file = try Autosave.nextFile(in: citiesFolder, for: city, slots: slots)
            kept = try CityFiles.write(city, to: file)
        } catch {
            warn("Autosave failed: \(error.message)")
            tell(.autosaveFailed, error.message)
            return
        }
        autosavedCity = snapshot
        do throws(FormatError) { try unsaved.write(file) } catch { warn(error.message) }
        if kept != nil {
            screen.advise(gameText.string(AlertText.savedKeepingOld, city.name, file.lastPathComponent, CityFiles.oldSavesFolder))
        } else {
            screen.advise(gameText.string(AlertText.autosaved, city.name))
        }
    }

    // Keeps the city as it is before its first loan, whatever the autosave settings, and then goes
    // on. When it can't be kept, the player decides whether to go on without. It doesn't count as
    // the player saving, so leaving still asks.
    private func backUp(then goOn: @escaping () -> Void) {
        do throws(FormatError) {
            let file = try LoanBackup.file(in: citiesFolder, for: city)
            if let kept = try CityFiles.write(city, to: file) { gameLog.info("\(file.lastPathComponent) couldn't be read before it was replaced, and is kept as \(kept.path)") }
        } catch {
            warn("Backup failed: \(error.message)")
            screen.confirm.ask(
                gameText.string(AlertText.notBackedUpTitle), gameText.string(AlertText.notBackedUp, error.message),
                yes: gameText.string(AlertText.borrowAnyway), no: gameText.string(ButtonText.cancel), in: screen.windows
            ) { isYes in
                if isYes { goOn() }
            }
            return
        }
        screen.advise(gameText.string(AlertText.backedUp, city.name))
        goOn()
    }

    private func open(backup file: URL) {
        do throws(FormatError) {
            leaveOrAsk(.open(try CityFiles.read(file, definitions: definitions()), file: file))
        } catch {
            warn(error.message)
            tell(.backupNotOpenedTitle, error.message)
        }
    }

    private func forgetUnsaved() {
        do throws(FormatError) { try unsaved.remove() } catch { warn(error.message) }
    }

    /// Asks before the game quits, as when the window's close button is pressed.
    func askToQuit() {
        if hasUnsavedChanges { return leaveOrAsk(.quit) }
        screen.view.cancelStroke()
        leaveWindow.askToQuit(in: screen.windows) { [unowned self] in leaving = .quit }
    }

    // Leaving a city with changes since its last save asks whether to save it first. One that
    // can't be saved, as during a disaster, can only be left as it is.
    private func leaveOrAsk(_ leave: Leave) {
        guard hasUnsavedChanges else {
            leaving = leave
            return
        }
        let (title, destination): (String, LeaveWindow.Destination) = switch leave {
        case .toMenu: (gameText.string(AlertText.leaveForMenu, city.name), .elsewhere)
        case .quit: (gameText.string(AlertText.quitTitle), .quit)
        case .open(let loaded, _) where loaded.city.id == city.id: (gameText.string(AlertText.leaveForEarlier, city.name), .elsewhere)
        case .open(let loaded, _): (gameText.string(AlertText.leaveForCity, city.name, loaded.city.name), .elsewhere)
        }
        let isHeld = city.holdsSaving
        screen.view.cancelStroke()
        leaveWindow.ask(
            title, isHeld ? gameText.string(AlertText.unsavedDuringDisaster) : gameText.string(AlertText.hasChanges, city.name),
            to: destination, in: screen.windows,
            save: isHeld ? nil : { [unowned self] in save(confirmed: false) { [unowned self] in leaving = leave } }
        ) { [unowned self] in leaving = leave }
    }
}
