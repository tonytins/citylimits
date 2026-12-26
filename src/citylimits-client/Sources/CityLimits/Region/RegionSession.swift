import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Foundation
import Raylib

/// Playing a city in somebody else's region.
@MainActor
final class RegionSession {
    private let request: JoinRequest
    private let regions: RegionsKeeper
    private let play: RegionPlay
    private let menu = RegionMenuWindow()
    private(set) var leaving: RegionLeave?

    init(_ request: JoinRequest, identity: Identity, regions: RegionsKeeper, assets: GameAssets, version: String, artFolder: URL, photosFolder: URL, words: TickerText, showsTips: Bool, splash: SplashWindows) {
        (self.request, self.regions) = (request, regions)
        let chat = ChatWindow()
        play = RegionPlay(
            request.region, code: request.code, name: request.name, identity: identity, assets: assets, version: version,
            art: ArtCache(folder: artFolder, maxBytes: ArtCache.maxFetchedBytes), photosFolder: photosFolder,
            splash: splash, chat: chat, words: words, showsTips: showsTips)
        chat.onSay = { [unowned play] text, answer in play.say(text, then: answer) }
        play.onLeave = { [unowned self] in leaving = .toMenu }
        play.onSpeed = { [unowned play] _ in play.advise(gameText.string(RegionText.hostSetsSpeed)) }
        play.onEscape = { [unowned self] in menu.open(keyExchange: play.keyExchange, in: play.windows) }
        play.onScreen = { [unowned self] screen in screen.add(menu.frame, dims: true) }
        play.onLetIn = { [unowned self] city in remember(city: city) }
        menu.onChoice = { [unowned self] choice in
            switch choice {
            case .mods: play.openMods()
            case .chat: play.openChat()
            case .leave: leave(.toMenu)
            case .quit: askToQuit()
            case .desk: break
            }
        }
        regions.change { $0.name = request.name }
        gameLog.info("Joining the region at \(request.region.address), port \(request.region.port)")
    }

    /// Lets go of the region, and releases what the session drew with. Call before `CloseWindow`.
    func unload() { play.unload() }

    /// Asks before the game quits, as when the window's close button is pressed.
    func askToQuit() { play.askToQuit { [unowned self] in leave(.quit) } }

    private func leave(_ leave: RegionLeave) {
        // It may have been renamed since.
        if let city = play.ownCity { remember(city: city) }
        leaving = leave
    }

    private func remember(city: String?) {
        var region = request.region
        region.city = city
        regions.change { $0.remember(region) }
    }

    func update() { play.update() }
    func draw() { play.draw() }
    func snapshot() -> ScreenSnapshot { play.snapshot(.region) }
}
