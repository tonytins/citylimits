import CityLimitsContent
import CityLimitsCommands
import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Foundation
import Logging
import Raylib

@main
@MainActor
struct CityLimits {
    static func main() {
        // Before anything logs: swift-log's log goes to stderr, at the level a debug switch sets.
        let switches = DebugSwitches()
        switches.bootstrapLogging()
        let programFolder = Bundle.main.executableURL?.deletingLastPathComponent() ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let scenarios = GameContent.bundled.scenarios
        let runner = CommandLineRunner(
            version: GitVersion.version, folders: GameFolders.detect(programFolder: programFolder), builtInScenarios: scenarios,
            text: gameText,
            output: { print($0) },
            error: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) })

        let folders = GameFolders.detect(programFolder: programFolder)
        switch runner.run(Array(CommandLine.arguments.dropFirst())) {
        case .exit(let code):
            exit(code)
        case .window(let seed):
            runWindow(
                seed: seed, folders: folders, builtInScenarios: scenarios,
                assetsFolder: resources.appendingPathComponent("Assets"),
                recorder: switches.uiSnapshot.map(ScreenRecorder.init))
        }
    }

    /// A city about to be played, and what comes with it from the mods installed.
    private struct Playing {
        var city: CitySimulation
        var file: URL?
        var words: TickerText
        var notes: [String] = []
    }

    /// Opens the window: the loading screen, which loads the game, then the main menu, and the cities chosen from it,
    /// until the player quits or closes the window. A seed from the command line is what
    /// new land starts from. A recorder writes what's on the screen each frame it changes.
    static func runWindow(seed: Int32?, folders: GameFolders, builtInScenarios: URL, assetsFolder: URL, recorder: ScreenRecorder?) {
        if let problem = folders.problem { warn(problem) }
        for folder in [folders.modsFolder, folders.scenariosFolder] {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                warn("\(folder.path) couldn't be made: \(error.localizedDescription)")
            }
        }
        let settings = SettingsKeeper(
            file: folders.settingsFile,
            mods: ModsFolder(path: folders.modsFolder.path) { folders.installedMods(build: GitVersion.version, switches: $0) })

        SetConfigFlags([.vsyncHint, .windowResizable])
        InitWindow(settings.settings.windowWidth, settings.settings.windowHeight, "CityLimits")
        guard IsWindowReady() else {
            FileHandle.standardError.write(Data("citylimits: the game window couldn't be opened\n".utf8))
            exit(1)
        }
        SetWindowMinSize(800, 600)
        SetTargetFPS(60)
        if let missing = MissingScreen.missing {
            for problem in gameText.problems { warn(problem) }
            warn("\(missing) They're looked for in \((gameText.isMissing ? GameContent.bundled.text : resources).path)")
            MissingScreen.run(missing)
            CloseWindow()
            exit(1)
        }
        // Escape cancels a stroke or opens the menu, so it can't also close the game.
        SetExitKey(.null)
        // Fullscreen is read at the start only; the settings say it waits for the next one.
        let fullscreen = settings.settings.fullscreen
        if fullscreen { ToggleBorderlessWindowed() }

        // The fonts are loaded first, since the loading screen draws with them, at the size the player chose.
        for problem in gameText.problems { warn(problem) }
        Interface.update { _ = Interface.theme }
        let skyline = Skyline()
        let (skipsIntro, isMoving) = (settings.settings.skipIntro, settings.settings.movingSkyline)
        let loading = LoadingScreen(skyline: skyline, isMoving: isMoving, shortest: skipsIntro ? 0 : LoadingScreen.moment)

        let assets = GameAssets(folder: assetsFolder)
        // The game's own challenges, then the player's.
        let scenarioFolders = [builtInScenarios, folders.scenariosFolder]
        // The player's cities, then the game's own.
        let cityFolders = [folders.citiesFolder, GameContent.bundled.cities]
        // A folder full of cities takes long enough to read to stop the skyline.
        let found = InBackground {
            MainMenu.Found(cities: cityFolders.flatMap(CityFiles.list), challenges: ScenarioCatalog(folders: scenarioFolders).challenges())
        }
        // The base game with the mods switched on now, for any city opened next: a new one, a saved
        // one, or a region's.
        let installed = { folders.installed(build: GitVersion.version, switches: settings.settings.mods) }
        let definitions = { installed().definitions }
        // What the ticker says is always the player's own, whatever definitions the city has. What
        // was left out of either is logged.
        func words(from installed: GameFolders.Installed) -> TickerText {
            let words = gameText.ticker(with: installed.ticker)
            for problem in installed.problems + words.problems { warn(problem) }
            return words
        }
        // The same for the ticker of a city being opened: what's wrong with a mod, or how many have something wrong.
        func note(of problems: [String]) -> [String] {
            problems.count > 1 ? [gameText.string(AlertText.modsSkipped, problems.count)] : problems
        }
        let regions = RegionsKeeper(file: folders.regionsFile)
        var made: MainMenu?

        // Keeps the window's size for next time, unless it filled the screen, and closes it.
        func close() {
            if !fullscreen {
                settings.settings.windowWidth = min(max(GetScreenWidth(), GameSettings.windowWidths.lowerBound), GameSettings.windowWidths.upperBound)
                settings.settings.windowHeight = min(max(GetScreenHeight(), GameSettings.windowHeights.lowerBound), GameSettings.windowHeights.upperBound)
            }
            settings.save()
            made?.unload()
            assets.unload()
            Interface.unload()
            CloseWindow()
        }

        let isLoaded = loading.run {
            guard assets.loadMore() else { return false }
            guard made != nil else {
                made = Interface.update {
                    MainMenu(
                        assets: assets, skyline: skyline, version: GitVersion.version, settings: settings,
                        load: LoadWindow(folders: cityFolders, definitions: definitions),
                        scenarios: ScenarioWindow(folders: scenarioFolders), scenariosFolder: folders.scenariosFolder, regions: regions,
                        regionsFolder: folders.regionsFolder, photosFolder: folders.photosFolder,
                        installed: { let mods = installed(); return (mods.definitions, mods.problems) })
                }
                return false
            }
            return found.value != nil
        }
        for problem in assets.problems { warn(problem) }
        guard isLoaded, let menu = made else { return close() }
        // With the skyline held still, nothing that big moves across it either.
        menu.show(found: found.value, phrases: skipsIntro || !isMoving ? nil : loading.phrases)
        let unsaved = UnsavedNote(file: folders.unsavedFile)
        menu.offerUnsaved(unsaved)
        // What a region has on the screen before a city is. The setting may have changed since the start.
        func splashWindows() -> SplashWindows { SplashWindows(skyline: skyline, isMoving: settings.settings.movingSkyline) }
        // Both need to know who the player is first, and show the menu again afterwards.
        func playInRegion(_ play: (Identity) -> RegionLeave?) -> RegionLeave? {
            let identity: Identity
            do throws(FormatError) {
                identity = try Identity.load(orMakeAt: folders.identityFile)
            } catch {
                warn(error.message)
                menu.show()
                Interface.update { menu.tell(gameText.string(RegionText.stoppedTitle), error.message) }
                return .toMenu
            }
            let leave = play(identity)
            if leave == .toMenu { menu.show() }
            return leave
        }
        // The mayor of a city the game brings is the one the player was last.
        func appointMayor(of city: CitySimulation) {
            city.perform(.setMayor(CitySimulation.isValidName(regions.known.name) ? regions.known.name : nil))
        }
        func opened(_ loaded: LoadedCity, from file: URL?) -> Playing {
            gameLog.info("Playing \(loaded.city.name) from \(file?.path ?? "the game's own cities")")
            if file == nil { appointMayor(of: loaded.city) }
            let mods = installed()
            return Playing(city: loaded.city, file: file, words: words(from: mods), notes: note(of: mods.problems) + loaded.notes)
        }
        // A tip is for the first city played, once each time the game starts.
        var hasShownTip = false
        var isQuitting = false
        // A frame of a session. All of it but its drawing goes by the interface's units.
        func frame(quit: () -> Void, update: () -> Void, snapshot: () -> ScreenSnapshot, draw: () -> Void) {
            Interface.update {
                if WindowShouldClose() { quit() }
                update()
                recorder?.record(snapshot)
            }
            draw()
        }
        // The land for something new, or nil when the player goes back for what they were asked
        // before it, which the menu shows again, or quits.
        func shapeLand(for purpose: LandSession.Purpose) -> LandDraft? {
            // Picking a seed is outside the simulation, so the system's random numbers may choose it.
            let session = Interface.update { LandSession(purpose, seed: seed ?? Int32.random(in: 0...Int32.max), assets: assets) }
            while session.leaving == nil {
                frame(quit: session.askToQuit, update: session.update, snapshot: { session.snapshot() }, draw: { session.draw() })
            }
            defer { session.unload() }
            if session.leaving == .accepted { return session.draft }
            isQuitting = session.leaving == .quit
            guard !isQuitting else { return nil }
            menu.show()
            Interface.update { menu.reopen(from: purpose) }
            return nil
        }
        // Edits a scenario until the player leaves it, and says whether that was for the menu.
        func edits(_ edit: ScenarioEdit, _ city: CitySimulation) -> Bool {
            gameLog.info("Editing the scenario \(edit.scenario.name) from \(edit.file.path)")
            let session = Interface.update { EditorSession(edit: edit, city: city, assets: assets, settings: settings) }
            while session.leaving == nil {
                frame(quit: session.askToQuit, update: session.update, snapshot: { session.screen.snapshot(.editor) }, draw: { session.draw() })
            }
            defer { session.unload() }
            guard session.leaving == .toMenu else { return false }
            menu.show()
            return true
        }
        // Hosts a region until the player closes it, and says whether that was for the menu.
        func hosts(_ region: OwnRegion, port: Int) -> Bool {
            let leave = playInRegion { identity in
                let mods = installed()
                let session = Interface.update {
                    HostSession(
                        region, port: port, identity: identity, assets: assets, version: GitVersion.version, definitions: mods.definitions,
                        photosFolder: folders.photosFolder, words: words(from: mods), showsTips: settings.settings.tickerTips, splash: splashWindows())
                }
                while session.leaving == nil {
                    frame(quit: session.askToQuit, update: session.update, snapshot: { session.snapshot() }, draw: { session.draw() })
                }
                defer { session.unload() }
                return session.leaving
            }
            return leave == .toMenu
        }
        menus: while !isQuitting {
            var playing: Playing
            switch menu.run(recorder: recorder) {
            case .quit:
                break menus
            case .newCity(let wanted):
                guard let land = shapeLand(for: .city) else { continue menus }
                gameLog.info("A new city, \(wanted.name), on land from seed \(land.seed)\(land.isPainted ? ", painted" : "")")
                let mods = installed()
                let city = CitySimulation(
                    map: land.map.ground(), seed: land.seed, funds: wanted.difficulty.funds(from: mods.definitions.economy.startingFunds),
                    definitions: mods.definitions, startYear: wanted.startYear)
                city.perform(.rename(wanted.name))
                city.perform(.setMayor(wanted.mayor))
                if let mayor = wanted.mayor { regions.change { $0.name = mayor } }
                playing = Playing(city: city, words: words(from: mods), notes: note(of: mods.problems))
            case .newScenario(let name):
                guard let land = shapeLand(for: .scenario) else { continue menus }
                do throws(FormatError) {
                    let edit = try ScenarioEdit.new(name: name, seed: land.seed, land: land.map, saveFolder: folders.scenariosFolder)
                    guard edits(edit, try edit.openCity()) else { break menus }
                } catch {
                    warn(error.message)
                    menu.show()
                    Interface.update { menu.tell(gameText.string(ScenarioText.couldNotStart), error.message) }
                }
                continue menus
            case .loadCity(let loaded, let file):
                playing = opened(loaded, from: file)
            case .playChallenge(let city):
                gameLog.info("Playing the challenge \(city.challenge?.name ?? city.name)")
                appointMayor(of: city)
                // It runs on the base game, so no mod has a script in it.
                playing = Playing(city: city, words: words(from: installed()))
            case .editScenario(let edit, let city):
                guard edits(edit, city) else { break menus }
                continue menus
            case .joinRegion(let request):
                let leave = playInRegion { identity in
                    let session = Interface.update {
                        RegionSession(
                            request, identity: identity, regions: regions, assets: assets, version: GitVersion.version, artFolder: folders.fetchedArtFolder,
                            photosFolder: folders.photosFolder, words: words(from: installed()), showsTips: settings.settings.tickerTips, splash: splashWindows())
                    }
                    while session.leaving == nil {
                        frame(quit: session.askToQuit, update: session.update, snapshot: { session.snapshot() }, draw: { session.draw() })
                    }
                    defer { session.unload() }
                    return session.leaving
                }
                guard leave == .toMenu else { break menus }
                continue menus
            case .hostRegion(let region, let port):
                guard hosts(region, port: port) else { break menus }
                continue menus
            case .shapeRegion(let region):
                guard let land = shapeLand(for: .region(region.folder.lastPathComponent, region.size)) else { continue menus }
                guard hosts(region.on(land), port: region.port) else { break menus }
                continue menus
            }

            // A city plays until the player leaves it, and then any city they open from it.
            cities: while true {
                let session = Interface.update {
                    PlaySession(
                        city: playing.city, file: playing.file, assets: assets, settings: settings, citiesFolder: folders.citiesFolder,
                        exportsFolder: folders.exportsFolder, photosFolder: folders.photosFolder, unsaved: unsaved,
                        definitions: definitions, words: playing.words)
                }
                session.screen.namesMayor { name in regions.change { $0.name = name } }
                for note in playing.notes { session.advise(note) }
                if !hasShownTip { hasShownTip = Interface.update { session.showTip() } }
                while session.leaving == nil {
                    frame(quit: session.askToQuit, update: session.update, snapshot: { session.screen.snapshot(.play) }, draw: { session.draw() })
                }
                let leave = session.leaving
                session.unload()
                switch leave {
                case .open(let loaded, let file):
                    playing = opened(loaded, from: file)
                case .toMenu:
                    break cities
                case .quit, nil:
                    break menus
                }
            }
            menu.show()
        }

        close()
    }
}
