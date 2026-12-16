import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// How a session in a region ended.
enum RegionLeave {
    case toMenu
    case quit
}

/// A player's own city in a region, from connecting to leaving. The host has the city and the
/// clock, and this is the player's copy of it, so there's nothing here to save or to open, and the
/// host answers every order. The sessions that join a region and that host one each own one; the
/// city's screen is the one play and the editor share.
@MainActor
final class RegionPlay {
    // How long the progress window stays over the city once it's there, so a connection that
    // breaks on the way in is seen to.
    private static let arrivalSeconds: Float = 1
    private static let chatLink = "chat"
    // How often the region view asks how the cities look.
    private static let lookSeconds: Float = 5

    private let name: String
    private let region: KnownRegion
    private let identity: Identity
    private let assets: GameAssets
    private let version: String
    private let splash: SplashWindows
    private let chat: ChatWindow
    private let connect: () -> RegionLink

    private var link: RegionLink
    private(set) var screen: CityScreen?
    private let progress = ProgressWindow()
    private let founding = FoundWindow()
    private let regionView = RegionView()
    private let notice = NoticeWindow()
    // The name of the city asked for, until the host has answered.
    private var foundingName: String?
    // Whether the player came in with no city, so the one they get is new to them.
    private var isNewToOffice = false
    private var arrivalLeft: Float = 0
    /// Whether the region is on the screen, and not the player's city, which goes on meanwhile.
    private(set) var isShowingRegion = false
    private var untilLook: Float = 0
    // What happened before there was a ticker to put it on.
    private var waitingNews: [(text: String, link: String?)] = []

    /// Told when the player gives up on getting in, or can't go on.
    var onLeave: (() -> Void)?
    /// Told when the player asks for a speed.
    var onSpeed: ((GameSpeed) -> Void)?
    /// Told when Escape has nothing else to close.
    var onEscape: (() -> Void)?
    /// Told when a city's screen is put up, for a session to add its windows to.
    var onScreen: ((CityScreen) -> Void)?
    /// Told once the player is let in, with their city's name if they have one.
    var onLetIn: ((String?) -> Void)?
    /// Told when a line on the ticker with a session's own link is clicked.
    var onLink: ((String) -> Void)?

    var windows: WindowManager { isShowingRegion ? splash.manager : screen?.windows ?? splash.manager }
    var keyExchange: KeyExchange? { link.keyExchange }

    init(
        _ region: KnownRegion, code: String?, name: String, identity: Identity, assets: GameAssets, version: String, definitions: CityDefinitions,
        splash: SplashWindows, chat: ChatWindow
    ) {
        (self.region, self.name, self.identity, self.assets, self.version, self.splash, self.chat) = (region, name, identity, assets, version, splash, chat)
        connect = { RegionLink(region, identity, code: code, name: name, version: version, definitions: definitions) }
        link = connect()
        hear()
        progress.onLeave = { [unowned self] in onLeave?() }
        progress.onTryAgain = { [unowned self] in
            windows.close(progress.frame)
            link = connect()
            hear()
        }
        founding.onStart = { [unowned self] name, quarter in found(name, in: quarter) }
        regionView.onPick = { [unowned self] quarter in founding.open(for: quarter, in: windows) }
        regionView.onChat = { [unowned self] in openChat() }
        regionView.onLeave = { [unowned self] in if screen == nil { onLeave?() } else { show(region: false) } }
    }

    /// Lets go of the region, and releases what it drew with. Call before `CloseWindow`.
    func unload() {
        link.leave()
        for frame in [progress.frame, founding.frame, notice.frame, chat.frame] { splash.manager.close(frame) }
        regionView.unload()
        screen?.unload()
    }

    // MARK: The region

    func showRegion() { show(region: true) }

    // Each has windows of its own, and what's said goes along from one to the other.
    private func show(region: Bool) {
        guard region != isShowingRegion else { return }
        let wasTalking = windows.isOpen(chat.frame)
        for frame in [chat.frame, progress.frame, founding.frame] { windows.close(frame) }
        screen?.view.cancelStroke()
        isShowingRegion = region
        untilLook = 0
        if wasTalking { chat.open(in: windows) }
    }

    private func updateRegion(_ elapsed: Float) {
        untilLook = max(0, untilLook - elapsed)
        if untilLook == 0, link.look() { untilLook = Self.lookSeconds }
        if let land = link.land { regionView.show(land.name, seed: land.seed, settled: link.settled, sights: link.sights) }
        // Escape closes the window in front, and then goes back to the city.
        let (wasTyping, front) = (chat.isTyping, windows.frontWindow)
        windows.update()
        if windows.isOpen(founding.frame) { founding.refresh() }
        let own = link.cityID.flatMap(RegionLand.Quarter.init(rawValue:))
        let isCovered = windows.contains(GetMousePosition())
        let bottom = screen?.status.origin.y ?? Float(GetScreenHeight())
        regionView.update(bottom: bottom, own: own, canFound: link.stage == .withoutCity && foundingName == nil, takesInput: !windows.hasModal, isCovered: isCovered)
        // What the city's bar opens is over the city.
        if isShowingRegion, let screen, let action = screen.updateBar(elapsed, takesInput: !windows.hasModal && !isCovered) {
            show(region: false)
            screen.carryOut(action)
        }
        guard isShowingRegion else { return }
        if !wasTyping, !windows.hasModal, IsKeyPressed(.t) { openChat() }
        guard IsKeyPressed(.escape) else { return }
        if let front {
            if front !== progress.frame { windows.close(front) }
        } else if screen != nil {
            show(region: false)
        } else {
            onEscape?()
        }
    }

    // MARK: Founding

    private func found(_ name: String, in quarter: RegionLand.Quarter) {
        foundingName = name
        link.found(quarter, name: name) { [weak self] answer in
            guard let self else { return }
            foundingName = nil
            if case .refused(let reason) = answer, link.stage == .withoutCity {
                notice.show(gameText.string(RegionText.notFounded), reason, in: windows)
            }
        }
    }

    // MARK: What's said

    /// Says something to everyone in the region, then tells why it wasn't said, or nil.
    func say(_ text: String, then answer: @escaping (String?) -> Void) {
        link.chat(text) { heard in
            switch heard {
            case .city: answer(nil)
            case .refused("tooFast"): answer(gameText.string(RegionText.saidTooFast))
            case .refused: answer(gameText.string(RegionText.unsayable, ChatText.maxLength))
            case nil: answer(gameText.string(RegionText.notSaid))
            }
        }
    }

    private func hear() {
        link.onNews = { [unowned self] news in
            switch news {
            case .said(let name, let text): hearSaid(gameText.string(RegionText.said, name, text))
            case .announced(let text): hearSaid(gameText.string(RegionText.hostSaid, text))
            case .elected(let name, let city): advise(gameText.string(RegionText.elected, name, city))
            }
        }
    }

    private func hearSaid(_ line: String) {
        chat.add(line)
        if !windows.isOpen(chat.frame) || windows.isMinimized(chat.frame) { advise(line, link: Self.chatLink) }
    }

    /// Puts a line on the ticker, or keeps it until there is one.
    func advise(_ text: String, link: String? = nil) {
        if let screen { screen.advise(text, link: link) } else { waitingNews.append((text, link)) }
    }

    // MARK: Each frame

    func update() {
        let elapsed = GetFrameTime()
        link.update(Double(elapsed))
        showCity()
        showProgress(elapsed)
        if isShowingRegion {
            updateRegion(elapsed)
            screen?.run(elapsed)
            return
        }
        guard let screen else {
            splash.manager.update()
            if IsKeyPressed(.escape) { onLeave?() }
            return
        }
        screen.handleInput(elapsed)
        if screen.takesKeys {
            let control = IsKeyDown(.leftControl) || IsKeyDown(.rightControl)
            if control, IsKeyPressed(.s) { screen.advise(gameText.string(RegionText.hostKeepsCity)) }
            if control, IsKeyPressed(.o) { screen.advise(gameText.string(RegionText.hostOpensCities)) }
            if !control, IsKeyPressed(.t) { openChat() }
        }
        screen.run(elapsed)
    }

    func openChat() {
        screen?.view.cancelStroke()
        chat.open(in: windows)
    }

    // Puts the city on the screen, or the copy the host sent in place of it, looked at from the
    // same spot.
    private func showCity() {
        guard let city = link.city else {
            // It was given to someone else while the player was away.
            if let screen {
                show(region: true)
                screen.unload()
                self.screen = nil
            }
            return
        }
        guard city !== screen?.city else { return }
        let old = screen
        let orders = CityOrders(city: city) { [unowned self] command, answer in order(command, then: answer) }
        let opened = CityScreen(orders: orders, pace: HostPace(link: link) { [unowned self] speed in onSpeed?(speed) }, assets: assets)
        opened.add(progress.frame, dims: true, closesWithEscape: false)
        opened.isTyping = { [unowned self] in chat.isTyping }
        opened.onEscape = { [unowned self] in onEscape?() }
        opened.onLink = { [unowned self] link in if link == Self.chatLink { openChat() } else { onLink?(link) } }
        opened.cityPanel.mayor = name
        // A player who was looking at the region goes to a city that's new to them, and stays
        // where they are for one that's only sent again.
        if old == nil { show(region: false) }
        let wasTalking = !isShowingRegion && windows.isOpen(chat.frame)
        if old == nil { for frame in splash.manager.windows { splash.manager.close(frame) } }
        screen = opened
        arrivalLeft = Self.arrivalSeconds
        onScreen?(opened)
        onLetIn?(city.name)
        if let old {
            opened.look(as: old)
            old.unload()
        } else {
            opened.advise(gameText.string(isNewToOffice ? RegionText.took : .back, name, city.name))
            gameLog.info("Playing \(city.name) in the region, over the \(link.keyExchange?.rawValue ?? "unknown") key exchange")
        }
        if wasTalking { chat.open(in: windows) }
        for news in waitingNews { opened.advise(news.text, link: news.link) }
        waitingNews = []
    }

    private func showProgress(_ elapsed: Float) {
        guard let showing = showing() else {
            windows.close(progress.frame)
            return
        }
        windows.close(founding.frame)
        if link.stage == .playing { arrivalLeft -= elapsed }
        // What was open over the city waits behind, and an unanswered stroke is dropped.
        if !windows.isOpen(progress.frame) { screen?.view.cancelStroke() }
        progress.isOverCity = screen != nil
        progress.show(showing, in: windows)
    }

    // The steps on the way, each with its share of the bar. Waiting for the host to decide can't
    // be measured, so the bar stands still for it.
    private func showing() -> ProgressWindow.Showing? {
        func step(_ text: RegionText, _ share: Double) -> ProgressWindow.Showing {
            .progress(gameText.string(text), detail: screen == nil ? "" : gameText.string(RegionText.keepTrying), share: share)
        }
        switch link.stage {
        case .connecting: return .progress(gameText.string(RegionText.connecting, region.address), detail: step(.broken, 0).detail, share: 0.05)
        case .securing: return step(.securing, 0.15)
        case .waitingForTrust: return .progress(gameText.string(RegionText.waitingForTrust, name), detail: gameText.string(RegionText.yourKey, identity.publicIdentity.shortKey), share: 0.25)
        case .withoutCity:
            if let foundingName { return .progress(gameText.string(RegionText.founding, foundingName), detail: "", share: 0.35) }
            isNewToOffice = true
            onLetIn?(nil)
            show(region: true)
            return nil
        case .receiving(let share): return step(.receiving, 0.4 + 0.3 * share)
        case .catchingUp(let share): return step(.catchingUp, 0.7 + 0.3 * share)
        case .playing: return arrivalLeft > 0 ? .progress(gameText.string(RegionText.arrived, name), detail: "", share: 1) : nil
        case .broken: return step(.broken, 0)
        case .ended(.left): return nil
        case .ended(let end): return .stopped(RegionText.text(for: end, region: region, version: version))
        }
    }

    private func order(_ command: CityCommand, then answer: @escaping CityOrders.Answer) {
        link.request(command) { [weak self] heard in
            switch heard {
            case .city(let result): answer(result)
            case .refused(let reason):
                let isTooFast = reason == "tooFast"
                self?.screen?.advise(isTooFast ? gameText.string(RegionText.tooFast) : gameText.string(RegionText.notDone, reason))
                answer(nil)
            // The connection broke first, which the progress window says.
            case nil: answer(nil)
            }
        }
    }

    func draw() {
        if isShowingRegion {
            regionView.refresh()
            splash.draw { [self] in
                regionView.draw()
                screen?.drawBar()
            }
        } else if let screen {
            screen.draw()
        } else {
            splash.draw()
        }
    }
}

extension ProgressWindow.Showing {
    fileprivate var detail: String { if case .progress(_, let detail, _) = self { detail } else { "" } }
}

/// The host's clock, which a window doesn't stop. Only the host
/// sets it, so what to do when it's asked for is the session's. `RegionLink` runs the
/// city as the host says, so there's nothing left to do here each frame.
@MainActor
final class HostPace: CityPace {
    private let link: RegionLink
    private let onAsked: (GameSpeed) -> Void
    let waitsForWindows = false

    init(link: RegionLink, onAsked: @escaping (GameSpeed) -> Void) {
        (self.link, self.onAsked) = (link, onAsked)
    }

    var speed: GameSpeed { link.speed }
    var resumeSpeed: GameSpeed { speed == .paused ? .normal : speed }
    func choose(_ speed: GameSpeed) { onAsked(speed) }
    func run(_ city: CitySimulation, _ elapsed: Float) {}
}
