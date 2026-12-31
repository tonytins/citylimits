import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Where things go on the main menu in a window of a given size: the town's sign with the game's name
/// down the left, the options between its posts, and the tower on the right.
struct MainMenuLayout {
    let width: Float
    let height: Float
    /// How far to the right of its place it all is, while it's towed in.
    var offset: Float = 0
    /// Whether a mod's sign hangs under the game's. There's room made for it.
    var hasModSign = false

    /// Whether there's room for the larger text. A smaller window has smaller text, closer together.
    var isRoomy: Bool { width >= 1000 && height >= 700 }
    var titleSize: Int { isRoomy ? 60 : 44 }
    var optionSize: Int { isRoomy ? 24 : 20 }
    private var spacing: Float { isRoomy ? (hasModSign ? 44 : 48) : 38 }

    /// The left of the sign's board.
    var left: Float { (width * 0.08 + offset).rounded() }
    var titleTop: Float { boardTop + (boardHeight / 2).rounded() - (Float(titleSize) * 0.42).rounded() }

    private var boardHeight: Float { isRoomy ? 116 : 84 }
    // Overpass' capitals sit above the middle of its line, so the board does too. Both signs go around
    // where the one would be, as far as there's room.
    private var boardTop: Float {
        let alone = (height * 0.14).rounded() + (Float(titleSize) * 0.42).rounded() - (boardHeight / 2).rounded()
        return hasModSign ? max(alone - ((modSignSize.y + gap) / 2).rounded(), (height * 0.05).rounded()) : alone
    }

    /// The sign's board, around a name `titleWidth` wide.
    func board(titleWidth: Float) -> Rectangle {
        Rectangle(x: left, y: boardTop, width: titleWidth + (isRoomy ? 68 : 52), height: boardHeight)
    }

    private let gap: Float = 6
    /// The most room a mod's sign has.
    var modSignSize: Vector2 { isRoomy ? Vector2(x: 340, y: 100) : Vector2(x: 255, y: 75) }

    /// Where a mod's sign goes under `board`: as large as fits its room, in its own `shape`, its width over its height.
    func modSign(under board: Rectangle, shape: Float) -> Rectangle {
        let width = min(modSignSize.x, modSignSize.y * shape), height = width / shape
        return Rectangle(x: board.x + ((board.width - width) / 2).rounded(), y: board.y + board.height + gap, width: width, height: height)
    }

    var postWidth: Float { isRoomy ? 10 : 8 }

    /// The middles of the posts that hold `board` up.
    func posts(of board: Rectangle) -> [Float] {
        let inset: Float = isRoomy ? 38 : 26
        return [board.x + inset, board.x + board.width - inset]
    }

    /// Where the options' text starts, clear of the first post.
    var optionLeft: Float { left + (isRoomy ? 68 : 48) }

    /// The top of the text of the option at `index`.
    func optionTop(_ index: Int) -> Float {
        let first = hasModSign ? boardTop + boardHeight + gap + modSignSize.y + (isRoomy ? 20 : 16) : titleTop + (isRoomy ? 112 : 80)
        return first + Float(index) * spacing
    }

    /// What a click on an option may land on: its text, `textWidth` wide, and the space around it, less
    /// the room between two for the ring around the one the keyboard is on.
    func optionBounds(_ index: Int, textWidth: Float) -> Rectangle {
        let margin = (spacing - Float(optionSize)) / 2
        return Rectangle(x: optionLeft - margin, y: optionTop(index) - margin + 3, width: textWidth + margin * 2, height: spacing - 6)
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

/// The main menu: the game's name, on the town's sign, over New Game, Load Game, Scenarios, Online, Photo Album,
/// Settings, About, and Quit, which are a document, and a tower over the skyline that scrolls by behind
/// them. Its windows open over it.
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

    /// The buttons in `mainmenu.uix`, by name, from the top.
    enum Item: String, CaseIterable {
        case newGame, loadGame, scenarios, online, photoAlbum, settings, about, quit
    }

    private let assets: GameAssets
    private let skyline: Skyline
    private let view = Interface.view("mainmenu", fallbackSize: Vector2(x: 1280, y: 720), onSky: true)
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
    // The sign a mod hangs under the game's, and how the mods were switched when it was looked for.
    private var modSign: Texture2D?
    private var signsMods: ModSwitches?
    // Told once the menu is in, before anything is asked.
    private var tellsOfReset: Bool
    private var tellsOfDamage = BaseGame.bundled.problem != nil
    // Asked about once the menu is in.
    private var unsaved: (note: UnsavedNote, autosave: SavedCitySummary)?

    /// A menu that loads cities from `load` and lists challenges from `scenarios`.
    init(
        assets: GameAssets, skyline: Skyline, version: String, settings: SettingsKeeper, load: LoadWindow, scenarios: ScenarioWindow, scenariosFolder: URL, regions: RegionsKeeper, regionsFolder: URL, photosFolder: URL,
        installed: @escaping () -> (definitions: CityDefinitions, problems: [String])
    ) {
        self.assets = assets
        self.skyline = skyline
        self.scenariosFolder = scenariosFolder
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
        view.setText(version, named: "version")
        windows.showShell(Interface.frame(view)) { [unowned self] event in
            if case .view(.pressed(let name)) = event, let item = Item(rawValue: name) { open(item) }
        }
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
        takeModSignDown()
        load.unload()
        album.unload()
        scenarios.unload()
    }

    /// Shows the menu afresh, with the cities and challenges in the folders now, or those already
    /// `found` there. One of the `phrases` tows it in, if there are any.
    func show(found: Found? = nil, phrases: LoadingPhrases? = nil) {
        self.phrases = phrases
        tow = phrases?.startTow()
        helicopter = NewsHelicopter()
        choice = nil
        hangModSign()
        view.clearFocus()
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

    // Without the game's own files, a city is only as good as what stands in for them. A challenge or a
    // region has to go by the game's own numbers, as others will.
    private static var isDamaged: Bool { BaseGame.bundled.problem != nil }

    private func tellOfDamage() {
        guard tellsOfDamage, let problem = BaseGame.bundled.problem else { return }
        tellsOfDamage = false
        warn(problem)
        tell(gameText.string(AlertText.gameDamagedTitle), gameText.string(AlertText.gameDamaged, problem))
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
            Interface.update {
                update()
                recorder?.record { snapshot() }
            }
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
        let controls = (windows.shellSnapshot()?.controls ?? []).map { control in
            ControlSnapshot(
                name: control.name, kind: control.kind, bounds: control.bounds, text: control.text, isShown: control.isShown && windows.shellTakesInput,
                isDisabled: control.isDisabled, isFocused: control.isFocused)
        }
        return ScreenSnapshot(session: .mainMenu, windows: windows.snapshot(), panels: [ScreenSnapshot.Panel(name: "mainMenu", controls: controls)])
    }

    private func update() {
        if settings.settings.movingSkyline { skyline.update(GetFrameTime()) }
        // The click that ends the tow isn't also one on the menu.
        let isTowed = updateTow()
        if signsMods != settings.settings.mods, !windows.isOpen(settingsWindow.frame) { hangModSign() }
        windows.shellTakesInput = !isTowed
        layOut()
        guard !isTowed else {
            windows.update()
            return
        }
        if settings.settings.movingSkyline { helicopter.update(GetFrameTime()) }
        if !windows.hasModal { tellOfDamage() }
        if !windows.hasModal { tellOfReset() }
        if !windows.hasModal { askAboutUnsaved() }
        if let phrases {
            phrases.update(GetFrameTime())
            if phrases.isEmpty { self.phrases = nil }
        }
        wholeWindows.update()
        moveByArrows()
        if windows.isOpen(newCity.frame) { newCity.refresh() }
        if windows.isOpen(newScenario.frame) { newScenario.refresh() }
        if windows.isOpen(settingsWindow.frame) { settingsWindow.refresh() }
        if windows.isOpen(online.frame) { online.refresh(in: windows) }
        online.mods.refresh()
        load.refresh()
        album.refresh(in: windows)
        scenarios.refresh()
        if IsKeyPressed(.escape), !windows.tookInput, let front = windows.frontWindow, front !== confirm.frame, front !== online.mods.frame || !online.mods.isWorking {
            windows.close(front)
            if front === settingsWindow.frame { settings.save() }
        }
    }

    // Looks for the sign of the mods that are on now. One that can't be shown is logged, and the menu goes without.
    private func hangModSign() {
        takeModSignDown()
        signsMods = settings.settings.mods
        let folder = URL(fileURLWithPath: settings.mods.path)
        guard let file = SpecFolders.sign(of: settings.mods.find(settings.settings.mods).mods, in: folder) else { return }
        var problems: [(text: String, file: String?)] = []
        let what = "The sign \(file.path)"
        if var texture = loadModTexture(file.path, what, problems: &problems) {
            if Self.isSignSize(Int(texture.width), Int(texture.height)) {
                // It's drawn smaller than it is, where thin lines drop out without these.
                GenTextureMipmaps(&texture)
                SetTextureFilter(texture, .trilinear)
                // Or the top edge shows as a line along a clear bottom one.
                SetTextureWrap(texture, .clamp)
                modSign = texture
            } else {
                problems.append(("\(what) needs to be at most \(Self.signLimit) pixels each way, and from 1 to 10 times as wide as it's tall, not \(texture.width) by \(texture.height)", nil))
                UnloadTexture(texture)
            }
        }
        for problem in problems { warn(problem.text) }
    }

    nonisolated static let signLimit = 2048

    nonisolated static func isSignSize(_ width: Int, _ height: Int) -> Bool {
        height > 0 && width <= signLimit && (height...height * 10).contains(width)
    }

    private func takeModSignDown() {
        if let modSign { UnloadTexture(modSign) }
        modSign = nil
    }

    private func open(_ item: Item) {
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

    // Hudini moves the keyboard with Tab. The arrows are the game's to add, as in any list of choices.
    private func moveByArrows() {
        guard windows.frontWindow == nil, !windows.tookInput else { return }
        func isPressed(_ key: KeyboardKey) -> Bool { IsKeyPressed(key) || IsKeyPressedRepeat(key) }
        let isDown = isPressed(.down)
        guard isDown != isPressed(.up) else { return }
        if let next = Self.item(after: view.focusedControl.flatMap(Item.init), isBackward: !isDown, where: isEnabled) { view.focus(named: next.rawValue) }
    }

    /// The item an arrow key goes to from `item`, or from none: the next one that can be opened, around the
    /// ends, or nil without one.
    nonisolated static func item(after item: Item?, isBackward: Bool, where isEnabled: (Item) -> Bool) -> Item? {
        let items = isBackward ? Item.allCases.reversed() : Item.allCases
        let start = item.flatMap(items.firstIndex).map { $0 + 1 } ?? 0
        return (items[start...] + items[..<start]).first(where: isEnabled)
    }

    // Puts the name and the items where the window's size has them, and the whole menu as far off as it still is.
    private func layOut() {
        let layout = layout
        view.setStyle(layout.isRoomy ? nil : "smallMenuTitle", named: "name")
        let board = board(in: layout), width = titleWidth(layout)
        view.setBounds(
            Rectangle(x: (board.x + (board.width - width) / 2).rounded(), y: layout.titleTop, width: width, height: Float(layout.titleSize)), named: "name")
        for (index, item) in Item.allCases.enumerated() {
            let width = Interface.theme.textWidth(of: view.text(named: item.rawValue) ?? "", size: layout.optionSize)
            view.setStyle(layout.isRoomy ? nil : "smallMenuItem", named: item.rawValue)
            view.setBounds(layout.optionBounds(index, textWidth: Float(width)), named: item.rawValue)
            view.setDisabled(!isEnabled(item), named: item.rawValue)
        }
        // The phrases go by where the version is.
        view.setHidden(phrases != nil, named: "version")
        windows.shellOffset = Vector2(x: (tow?.offset ?? 0).rounded(), y: 0)
    }

    // Brings the menu further in, all at once if the player is in a hurry. False if it's there.
    private func updateTow() -> Bool {
        guard var tow, !tow.isDone else { return false }
        if LoadingScreen.isSkipped {
            skyline.follow(tow.finish() * Interface.scale.factor)
            phrases = nil
        } else {
            let moved = tow.advance(GetFrameTime())
            skyline.follow(moved * Interface.scale.factor)
            phrases?.move(by: moved)
        }
        self.tow = tow
        return true
    }

    private func isEnabled(_ item: Item) -> Bool {
        switch item {
        case .online: !Self.isDamaged
        case .loadGame: load.hasCities
        case .scenarios: scenarios.hasScenarios && !Self.isDamaged
        case .photoAlbum: album.hasPhotos
        default: true
        }
    }

    // Where the menu goes once it's in, in the interface's units.
    private var layout: MainMenuLayout { MainMenuLayout(width: Interface.screen.x, height: Interface.screen.y, hasModSign: modSign != nil) }

    // Where the menu is in the screen's pixels, for what's drawn behind it: the tower and the helicopter.
    private var layoutBehind: MainMenuLayout {
        MainMenuLayout(width: Float(GetScreenWidth()), height: Float(GetScreenHeight()), offset: (tow?.offset ?? 0) * Interface.scale.factor)
    }

    private func board(in layout: MainMenuLayout) -> Rectangle { layout.board(titleWidth: titleWidth(layout)) }

    // The sign the name goes on, whose posts stand behind the nearest rooftops, as the tower does.
    private func drawSign() {
        var layout = layout
        layout.offset = (tow?.offset ?? 0).rounded()
        let board = board(in: layout)
        for post in layout.posts(of: board) { TownSign.drawPost(x: post, from: board.y + board.height / 2, to: layout.height, width: layout.postWidth) }
        TownSign.drawBlankBoard(board)
        if let modSign {
            let (width, height) = (Float(modSign.width), Float(modSign.height))
            DrawTexturePro(modSign, Rectangle(x: 0, y: 0, width: width, height: height), layout.modSign(under: board, shape: width / height), .zero, 0, .white)
        }
    }

    private func titleWidth(_ layout: MainMenuLayout) -> Float {
        Float(Interface.signTheme.textWidth(of: view.text(named: "name") ?? "", size: layout.titleSize))
    }

    private func draw() {
        BeginDrawing()
        let behind = layoutBehind
        skyline.drawBehind()
        if let tower = assets.tower {
            let (width, height) = (Float(tower.width), Float(tower.height))
            DrawTexturePro(tower, Rectangle(x: 0, y: 0, width: width, height: height), behind.tower(shape: width / height), .zero, 0, .white)
        }
        // It's gone while the skyline is held still, rather than hanging in the air.
        if settings.settings.movingSkyline, let texture = assets.newsHelicopter {
            helicopter.draw(texture, over: behind, signWidth: board(in: layout).width * Interface.scale.factor)
        }
        Interface.scale.apply { drawSign() }
        skyline.drawInFront()
        Interface.scale.apply {
            phrases?.draw()
            windows.drawShell()
            drawWindows()
        }
        EndDrawing()
    }

    private func drawWindows() {
        for frame in windows.windows where !windows.isMinimized(frame) {
            guard let bounds = windows.bounds(of: frame) else { continue }
            // A sheet is over a window that has dimmed what's behind it already.
            if windows.parent(of: frame) == nil { Interface.dim() }
            if frame === load.frame {
                load.draw(in: bounds)
            } else if frame === scenarios.frame {
                scenarios.draw(in: bounds)
            } else {
                frame.draw(in: bounds)
            }
        }
        // An open list goes over every window.
        if let front = windows.frontWindow, let bounds = windows.bounds(of: front) { front.drawPopup(in: bounds) }
        windows.drawTooltip()
    }
}

/// The settings, shared by the main menu and the city being played, and the file they're kept in.
@MainActor
final class SettingsKeeper {
    var settings: GameSettings {
        didSet { Self.apply(settings) }
    }
    let file: URL
    let mods: ModsFolder
    /// Whether any setting in the file couldn't be read, and is back to its default.
    let wasReset: Bool
    /// The copy made of that file, as the next save writes over it, or nil when it couldn't be.
    let damagedCopy: URL?
    /// Told what went wrong when the settings couldn't be saved.
    var onProblem: ((String) -> Void)?

    // What the interface goes by.
    private static func apply(_ settings: GameSettings) { (Interface.chosenSize, Interface.slidesMenus) = (settings.interfaceSize, settings.slidingMenus) }

    init(file: URL, mods: ModsFolder) {
        (self.file, self.mods) = (file, mods)
        let (loaded, warning) = GameSettings.load(file)
        settings = loaded
        Self.apply(loaded)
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
