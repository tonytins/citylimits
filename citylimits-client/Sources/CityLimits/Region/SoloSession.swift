import CityLimitsCore
import CityLimitsNetwork
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Playing a region alone, with every city in it the player's. It's hosted as any region is, but
/// with no port, so nobody else can reach it, and its clock waits while a window holds the screen.
///
/// The player is mayor of one city at a time, and moves to another by picking it in the region. A
/// city that has another mayor, from when the region was hosted, stays theirs, and can be visited.
@MainActor
final class SoloSession {
    // What a program that's ending gives the region to be saved.
    private static let closingSeconds = 15.0

    private let region: OwnRegion
    private let identity: Identity
    private let settings: SettingsKeeper
    private let assets: GameAssets
    private let version: String
    private let photosFolder: URL
    private let words: TickerText
    private let definitions: CityDefinitions
    private(set) var leaving: RegionLeave?

    private var hosted: HostedRegion
    private var play: RegionPlay?
    private let splash = SplashWindows()
    private let progress = ProgressWindow()
    private let menu = RegionMenuWindow(document: "solomenu")
    private let settingsWindow = SettingsWindow()
    // Set once the player has chosen to leave.
    private var closing: RegionLeave?
    // Why the region has to close, if the player can't be in it.
    private var problem: FormatError?
    private var isHeld = false

    private var me: String { identity.publicIdentity.fingerprint }
    private var windows: WindowManager { play?.windows ?? splash.manager }

    init(_ region: OwnRegion, identity: Identity, settings: SettingsKeeper, assets: GameAssets, version: String, definitions: CityDefinitions, photosFolder: URL, words: TickerText) {
        (self.region, self.identity, self.settings, self.assets, self.version, self.definitions) = (region, identity, settings, assets, version, definitions)
        (self.photosFolder, self.words) = (photosFolder, words)
        hosted = region.open(port: nil, version: version, definitions: definitions)
        (progress.title, progress.stoppedTitle) = (.menuTitle, .notHostedTitle)
        progress.onLeave = { [unowned self] in
            if case .closed = hosted.stage { leaving = closing ?? .toMenu } else { close(.toMenu) }
        }
        progress.onTryAgain = { [unowned self] in
            splash.manager.close(progress.frame)
            (closing, problem) = (nil, nil)
            hosted = region.open(port: nil, version: version, definitions: definitions)
            begin()
        }
        menu.onChoice = { [unowned self] choice in
            switch choice {
            case .save: save()
            case .settings: settingsWindow.open(settings, in: windows)
            case .mods: play?.openMods()
            case .leave: close(.toMenu)
            case .quit: close(.quit)
            case .desk, .chat: break
            }
        }
        settingsWindow.onChange = { [unowned self] chosen in
            settings.settings = chosen
            setDisasters()
        }
        settingsWindow.onClose = { [unowned settings] _ in settings.save() }
        settings.onProblem = { [unowned self] problem in play?.advise(problem) }
        gameLog.info("Playing \(region.regionName) alone")
        begin()
    }

    /// Closes the region if it isn't yet, waiting for it to be saved, and releases what the
    /// session drew with. Call before `CloseWindow`.
    func unload() {
        settings.onProblem = nil
        stopPlaying()
        if !hosted.waitUntilClosed(seconds: Self.closingSeconds) { warn("The region took too long to close. It opens again from its last save and its log.") }
    }

    // MARK: The region

    // The region lets its one player in, with the disasters they play with.
    private func begin() {
        hosted.onWarning = { text in warn(text) }
        isHeld = false
        setDisasters()
        let (me, name) = (me, region.name)
        hosted.ask { host throws(FormatError) in try host.admit(me, name: name) } then: { [unowned self] result in
            switch result {
            case .success: startPlaying()
            case .failure(let reason):
                problem = reason
                hosted.close()
            }
        }
    }

    private func setDisasters() {
        let disasters = settings.settings.randomDisasters
        ask { host throws(FormatError) in try host.set(disasters: disasters) }
    }

    private func save() {
        ask { host throws(FormatError) in _ = try host.region.save() } then: { [unowned self] _ in
            play?.advise(gameText.string(RegionText.regionSaved, region.regionName))
        }
    }

    // Asks the region for something, and says on the ticker what's wrong, if anything.
    private func ask<Value: Sendable>(
        _ work: @escaping @Sendable (RegionHost) throws(FormatError) -> Value, then done: @escaping (Value) -> Void = { (_: Value) in }
    ) {
        hosted.ask(work) { [weak self] result in
            switch result {
            case .success(let value): done(value)
            case .failure(let problem): self?.play?.advise(problem.message)
            }
        }
    }

    // MARK: Playing

    private func startPlaying() {
        guard play == nil, closing == nil, let standing = hosted.standing else { return }
        splash.manager.close(progress.frame)
        let me = me
        let solo = SoloRegion(
            name: region.regionName,
            found: { [unowned self] quarter, name, answer in
                hosted.ask { host throws(FormatError) in
                    try host.found(quarter, name: name)
                    _ = try host.move(me, to: quarter.rawValue)
                } then: { result in
                    if case .failure(let problem) = result { answer(problem.message) } else { answer(nil) }
                }
            },
            move: { [unowned self] quarter, answer in
                ask { host throws(FormatError) in try host.move(me, to: quarter.rawValue) } then: { answer($0) }
            },
            save: { [unowned self] in save() })
        let alone = RegionPlay(
            KnownRegion(address: "localhost", port: 0, host: standing.host), code: nil, name: region.name, identity: identity, assets: assets,
            version: version, art: ArtCache(ofRegion: region.place.folder), photosFolder: photosFolder, splash: splash, chat: nil, dial: hosted.dial, solo: solo, words: words)
        alone.onLeave = { [unowned self] in close(.toMenu) }
        alone.onSpeed = { [unowned self] speed in ask { host throws(FormatError) in try host.set(speed: speed) } }
        alone.onEscape = { [unowned self] in menu.open(keyExchange: nil, in: windows) }
        alone.onScreen = { [unowned self] screen in
            screen.add(menu.frame, dims: true)
            settingsWindow.add(to: screen)
            screen.slowsForDisasters = { [unowned self] in settings.settings.slowForDisasters }
            screen.onSettings = { [unowned self] in settingsWindow.open(settings, in: windows) }
            screen.onClosedByEscape = { [unowned self] frame in if frame === settingsWindow.frame { settings.save() } }
        }
        play = alone
    }

    private func stopPlaying() {
        play?.unload()
        play = nil
    }

    private func close(_ leave: RegionLeave) {
        closing = leave
        // It can't be hurried once it's being saved.
        progress.canLeave = false
        hosted.close()
    }

    // The region stopped by itself, or never opened.
    private func stop(_ problem: FormatError) {
        stopPlaying()
        for frame in splash.manager.windows where frame !== progress.frame { splash.manager.close(frame) }
        progress.canLeave = true
        progress.show(.stopped(problem.message), in: splash.manager)
    }

    // MARK: Each frame

    func update() {
        hosted.update()
        if closing != nil, play != nil { stopPlaying() }
        switch hosted.stage {
        case .opening: progress.show(.progress(gameText.string(RegionText.opening, region.regionName), detail: "", share: 0.5), in: splash.manager)
        case .open where closing != nil: progress.show(.progress(gameText.string(RegionText.saving), detail: "", share: 0.8), in: splash.manager)
        case .open: break
        case .closed(let reason):
            if closing == nil, let reason = reason ?? problem { stop(reason) } else { leaving = closing ?? .toMenu }
        }
        guard let play else {
            splash.update()
            return
        }
        play.update()
        if windows.isOpen(settingsWindow.frame) { settingsWindow.refresh(in: windows) }
        hold(windows.hasModal)
    }

    private func hold(_ isHeld: Bool) {
        guard isHeld != self.isHeld else { return }
        self.isHeld = isHeld
        ask { host throws(FormatError) in host.isHeld = isHeld }
    }

    /// What's on the screen, for `CITYLIMITS_UI_SNAPSHOT`.
    func snapshot() -> ScreenSnapshot { play?.snapshot(.solo) ?? ScreenSnapshot(session: .solo, windows: splash.manager.snapshot()) }

    func draw() {
        if let play { play.draw() } else { splash.draw() }
    }
}
