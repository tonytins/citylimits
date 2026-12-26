import CityLimitsCore
import CityLimitsNetwork
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Hosting a region, which the host plays in while others come and go, or only watches over. It runs
/// on a thread of its own, and the host's city joins it as any other mayor's does.
@MainActor
final class HostSession {
    // What a program that's ending gives the region to save and let everyone go.
    private static let closingSeconds = 15.0
    private static let deskLink = "desk"

    private let region: OwnRegion
    private let port: Int
    private let identity: Identity
    private let assets: GameAssets
    private let version: String
    private let photosFolder: URL
    private let words: TickerText
    private let showsTips: Bool
    private let definitions: CityDefinitions
    private(set) var leaving: RegionLeave?

    private var hosted: HostedRegion
    private var play: RegionPlay?
    private let splash: SplashWindows
    private let chat = ChatWindow()
    private let progress = ProgressWindow()
    private let desk: HostDeskWindow
    private let elect = ElectWindow()
    private let confirm = ConfirmWindow()
    private let leaveWindow = LeaveWindow()
    private let notice = NoticeWindow()
    private let mods = ModsWindow()
    private let menu = RegionMenuWindow(document: "hostmenu")
    // Set once the host has chosen to close the region.
    private var closing: RegionLeave?
    // Set when the host has left their city, which is put away once the frame is done with it.
    private var isDonePlaying = false
    // The host's own city, as of the last frame.
    private var ownCity: String?
    // The mods whose scripts the host has been told were stopped.
    private var stoppedScripts: Set<String> = []
    // Whether the host has been taken into the region, which happens by itself once.
    private var hasEntered = false
    // Whether they're on the way in, so nothing else is shown meanwhile.
    private var isEntering = false
    // Whether the desk was on the screen, as of the last frame, so it goes along from city to city.
    private var showsDesk = false

    private var me: String { identity.publicIdentity.fingerprint }
    private var windows: WindowManager { play?.windows ?? splash.manager }

    init(_ region: OwnRegion, port: Int, identity: Identity, assets: GameAssets, version: String, definitions: CityDefinitions, photosFolder: URL, words: TickerText, showsTips: Bool, splash: SplashWindows) {
        (self.region, self.port, self.identity, self.assets, self.version, self.definitions) = (region, port, identity, assets, version, definitions)
        (self.photosFolder, self.words, self.showsTips, self.splash) = (photosFolder, words, showsTips, splash)
        hosted = region.open(port: port, version: version, definitions: definitions)
        desk = HostDeskWindow(name: region.regionName, port: port, me: identity.publicIdentity.fingerprint)
        hear()
        chat.onSay = { [unowned self] text, answer in say(text, then: answer) }
        desk.onChoice = { [unowned self] choice in carryOut(choice) }
        desk.onClose = { [unowned self] in if play == nil { askToClose(.toMenu) } else { windows.close(desk.frame) } }
        (progress.title, progress.stoppedTitle) = (.hostTitle, .notHostedTitle)
        progress.onLeave = { [unowned self] in
            if case .closed = hosted.stage { leaving = closing ?? .toMenu } else { close(.toMenu) }
        }
        progress.onTryAgain = { [unowned self] in tryAgain() }
        menu.onChoice = { [unowned self] choice in
            switch choice {
            case .desk: openDesk()
            case .chat: play?.openChat()
            case .leave: askToClose(.toMenu)
            case .quit: askToQuit()
            case .mods: break
            }
        }
        gameLog.info("Hosting \(region.regionName) on port \(port)")
    }

    private func tryAgain() {
        splash.manager.close(progress.frame)
        closing = nil
        stoppedScripts = []
        hosted = region.open(port: port, version: version, definitions: definitions)
        hear()
    }

    /// Closes the region if it isn't yet, waiting for it to be saved, and releases what the
    /// session drew with. Call before `CloseWindow`.
    func unload() {
        stopPlaying()
        if !hosted.waitUntilClosed(seconds: Self.closingSeconds) { warn("The region took too long to close. It opens again from its last save and its log.") }
    }

    // MARK: What happens in the region

    private func hear() {
        hosted.onWarning = { text in warn(text) }
        hosted.onNotice = { [unowned self] notice in
            switch notice {
            case .waiting(let visitor): play?.advise(visitor.role.waiting(visitor.name), link: Self.deskLink)
            // Who comes to watch is news to every player, the host among them.
            case .joined(let visitor) where visitor.fingerprint != me && visitor.role == .mayor: play?.advise(visitor.role.line(.arrivedNews, visitor.name))
            case .left(let visitor) where visitor.fingerprint != me && visitor.role == .mayor: play?.advise(visitor.role.line(.leftNews, visitor.name))
            case .founded(let visitor, _, let name) where visitor.fingerprint != me:
                play?.advise(visitor.role.line(.foundedNews, visitor.name, name))
            // The console is about the host's own city.
            case .scriptSaid(let line, let city):
                gameLog.info("\(city): \(line)")
                if city == ownCity { play?.screen?.sayInConsole(line) }
            case .scriptStopped(let mod, let city, let reason):
                if city == ownCity { play?.screen?.sayInConsole("\(mod)'s script was stopped: \(reason)") }
                // It most likely stops in every city, and once is enough to know.
                guard stoppedScripts.insert(mod).inserted else { return }
                let line = gameText.string(AlertText.scriptStopped, mod)
                if let play { play.advise(line) } else { desk.say(line, isProblem: true) }
            // A host who plays hears it as a mayor does.
            case .said(let visitor, let text) where play == nil:
                let line = visitor.role.saying(text, by: visitor.name)
                chat.add(line)
                if !windows.isOpen(chat.frame) { desk.say(line) }
            default: break
            }
        }
    }

    private func say(_ text: String, then answer: @escaping (String?) -> Void) {
        if let play { return play.say(text, then: answer) }
        hosted.ask { host throws(FormatError) in try host.announce(text) } then: { [weak self] result in
            switch result {
            case .success:
                self?.chat.add(gameText.string(RegionText.hostSaid, text))
                answer(nil)
            case .failure: answer(gameText.string(RegionText.unsayable, ChatText.maxLength))
            }
        }
    }

    // MARK: What the host decides

    private func carryOut(_ choice: HostDeskWindow.Choice) {
        switch choice {
        case .invite(let role, let address, let port):
            ask { host throws(FormatError) in try host.invite(address: address, port: port, as: role).text } then: { [unowned self] invite in
                SetClipboardText(invite)
                desk.say(gameText.string(role == .agent ? RegionText.agentInviteCopied : .inviteCopied))
            }
        case .letIn(let player): ask { host throws(FormatError) in try host.trust(player.fingerprint) }
        case .remove(let player):
            // Someone who was never let in loses nothing.
            guard player.state != .waiting else { return remove(player) }
            let city = player.city.flatMap { id in hosted.standing?.cities.first { $0.id == id }?.name }
            confirm.ask(
                gameText.string(RegionText.removeTitle, player.name),
                city.map { gameText.string(RegionText.removeCost, $0) } ?? gameText.string(RegionText.removeCostNoCity),
                yes: gameText.string(RegionText.remove), no: gameText.string(ButtonText.cancel), in: windows
            ) { [unowned self] isYes in if isYes { remove(player) } }
        case .elect(let player):
            guard let standing = hosted.standing else { return }
            elect.open(for: player, standing, in: windows) { [unowned self] city in
                ask { host throws(FormatError) in try host.elect(player.fingerprint, mayorOf: city.id) }
            }
        case .speed(let speed): set(speed: speed)
        case .disasters(let isOn): ask { host throws(FormatError) in try host.set(disasters: isOn ? Set(Disaster.allCases) : []) }
        case .agents(let access):
            ask { host throws(FormatError) in try host.set(agents: access) } then: { [unowned self] in
                if access != .off { desk.say(gameText.string(RegionText.agentsAbout)) }
            }
        case .requiresHybrid(let isOn): ask { host throws(FormatError) in try host.set(requiresHybrid: isOn) }
        case .play: enter()
        case .mods: if let standing = hosted.standing { mods.open(standing.mods, of: region.regionName, in: windows) }
        case .chat:
            if let play { play.openChat() } else { chat.open(in: windows) }
        case .close: askToClose(.toMenu)
        }
    }

    private func set(speed: GameSpeed) { ask { host throws(FormatError) in try host.set(speed: speed) } }
    private func remove(_ player: RegionHost.Player) { ask { host throws(FormatError) in try host.remove(player.fingerprint) } }

    // Asks the region for something. What's wrong, if anything, is said where the host asked.
    private func ask<Value: Sendable>(
        _ work: @escaping @Sendable (RegionHost) throws(FormatError) -> Value, then done: @escaping (Value) -> Void = { (_: Value) in }
    ) {
        desk.say("")
        hosted.ask(work) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let value): done(value)
            case .failure(let problem):
                desk.say(problem.message, isProblem: true)
                if !desk.isShown(in: windows) { play?.advise(problem.message) }
            }
        }
    }

    // MARK: The host's own city

    // The host plays in their own region as any mayor does, and takes a place among them.
    private func enter() {
        guard !isEntering, play == nil else { return }
        isEntering = true
        let (me, name) = (me, region.name)
        hosted.ask { host throws(FormatError) in try host.admit(me, name: name) } then: { [weak self] result in
            guard let self else { return }
            isEntering = false
            switch result {
            case .success: startPlaying()
            case .failure(let problem): desk.say(problem.message, isProblem: true)
            }
        }
    }

    // Whether there's a place for the host, if they haven't one already.
    private func hasRoom(_ standing: HostedRegion.Standing) -> Bool {
        let mayors = standing.players.filter { $0.role == .mayor && $0.state != .waiting }
        return mayors.contains { $0.fingerprint == me } || mayors.count < standing.size.count
    }

    private func startPlaying() {
        guard play == nil, closing == nil, let standing = hosted.standing else { return }
        for frame in splash.manager.windows { splash.manager.close(frame) }
        let own = RegionPlay(
            KnownRegion(address: "localhost", port: port, host: standing.host), code: nil, name: region.name, identity: identity, assets: assets,
            version: version, art: ArtCache(ofRegion: region.place.folder), photosFolder: photosFolder, splash: splash, chat: chat, words: words, showsTips: showsTips)
        own.onLeave = { [unowned self] in isDonePlaying = true }
        own.onSpeed = { [unowned self] speed in set(speed: speed) }
        own.onEscape = { [unowned self] in menu.open(keyExchange: play?.keyExchange, in: windows) }
        own.onLink = { [unowned self] link in if link == Self.deskLink { openDesk() } }
        own.onScreen = { [unowned self] screen in
            for frame in [menu.frame, elect.frame, notice.frame, mods.frame, leaveWindow.frame] { screen.add(frame, dims: true) }
            screen.add(confirm.frame, dims: true, closesWithEscape: false)
            let isTyping = screen.isTyping
            screen.isTyping = { [unowned self] in isTyping() || desk.isTyping }
            screen.offerHosting(isShown: { [unowned self] in desk.isShown(in: windows) }) { [unowned self] in toggleDesk() }
            if showsDesk { openDesk() }
            screen.offerConsole(isAlone: false) { [unowned self] command, answer in cheat(command, then: answer) }
        }
        play = own
        // It's there from the start, to invite others from.
        showsDesk = true
    }

    // What the host types in the console is done to their own city, by the region, which tells the
    // others of a cheat.
    private func cheat(_ command: CityCommand, then answer: @escaping CityOrders.Answer) {
        guard let id = hosted.standing?.players.first(where: { $0.fingerprint == me })?.city else { return answer(nil) }
        hosted.ask { host throws(FormatError) in try host.perform(command, in: id) } then: { result in answer(try? result.get()) }
    }

    private func openDesk() { desk.open(isAlone: false, in: windows) }

    private func toggleDesk() {
        if desk.isShown(in: windows) { windows.close(desk.frame) } else { openDesk() }
    }

    private func stopPlaying() {
        guard let play else { return }
        let hasCity = ownCity != nil || play.ownCity != nil
        play.unload()
        (self.play, isDonePlaying) = (nil, false)
        // One who only watches over the region leaves their place to someone who'd play.
        if closing == nil, !hasCity {
            let me = me
            ask { host throws(FormatError) in try host.remove(me) }
        }
    }

    // MARK: Closing

    // The mayors who'd have to stop playing.
    private var others: [RegionHost.Player] {
        hosted.standing?.players.filter { $0.state == .here && $0.role == .mayor && $0.fingerprint != me } ?? []
    }

    /// Asks before the game quits, as when the window's close button is pressed. With others in the
    /// region, the question is about them.
    func askToQuit() {
        if case .closed = hosted.stage { return leaving = .quit }
        // It's being saved, and the game quits after it.
        guard closing == nil else { return closing = .quit }
        guard others.isEmpty else { return askToClose(.quit) }
        play?.screen?.view.cancelStroke()
        leaveWindow.askToQuit(in: windows) { [unowned self] in close(.quit) }
    }

    private func askToClose(_ leave: RegionLeave) {
        let others = others
        guard let first = others.first else { return close(leave) }
        confirm.ask(
            gameText.string(RegionText.closeTitle),
            others.count == 1 ? gameText.string(RegionText.closeCost, first.name) : gameText.string(RegionText.closeCostMany, others.count),
            yes: gameText.string(RegionText.closeRegion), no: gameText.string(ButtonText.cancel), in: windows
        ) { [unowned self] isYes in if isYes { close(leave) } }
    }

    private func close(_ leave: RegionLeave) {
        isDonePlaying = true
        for frame in splash.manager.windows { splash.manager.close(frame) }
        closing = leave
        // It can't be hurried once it's being saved.
        progress.canLeave = false
        hosted.close()
    }

    // MARK: Each frame

    func update() {
        hosted.update()
        switch hosted.stage {
        case .opening: progress.show(.progress(gameText.string(RegionText.opening, region.regionName), detail: "", share: 0.5), in: splash.manager)
        case .open(let standing):
            if closing == nil { follow(standing) } else { progress.show(.progress(gameText.string(RegionText.saving), detail: "", share: 0.8), in: splash.manager) }
        case .closed(nil): leaving = closing ?? .toMenu
        case .closed(let problem?): showClosed(problem)
        }
        if let play {
            play.update()
            // It waits for a city, so it's not in the way of founding one.
            if play.screen != nil { showsDesk = desk.isShown(in: windows) }
            if isDonePlaying { stopPlaying() }
            return
        }
        splash.update()
        guard IsKeyPressed(.escape), !splash.manager.tookInput, let front = splash.manager.frontWindow else { return }
        if front === desk.frame {
            askToClose(.toMenu)
        } else if front === chat.frame {
            chat.close(in: splash.manager)
        } else if front !== confirm.frame, front !== progress.frame {
            splash.manager.close(front)
        }
    }

    // The region stopped by itself, or never opened.
    private func showClosed(_ problem: FormatError) {
        stopPlaying()
        for frame in splash.manager.windows where frame !== progress.frame { splash.manager.close(frame) }
        progress.canLeave = true
        progress.show(.stopped(problem.message), in: splash.manager)
    }

    private func follow(_ standing: HostedRegion.Standing) {
        desk.show(standing)
        // The host goes to their city when there's one: at first, and when they're elected to it.
        let city = standing.players.first { $0.fingerprint == me }?.city
        if city != nil, city != ownCity { startPlaying() }
        ownCity = city
        // Without one, they go to find a place for it.
        if !hasEntered, play == nil, hasRoom(standing) { enter() }
        hasEntered = true
        guard !isEntering else { return }
        splash.manager.close(progress.frame)
        if play == nil, !splash.manager.isOpen(desk.frame) { desk.open(isAlone: true, in: splash.manager) }
    }

    /// What's on the screen, for `CITYLIMITS_UI_SNAPSHOT`.
    func snapshot() -> ScreenSnapshot { play?.snapshot(.host) ?? ScreenSnapshot(session: .host, windows: splash.manager.snapshot()) }

    func draw() {
        if let play { play.draw() } else { splash.draw() }
    }
}
