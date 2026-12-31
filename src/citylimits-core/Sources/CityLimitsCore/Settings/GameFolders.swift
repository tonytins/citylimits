import Foundation

/// Where the game keeps its files: settings and the base game's `common/` folder in the config
/// folder, and cities, mods, and scenarios in `Documents/CityLimits`. What it fetches goes in the
/// cache folder. A portable copy, one with a `settings.json` beside the program, keeps them all
/// beside it.
public struct GameFolders: Sendable {
    public static let folderName = "CityLimits"
    public static let settingsFileName = "settings.json"

    public var settingsFile: URL
    public var commonFolder: URL
    public var modsFolder: URL
    public var citiesFolder: URL
    /// Where Export for Micropolis puts its cities, apart from the saved ones, so Load Game doesn't list them twice.
    public var exportsFolder: URL
    public var scenariosFolder: URL
    /// What can be fetched or made again, so it may be deleted at any time.
    public var cacheFolder: URL
    public var isPortable: Bool
    /// Why the folders aren't where they'd usually be, if they aren't.
    public var problem: String?

    /// Who the player is to the hosts of regions. It's secret, and can't be made again.
    public var identityFile: URL { settingsFile.deletingLastPathComponent().appendingPathComponent("identity.json") }
    /// The regions the player hosts, a folder each.
    public var regionsFolder: URL { citiesFolder.deletingLastPathComponent().appendingPathComponent("Regions") }
    /// The photos the player takes, in a folder for each city.
    public var photosFolder: URL { citiesFolder.deletingLastPathComponent().appendingPathComponent("Photos") }
    /// The art of other people's regions, apart from the player's own mods.
    public var fetchedArtFolder: URL { cacheFolder.appendingPathComponent("art") }
    /// The regions the player has been let into.
    public var regionsFile: URL { settingsFile.deletingLastPathComponent().appendingPathComponent("regions.json") }

    /// Which autosave has changes the player hasn't saved, while there is one.
    public var unsavedFile: URL { settingsFile.deletingLastPathComponent().appendingPathComponent("unsaved.json") }

    /// Every folder beside the program, as a portable copy keeps them.
    public static func beside(_ folder: URL, problem: String? = nil) -> GameFolders {
        GameFolders(
            settingsFile: folder.appendingPathComponent(settingsFileName), commonFolder: folder.appendingPathComponent("common"),
            modsFolder: folder.appendingPathComponent("Mods"), citiesFolder: folder.appendingPathComponent("Cities"),
            exportsFolder: folder.appendingPathComponent("Exports"),
            scenariosFolder: folder.appendingPathComponent("Scenarios"), cacheFolder: folder.appendingPathComponent("cache"), isPortable: true, problem: problem)
    }

    /// The folders for this machine: portable when there's a settings file beside the program,
    /// otherwise the XDG config folder and the Documents folder.
    public static func detect(programFolder: URL, environment: [String: String] = ProcessInfo.processInfo.environment) -> GameFolders {
        if FileManager.default.fileExists(atPath: programFolder.appendingPathComponent(settingsFileName).path) {
            return beside(programFolder)
        }
        guard let home = environment["HOME"], home.hasPrefix("/") else {
            return beside(programFolder, problem: "The home folder couldn't be found, so City Limits keeps its files beside the game")
        }
        let homeURL = URL(fileURLWithPath: home)
        let config = environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
            ?? homeURL.appendingPathComponent(".config")
        let cache = environment["XDG_CACHE_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
            ?? homeURL.appendingPathComponent(".cache")
        let documents = (environment["XDG_DOCUMENTS_DIR"] ?? userDirectory("XDG_DOCUMENTS_DIR", config: config, home: home))
            .map { URL(fileURLWithPath: $0) } ?? homeURL.appendingPathComponent("Documents")
        let game = documents.appendingPathComponent(folderName)
        return GameFolders(
            settingsFile: config.appendingPathComponent(folderName).appendingPathComponent(settingsFileName),
            commonFolder: config.appendingPathComponent(folderName).appendingPathComponent("common"),
            modsFolder: game.appendingPathComponent("Mods"), citiesFolder: game.appendingPathComponent("Cities"),
            exportsFolder: game.appendingPathComponent("Exports"),
            scenariosFolder: game.appendingPathComponent("Scenarios"), cacheFolder: cache.appendingPathComponent(folderName), isPortable: false)
    }

    // The desktop's own name for a folder, from user-dirs.dirs, as `xdg-user-dir` reads it.
    private static func userDirectory(_ key: String, config: URL, home: String) -> String? {
        guard let text = try? String(contentsOf: config.appendingPathComponent("user-dirs.dirs"), encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n") where line.hasPrefix("\(key)=") {
            let value = line.dropFirst(key.count + 1).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let path = value.replacingOccurrences(of: "$HOME", with: home)
            return path.hasPrefix("/") && path != home ? path : nil
        }
        return nil
    }

    /// What the game plays with: the definitions, what the ticker says, and what was left out.
    public struct Installed: Sendable {
        public var definitions: CityDefinitions
        public var ticker: ModTicker
        public var problems: [String]
    }

    /// The base game with `common/` written for this build and read back, then the mods applied: the
    /// installed ones the player has on, or all those in another folder. Left out, `switches` is
    /// what the settings file says.
    public func installed(build: String, mods folder: URL? = nil, switches: ModSwitches? = nil) -> Installed {
        if let folder {
            let loaded = load(build: build, folder, ModSwitches())
            return Installed(
                definitions: loaded.definitions, ticker: loaded.ticker, problems: loaded.problems + SpecFolders.skipped(loaded.mods))
        }
        var problems: [String] = []
        let chosen: ModSwitches
        if let switches {
            chosen = switches
        } else {
            let (settings, warning) = GameSettings.load(settingsFile)
            chosen = settings.mods
            if let warning { problems.append(warning) }
        }
        let loaded = load(build: build, modsFolder, chosen)
        return Installed(
            definitions: loaded.definitions, ticker: loaded.ticker, problems: problems + loaded.problems + SpecFolders.skipped(loaded.mods))
    }

    /// The mods installed, as the player has them switched, and any problem that isn't one mod's.
    public func installedMods(build: String, switches: ModSwitches) -> (mods: [InstalledMod], problems: [String]) {
        let loaded = load(build: build, modsFolder, switches)
        return (loaded.mods, loaded.problems)
    }

    // When the game's own files are missing or damaged, the copy this build wrote in `common/` stands in for
    // them, and with none, the engine's own numbers do. The main menu says so, not the problems.
    func load(build: String, _ folder: URL, _ switches: ModSwitches, game: BaseGame = .bundled) -> SpecFolders.LoadedMods {
        var problems: [String] = []
        var base = (definitions: game.definitions, ticker: game.ticker, problems: [String]())
        if game.problem == nil {
            do throws(FormatError) {
                try SpecFolders.refreshBase(commonFolder, build: build, from: game)
            } catch {
                problems.append(error.message)
            }
        }
        if game.problem == nil || SpecFolders.isBase(commonFolder, from: build) {
            base = SpecFolders.loadBase(commonFolder, game: game)
        }
        problems += base.problems
        let loaded = SpecFolders.installedMods(folder, onto: base.definitions, ticker: base.ticker, switches: switches)
        return (loaded.definitions, loaded.ticker, loaded.mods, problems + loaded.problems)
    }
}
