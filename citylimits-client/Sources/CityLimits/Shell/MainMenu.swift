import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Where things go on the main menu in a window of a given size: the game's name and the options
/// down the left, and the tower on the right.
struct MainMenuLayout {
    let width: Float
    let height: Float
    /// How far to the right of its place it all is, while it's towed in.
    var offset: Float = 0

    // A smaller window has smaller text, closer together.
    private var isRoomy: Bool { width >= 1000 && height >= 700 }
    var titleSize: Int { isRoomy ? 60 : 44 }
    var optionSize: Int { isRoomy ? 24 : 20 }
    private var spacing: Float { isRoomy ? 48 : 38 }

    var left: Float { (width * 0.08 + offset).rounded() }
    var titleTop: Float { (height * 0.14).rounded() }

    /// The top of the text of the option at `index`.
    func optionTop(_ index: Int) -> Float { titleTop + (isRoomy ? 112 : 80) + Float(index) * spacing }

    /// What a click on an option may land on: its text, `textWidth` wide, and the space around it.
    func optionBounds(_ index: Int, textWidth: Float) -> Rectangle {
        let margin = (spacing - Float(optionSize)) / 2
        return Rectangle(x: left - margin, y: optionTop(index) - margin, width: textWidth + margin * 2, height: spacing)
    }

    /// Where the tower's drawing goes, as wide as `shape` (its width over its height) makes it. Its
    /// foot is below the window, behind the rooftops.
    func tower(shape: Float) -> Rectangle {
        let scaled = Skyline.scale(width: width, height: height) * Skyline.designHeight
        let towerHeight = scaled * 0.92
        return Rectangle(
            x: width * 0.74 + offset - towerHeight * shape / 2, y: height + scaled * 0.05 - towerHeight, width: towerHeight * shape, height: towerHeight)
    }
}

/// The main menu: the game's name over New Game, Load Game, Scenarios, Online, Photo Album,
/// Settings, About, and Quit, and a tower over the skyline that scrolls by behind them. Its windows open
/// over it.
@MainActor
final class MainMenu {
    enum Choice {
        case newCity(NewCityChoice)
        case newScenario(name: String)
        case loadCity(LoadedCity, file: URL?)
        case playChallenge(CitySimulation)
        case editScenario(ScenarioEdit, city: CitySimulation)
        case hostRegion(OwnRegion, port: Int)
        case shapeRegion(RegionToShape)
        case joinRegion(JoinRequest)
        case quit
    }

    /// The saved cities and the challenges there are to open.
    struct Found: Sendable {
        let cities: [SavedCitySummary]
        let challenges: [(file: URL, scenario: Scenario?, problem: String?)]
    }

    private enum Item: CaseIterable {
        case newGame, loadGame, scenarios, online, photoAlbum, settings, about, quit

        var title: String {
            switch self {
            case .newGame: gameText.string(MenuText.newGame)
            case .loadGame: gameText.string(MenuText.loadGame)
            case .scenarios: gameText.string(MenuText.scenarios)
            case .online: gameText.string(MenuText.online)
            case .photoAlbum: gameText.string(PhotoText.album)
            case .settings: gameText.string(MenuText.settings)
            case .about: gameText.string(MenuText.about)
            case .quit: gameText.string(MenuText.quit)
            }
        }
    }

    private let assets: GameAssets
    private let skyline: Skyline
    private let title = gameText.string(MenuText.gameName)
    // The theme's font is loaded for smaller text than the title.
    private let titleFont: Font?
    private let version: String
    private let settings: SettingsKeeper
    private let windows = WindowManager()
    private lazy var wholeWindows = WholeWindows(windows)
    private let newCity = NewCityWindow()
    private let newScenario = NewCityWindow()
    private let notice = NoticeWindow()
    private let confirm = ConfirmWindow()
    private let scenariosFolder: URL
    private let settingsWindow = SettingsWindow()
    private let album: AlbumWindow
    private let about: AboutWindow
    private let load: LoadWindow
    private let scenarios: ScenarioWindow
    private let regions: RegionsKeeper
    private let online: OnlineWindow
    private let installed: () -> (definitions: CityDefinitions, problems: [String])
    private var choice: Choice?
    // What brings the menu in, and the phrases that are left on the rooftops afterwards.
    private var tow: Tow?
    private var phrases: LoadingPhrases?
    private var helicopter = NewsHelicopter()
    // Told once the menu is in, before anything is asked.
    private var tellsOfReset: Bool
    // Asked about once the menu is in.
    private var unsaved: (note: UnsavedNote, autosave: SavedCitySummary)?

    /// A menu that loads cities from `load` and lists challenges from `scenarios`.
    init(
        assets: GameAssets, skyline: Skyline, version: String, settings: SettingsKeeper, load: LoadWindow, scenarios: ScenarioWindow, scenariosFolder: URL, regions: RegionsKeeper, regionsFolder: URL, photosFolder: URL,
        installed: @escaping () -> (definitions: CityDefinitions, problems: [String])
    ) {
        self.assets = assets
        self.skyline = skyline
        titleFont = Interface.font(for: title, size: 64)
        self.scenariosFolder = scenariosFolder
        self.version = version
        self.installed = installed
        self.settings = settings
        tellsOfReset = settings.wasReset
        self.load = load
        album = AlbumWindow(folder: photosFolder)
        about = AboutWindow(version: version, assets: assets)
        self.scenarios = scenarios
        self.regions = regions
        online = OnlineWindow(regions: regions, folder: regionsFolder, installed: installed)
        online.onJoin = { [unowned self] request in choice = .joinRegion(request) }
        online.onShape = { [unowned self] region in choice = .shapeRegion(region) }
        online.onHost = { [unowned self] region, port in choice = .hostRegion(region, port: port) }
        newCity.onStart = { [unowned self] chosen in choice = .newCity(chosen) }
        load.onOpen = { [unowned self] loaded, file in choice = .loadCity(loaded, file: file) }
        scenarios.onPlay = { [unowned self] city in choice = .playChallenge(city) }
        scenarios.onNew = { [unowned self] in newScenario.openForScenario(in: windows) }
        scenarios.onEdit = { [unowned self] file in
            startEditing(failing: .couldNotOpen) { () throws(FormatError) in try ScenarioEdit.open(file, saveFolder: scenariosFolder) }
        }
        newScenario.onStart = { [unowned self] chosen in
            // A name no file can have is said now, and not once the land is made.
            do throws(FormatError) {
                _ = try ScenarioEdit.new(name: chosen.name, seed: 0, saveFolder: scenariosFolder)
                choice = .newScenario(name: chosen.name)
            } catch {
                warn(error.message)
                notice.show(gameText.string(ScenarioText.couldNotStart), error.message, in: windows)
            }
        }
        album.onProblem = { [unowned self] problem in notice.show(gameText.string(PhotoText.album), problem, in: windows) }
        settingsWindow.onChange = { [unowned settings] chosen in settings.settings = chosen }
        settingsWindow.onClose = { [unowned settings] _ in settings.save() }
    }

    // Opens a scenario in the editor, with its city, or says why it couldn't.
    private func startEditing(failing title: ScenarioText, _ make: () throws(FormatError) -> ScenarioEdit) {
        do throws(FormatError) {
            let edit = try make()
            choice = .editScenario(edit, city: try edit.openCity())
        } catch {
            warn(error.message)
            notice.show(gameText.string(title), error.message, in: windows)
        }
    }

    /// Says why what was chosen couldn't be done. Call after `show`.
    func tell(_ title: String, _ problem: String) { notice.show(title, problem, in: windows) }

    func unload() {
        load.unload()
        album.unload()
        scenarios.unload()
        if let titleFont { UnloadFont(titleFont) }
    }

    /// Shows the menu afresh, with the cities and challenges in the folders now, or those already
    /// `found` there. One of the `phrases` tows it in, if there are any.
    func show(found: Found? = nil, phrases: LoadingPhrases? = nil) {
        self.phrases = phrases
        tow = phrases?.startTow()
        helicopter = NewsHelicopter()
        choice = nil
        // Load Game, Scenarios, and Photo Album are dimmed while there's nothing to open.
        album.lookForPhotos()
        load.refreshList(found?.cities)
        scenarios.refreshList(found?.challenges)
    }

    /// Offers the autosave of a city that was open when the game closed, if there's a note of one.
    /// Call after `show`.
    func offerUnsaved(_ note: UnsavedNote) {
        do throws(FormatError) {
            guard let name = try note.read() else { return }
            if let city = load.city(inFileNamed: name) { return unsaved = (note, city) }
            warn("\(name) had changes that weren't saved, and is gone")
        } catch {
            warn(error.message)
        }
        forget(note)
    }

    // Settings that couldn't be read are written over the next time they're saved, so the player hears first.
    private func tellOfReset() {
        guard tellsOfReset else { return }
        tellsOfReset = false
        let kept = settings.damagedCopy.map { gameText.string(AlertText.settingsResetKept, $0.lastPathComponent) }
        tell(gameText.string(AlertText.settingsResetTitle), kept ?? gameText.string(AlertText.settingsReset))
    }

    // The note stays until the player answers, and until they save or leave the city if they open it.
    private func askAboutUnsaved() {
        guard let (note, autosave) = unsaved else { return }
        unsaved = nil
        guard !autosave.isUnreadable else { return open(autosave, noted: note) }
        confirm.ask(
            gameText.string(AlertText.openAutosaveTitle), gameText.string(AlertText.openAutosave, autosave.name, Figures.month(autosave.date)),
            yes: gameText.string(LoadText.open), no: gameText.string(ButtonText.cancel), in: windows
        ) { [unowned self] isYes in
            if isYes { open(autosave, noted: note) } else { forget(note) }
        }
    }

    // Opens a noted autosave, or says why it can't be.
    private func open(_ autosave: SavedCitySummary, noted note: UnsavedNote) {
        do throws(FormatError) {
            choice = .loadCity(try CityFiles.read(autosave.file, definitions: installed().definitions), file: autosave.file)
        } catch {
            warn(error.message)
            forget(note)
            tell(
                gameText.string(AlertText.autosaveUnreadableTitle),
                gameText.string(AlertText.autosaveUnreadable, autosave.file.lastPathComponent, error.message))
        }
    }

    private func forget(_ note: UnsavedNote) {
        do throws(FormatError) { try note.remove() } catch { warn(error.message) }
    }

    /// Opens the window that led to the land again as it was left, for a player who came back from
    /// it. Call after `show`.
    func reopen(from land: LandSession.Purpose) {
        switch land {
        case .city: newCity.reopen(in: windows)
        case .scenario: newScenario.reopen(in: windows)
        case .region: online.reopenNew(in: windows)
        }
    }

    /// Runs the menu until the player chooses, or the window closes, which counts as quitting.
    /// `recorder` writes what's on the screen, when the debug switch asks for it.
    func run(recorder: ScreenRecorder? = nil) -> Choice {
        while !WindowShouldClose() {
            update()
            recorder?.record { snapshot() }
            // The frame ends first, so the click that chose isn't a click in what comes next too.
            draw()
            if let choice { return choice }
        }
        return .quit
    }

    /// What's on the screen, for `CITYLIMITS_UI_SNAPSHOT`: the menu's windows, and its items, named
    /// as their cases are. An item isn't shown while the menu is towed in, since it takes no clicks
    /// then, and is disabled while there's nothing for it to open.
    func snapshot() -> ScreenSnapshot {
        let isTowed = tow.map { !$0.isDone } ?? false
        let items = Item.allCases.map { item in
            ControlSnapshot(name: "\(item)", kind: .button, bounds: bounds(of: item), text: item.title, isShown: !isTowed, isDisabled: !isEnabled(item))
        }
        return ScreenSnapshot(session: .mainMenu, windows: windows.snapshot(), panels: [ScreenSnapshot.Panel(name: "mainMenu", controls: items)])
    }

    private func update() {
        if settings.settings.movingSkyline { skyline.update(GetFrameTime()) }
        // The click that ends the tow isn't also one on the menu.
        guard !updateTow() else { return }
        if settings.settings.movingSkyline { helicopter.update(GetFrameTime()) }
        tellOfReset()
        if !windows.hasModal { askAboutUnsaved() }
        if let phrases {
            phrases.update(GetFrameTime())
            if phrases.isEmpty { self.phrases = nil }
        }
        let wasOverWindow = windows.contains(GetMousePosition())
        wholeWindows.update()
        if windows.isOpen(newCity.frame) { newCity.refresh() }
        if windows.isOpen(newScenario.frame) { newScenario.refresh() }
        if windows.isOpen(settingsWindow.frame) { settingsWindow.refresh(in: windows) }
        if windows.isOpen(online.frame) { online.refresh(in: windows) }
        online.mods.refresh()
        load.refresh()
        album.refresh(in: windows)
        scenarios.refresh()
        if IsKeyPressed(.escape), !windows.tookInput, let front = windows.frontWindow, front !== confirm.frame, front !== online.mods.frame || !online.mods.isWorking {
            windows.close(front)
            if front === settingsWindow.frame { settings.save() }
        }
        guard !windows.hasModal, !wasOverWindow, IsMouseButtonPressed(.left), let item = item(at: GetMousePosition()) else { return }
        switch item {
        case .newGame:
            newCity.open(mayor: regions.known.name, startingFunds: installed().definitions.economy.startingFunds, in: windows)
        case .settings: settingsWindow.open(settings, in: windows)
        case .about: about.open(in: windows)
        case .quit: choice = .quit
        case .loadGame: load.open(in: windows)
        case .scenarios: scenarios.open(in: windows)
        case .photoAlbum: album.open(in: windows)
        case .online: online.open(in: windows)
        }
    }

    // Brings the menu further in, all at once if the player is in a hurry. False if it's there.
    private func updateTow() -> Bool {
        guard var tow, !tow.isDone else { return false }
        if LoadingScreen.isSkipped {
            skyline.follow(tow.finish())
            phrases = nil
        } else {
            let moved = tow.advance(GetFrameTime())
            skyline.follow(moved)
            phrases?.move(by: moved)
        }
        self.tow = tow
        return true
    }

    private func isEnabled(_ item: Item) -> Bool {
        switch item {
        case .loadGame: load.hasCities
        case .scenarios: scenarios.hasScenarios
        case .photoAlbum: album.hasPhotos
        default: true
        }
    }

    private func item(at point: Vector2) -> Item? {
        Item.allCases.first { isEnabled($0) && CheckCollisionPointRec(point, bounds(of: $0)) }
    }

    private var layout: MainMenuLayout {
        MainMenuLayout(width: Float(GetScreenWidth()), height: Float(GetScreenHeight()), offset: tow?.offset ?? 0)
    }

    private func bounds(of item: Item) -> Rectangle {
        let layout = layout
        let width = Interface.theme.textWidth(of: item.title, size: layout.optionSize)
        return layout.optionBounds(Item.allCases.firstIndex(of: item) ?? 0, textWidth: Float(width))
    }

    private func titleWidth(_ layout: MainMenuLayout) -> Float {
        guard let titleFont else { return Float(Interface.theme.textWidth(of: title, size: layout.titleSize)) }
        return MeasureTextEx(titleFont, title, Float(layout.titleSize), 0).x
    }

    private func drawTitle(_ layout: MainMenuLayout) {
        guard let titleFont else {
            Interface.theme.drawText(title, x: Int(layout.left), y: Int(layout.titleTop), size: layout.titleSize, color: Palette.splashTitle)
            return
        }
        DrawTextEx(titleFont, title, Vector2(x: layout.left, y: layout.titleTop), Float(layout.titleSize), 0, Palette.splashTitle)
    }

    private func draw() {
        BeginDrawing()
        let layout = layout
        skyline.drawBehind()
        if let tower = assets.tower {
            let (width, height) = (Float(tower.width), Float(tower.height))
            DrawTexturePro(tower, Rectangle(x: 0, y: 0, width: width, height: height), layout.tower(shape: width / height), .zero, 0, .white)
        }
        // It's gone while the skyline is held still, rather than hanging in the air.
        if settings.settings.movingSkyline, let texture = assets.newsHelicopter {
            helicopter.draw(texture, over: layout, titleWidth: titleWidth(layout))
        }
        skyline.drawInFront()
        phrases?.draw()
        drawTitle(layout)
        let pointer = GetMousePosition()
        let hovered = windows.hasModal || layout.offset > 0 ? nil : item(at: pointer)
        for (index, item) in Item.allCases.enumerated() {
            let color = !isEnabled(item) ? Palette.splashTextDim : item == hovered ? Palette.splashTextHover : Palette.splashText
            Interface.theme.drawText(item.title, x: Int(layout.left), y: Int(layout.optionTop(index)), size: layout.optionSize, color: color)
        }
        // The phrases go by where the version is.
        if phrases == nil {
            let size = 12
            Interface.theme.drawText(version, x: GetScreenWidth() - Interface.theme.textWidth(of: version, size: size) - 16, y: GetScreenHeight() - size - 16, size: size, color: Palette.splashText)
        }

        for frame in windows.windows where !windows.isMinimized(frame) {
            guard let bounds = windows.bounds(of: frame) else { continue }
            // A sheet is over a window that has dimmed what's behind it already.
            if windows.parent(of: frame) == nil { DrawRectangle(0, 0, GetScreenWidth(), GetScreenHeight(), Interface.theme.overlay) }
            if frame === load.frame {
                load.draw(in: bounds)
            } else if frame === scenarios.frame {
                scenarios.draw(in: bounds)
            } else {
                frame.draw(in: bounds)
            }
        }
        windows.drawTooltip()
        EndDrawing()
    }
}

/// The settings, shared by the main menu and the city being played, and the file they're kept in.
@MainActor
final class SettingsKeeper {
    var settings: GameSettings
    let file: URL
    let mods: ModsFolder
    /// Whether any setting in the file couldn't be read, and is back to its default.
    let wasReset: Bool
    /// The copy made of that file, as the next save writes over it, or nil when it couldn't be.
    let damagedCopy: URL?
    /// Told what went wrong when the settings couldn't be saved.
    var onProblem: ((String) -> Void)?

    init(file: URL, mods: ModsFolder) {
        (self.file, self.mods) = (file, mods)
        let (loaded, warning) = GameSettings.load(file)
        settings = loaded
        wasReset = warning != nil
        guard let warning else {
            damagedCopy = nil
            return
        }
        warn(warning)
        do throws(FormatError) {
            damagedCopy = try GameSettings.keepDamaged(file)
        } catch {
            warn(error.message)
            damagedCopy = nil
        }
    }

    func save() {
        do throws(FormatError) {
            try settings.save(to: file)
        } catch {
            warn(error.message)
            onProblem?(error.message)
        }
    }
}
