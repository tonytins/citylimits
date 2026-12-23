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

/// What's different for a player who has a region to themselves, where every city may be theirs.
struct SoloRegion {
    let name: String
    /// Founds a city and makes the player its mayor, then tells why it couldn't, or nil.
    let found: (RegionLand.Quarter, _ name: String, _ then: @escaping (String?) -> Void) -> Void
    /// Makes the player mayor of a city, or says false when it has another.
    let move: (RegionLand.Quarter, _ then: @escaping (Bool) -> Void) -> Void
    let save: () -> Void
}

/// A player in a region, from connecting to leaving: their own city, the others they visit, and the
/// region around them. The host has the cities and the clock, and the open one here is a copy, so
/// there's nothing here to save or to open, and the host answers every order. The sessions that
/// join a region, host one, and play one alone each own one; the city's screen is the one play and the editor share.
@MainActor
final class RegionPlay {
    // How long the progress window stays over the city once it's there, so a connection that
    // breaks on the way in is seen to.
    private static let arrivalSeconds: Float = 1
    private static let chatLink = "chat"
    // How often the region view asks how the cities look.
    private static let lookSeconds: Float = 5
    // How often FNN does, while a city is on the screen. The pictures that come with it aren't needed,
    // so it asks seldom.
    private static let newsSeconds: Float = 60

    private let name: String
    private let region: KnownRegion
    private let identity: Identity
    private let assets: GameAssets
    private let version: String
    private let photosFolder: URL
    private let splash: SplashWindows
    // None where there's nobody to talk to.
    private let chat: ChatWindow?
    private let solo: SoloRegion?
    private let connect: () -> RegionLink

    private var link: RegionLink
    private(set) var screen: CityScreen?
    // Whose city the screen is of.
    private var shown: RegionLand.Quarter?
    // Where the player left each city they've been to, to come back to.
    private var looks: [RegionLand.Quarter: CityScreen.Look] = [:]
    private let progress = ProgressWindow()
    private let founding = FoundWindow()
    private let regionView = RegionView()
    private let regionSwitch = RegionSwitch()
    private let notice = NoticeWindow()
    private let mods = ModsWindow()
    // The name of the city asked for, until the host has answered.
    private var foundingName: String?
    // Whether the player came in with no city, so the one they get is new to them.
    private var isNewToOffice = false
    private var arrivalLeft: Float = 0
    /// Whether the region is on the screen, and not the player's city, which goes on meanwhile.
    private var isShowingRegion = false
    private var untilLook: Float = 0
    // FNN covers the region, whichever of its cities is on the screen.
    private var regionDesk: RegionDesk
    private let words: TickerText
    private var newsRandom = SystemRandomNumberGenerator()
    private var untilNewsLook: Float = 0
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

    private var own: RegionLand.Quarter? { link.cityID.flatMap(RegionLand.Quarter.init(rawValue:)) }
    /// What the player's own city is called, if they have one.
    var ownCity: String? { own.flatMap { link.settled[$0] } }
    // Whether another city than the one on the screen is on its way because the player asked.
    private var isTravelling: Bool {
        switch link.stage {
        case .receiving, .catchingUp: shown != link.visiting ?? own && (shown != nil || link.visiting != nil)
        default: false
        }
    }

    // What the city on its way is called, for one that takes another's place.
    private var destination: String? { isTravelling ? (link.visiting ?? own).flatMap { link.settled[$0] } : nil }

    init(
        _ region: KnownRegion, code: String?, name: String, identity: Identity, assets: GameAssets, version: String, art: ArtCache, photosFolder: URL,
        splash: SplashWindows, chat: ChatWindow?, dial: LineDialer.Dial? = nil, solo: SoloRegion? = nil, words: TickerText
    ) {
        (self.words, regionDesk) = (words, RegionDesk(headlines: words.regionHeadlines))
        (self.region, self.name, self.identity, self.assets, self.version) = (region, name, identity, assets, version)
        (self.splash, self.chat, self.solo, self.photosFolder) = (splash, chat, solo, photosFolder)
        connect = { RegionLink(region, identity, code: code, name: name, version: version, art: art, dial: dial) }
        link = connect()
        hear()
        progress.onLeave = { [unowned self] in if isTravelling, link.visiting != nil { endVisit() } else { onLeave?() } }
        progress.onTryAgain = { [unowned self] in
            windows.close(progress.frame)
            link = connect()
            hear()
        }
        founding.onStart = { [unowned self] name, quarter in found(name, in: quarter) }
        regionView.onPick = { [unowned self] quarter in founding.open(for: quarter, in: windows) }
        regionView.onVisit = { [unowned self] quarter in go(to: quarter) }
        regionView.onChat = chat.map { _ in { [unowned self] in openChat() } }
        // Alone, every city nobody else has is the player's.
        if solo != nil { (regionView.noMayor, progress.title, progress.stoppedTitle) = (RegionRole.mayor.line(.mayor, name), .menuTitle, .notHostedTitle) }
        regionView.onLeave = { [unowned self] in onLeave?() }
        regionSwitch.onPick = { [unowned self] region in show(region: region) }
    }

    /// Lets go of the region, and releases what it drew with. Call before `CloseWindow`.
    func unload() {
        link.leave()
        for frame in [progress.frame, founding.frame, notice.frame, mods.frame, chat?.frame].compactMap(\.self) { splash.manager.close(frame) }
        regionView.unload()
        screen?.unload()
    }

    // MARK: The region

    // Each has windows of its own, and what's said goes along from one to the other.
    private func show(region: Bool) {
        guard region != isShowingRegion else { return }
        let wasTalking = isTalking
        for frame in [chat?.frame, progress.frame, founding.frame].compactMap(\.self) { windows.close(frame) }
        screen?.view.cancelStroke()
        isShowingRegion = region
        untilLook = 0
        if wasTalking { chat?.open(in: windows) }
    }

    private var isTalking: Bool { chat.map { windows.isOpen($0.frame) } ?? false }

    // What's on the screen stays there until the other city has come.
    private func go(to quarter: RegionLand.Quarter) {
        if quarter == shown {
            show(region: false)
        } else if quarter == own {
            endVisit()
        } else if let solo {
            solo.move(quarter) { [weak self] isTheirs in if !isTheirs { self?.link.visit(quarter) } }
        } else {
            link.visit(quarter)
        }
    }

    private func endVisit() {
        link.endVisit()
        // Changing one's mind before having left.
        if let shown, shown == own { go(to: shown) }
    }

    // Asks how the cities look, every few seconds while they're on the screen.
    private func lookAround(_ elapsed: Float) {
        untilLook = max(0, untilLook - elapsed)
        if untilLook == 0, link.look() { untilLook = Self.lookSeconds }
    }

    // The region on a city's Neighbours map.
    private func around(_ quarter: RegionLand.Quarter) -> RegionAround? {
        guard let land = link.land else { return nil }
        let (sights, settled, canFound) = (sights, link.settled, canFound)
        let cities = settled.reduce(into: [RegionLand.Quarter: RegionAround.City]()) { cities, city in
            let sight = sights[city.key]
            cities[city.key] = RegionAround.City(name: city.value, sight: sight, mayor: sight.flatMap { regionView.mayorLine($0.mayor) })
        }
        let ways = RegionLand.Quarter.allCases.reduce(into: [RegionLand.Quarter: RegionAround.Way]()) { ways, other in
            guard other != quarter else { return }
            if settled[other] == nil {
                if canFound { ways[other] = .found }
            } else if other == own {
                ways[other] = .goBack
            } else {
                ways[other] = solo != nil && sights[other]?.mayor == nil ? .play : .visit
            }
        }
        return RegionAround(name: solo?.name ?? land.name, land: land.ground, quarter: quarter, cities: cities, ways: ways)
    }

    private func updateRegion(_ elapsed: Float) {
        lookAround(elapsed)
        if let land = link.land { regionView.show(land.name, land: land.ground, settled: link.settled, sights: sights) }
        // Escape closes the window in front, and then goes back to the city.
        let (wasTyping, front) = (chat?.isTyping == true, windows.frontWindow)
        splash.update()
        if windows.isOpen(founding.frame) { founding.refresh() }
        let isCovered = windows.contains(GetMousePosition())
        regionSwitch.show(region: true, hasCity: screen != nil)
        if !windows.hasModal, !isCovered { regionSwitch.update(bottom: barTop) }
        guard isShowingRegion else { return }
        regionView.update(bottom: barTop - regionSwitch.height, own: own, hasCity: screen != nil, canFound: canFound, about: gameText.string(about), takesInput: !windows.hasModal, isCovered: isCovered)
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

    // The top of the city's bar, or the bottom of the screen without one.
    private var barTop: Float { screen?.status.origin.y ?? Float(GetScreenHeight()) }

    // MARK: Founding

    // How the cities look. A player alone isn't marked as in the city they have open, since they
    // have every city that's nobody else's.
    private var sights: [RegionLand.Quarter: CitySight] {
        var sights = link.sights
        if solo != nil, let own, let sight = sights[own] { sights[own] = CitySight(people: sight.people, mayor: nil, picture: sight.picture) }
        return sights
    }

    // What the region view says a click does.
    private var about: RegionText {
        let isFull = link.settled.count == RegionLand.Quarter.allCases.count
        if link.role == .spectator { return .watchCity }
        if solo != nil { return isFull ? .pickToPlay : link.settled.isEmpty ? .pickQuarter : .pickOrFound }
        return !canFound ? .pickCity : isFull ? .noQuarters : .pickQuarter
    }

    // Someone without a city may be visiting one.
    private var canFound: Bool { link.role == .mayor && (own == nil || solo != nil) && foundingName == nil && (link.stage == .withoutCity || link.stage == .playing) }

    private func found(_ name: String, in quarter: RegionLand.Quarter) {
        foundingName = name
        if let solo {
            let wasNew = isNewToOffice
            isNewToOffice = true
            return solo.found(quarter, name) { [weak self] problem in
                guard let self else { return }
                foundingName = nil
                guard let problem else { return }
                isNewToOffice = wasNew
                notice.show(gameText.string(RegionText.notFounded), problem, in: windows)
            }
        }
        link.found(quarter, name: name) { [weak self] answer in
            guard let self else { return }
            foundingName = nil
            if case .refused(let reason) = answer, own == nil {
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
            case .said(let name, let role, let text): hearSaid(role.saying(text, by: name))
            case .watching(let name, let role): advise(role.line(role == .agent ? .agentNews : .spectatorNews, name))
            case .announced(let text): hearSaid(gameText.string(RegionText.hostSaid, RegionRole.withoutIcons(text)))
            case .elected(let name, let city): advise(RegionRole.mayor.line(.elected, name, city))
            }
        }
    }

    private func hearSaid(_ line: String) {
        guard let chat else { return }
        chat.add(line)
        if !windows.isOpen(chat.frame) || windows.isMinimized(chat.frame) { advise(line, link: Self.chatLink) }
    }

    /// Puts a line on the ticker, or keeps it until there is one.
    func advise(_ text: String, link: String? = nil) {
        if let screen { screen.advise(text, link: link) } else { waitingNews.append((text, link)) }
    }

    // FNN's headline for the ticker, when it has one. While the region can't be reached it has none.
    private func nextRegionNews() -> NewsItem? {
        guard link.stage == .playing else { return nil }
        let sights = link.sights
        let cities = link.settled.reduce(into: [RegionLand.Quarter: CityCoverage]()) { cities, city in
            let sight = sights[city.key]
            cities[city.key] = CityCoverage(name: city.value, people: sight?.people, isMayorAway: sight?.mayor?.isHere == false)
        }
        return regionDesk.next(covering: cities, shown: shown, random: &newsRandom)
    }

    // Nothing changes while the region is paused, or has no city but the one shown.
    private func lookForNews(_ elapsed: Float) {
        untilNewsLook = max(0, untilNewsLook - elapsed)
        guard untilNewsLook == 0, link.speed != .paused, link.settled.count > 1 else { return }
        if link.look() { untilNewsLook = Self.newsSeconds }
    }

    // MARK: Each frame

    func update() {
        let elapsed = GetFrameTime()
        link.update(Double(elapsed))
        showCity()
        // Its mayor may rename it.
        if link.visiting != nil, let screen, shown == link.visiting { screen.barName = gameText.string(RegionText.visiting, screen.city.name) }
        showProgress(elapsed)
        if isShowingRegion {
            updateRegion(elapsed)
            screen?.run(elapsed)
            return
        }
        guard let screen else {
            splash.update()
            if IsKeyPressed(.escape) { onLeave?() }
            return
        }
        if screen.neighbours.isShown(in: screen.windows) { lookAround(elapsed) } else { untilLook = 0 }
        if screen.windows.isOpen(founding.frame) { founding.refresh() }
        lookForNews(elapsed)
        regionSwitch.show(region: false, hasCity: true)
        screen.handleInput(elapsed)
        if screen.takesKeys {
            let control = IsKeyDown(.leftControl) || IsKeyDown(.rightControl)
            if control, IsKeyPressed(.s) { if let solo { solo.save() } else { screen.advise(gameText.string(RegionText.hostKeepsCity)) } }
            if control, IsKeyPressed(.o) { screen.advise(gameText.string(RegionText.hostOpensCities)) }
            if !control, IsKeyPressed(.t) { openChat() }
        }
        screen.run(elapsed)
    }

    /// Shows the mods the region runs on, once its rules have come.
    func openMods() {
        guard let running = link.mods, let land = link.land else { return }
        mods.open(running, of: solo?.name ?? land.name, in: windows)
    }

    func openChat() {
        guard let chat else { return }
        screen?.view.cancelStroke()
        chat.open(in: windows)
    }

    // Puts the city on the screen, or the copy the host sent in place of it, looked at from the
    // same spot.
    private func showCity() {
        guard let city = link.city else {
            // A visit ended with no city to go back to, or the player's was given to someone else
            // while they were away.
            if let screen {
                show(region: true)
                screen.unload()
                (self.screen, shown) = (nil, nil)
            }
            return
        }
        guard city !== screen?.city else { return }
        let old = screen
        let visiting = link.visiting
        let isSame = old != nil && shown == visiting ?? own
        if let old, let shown { looks[shown] = old.look }
        let orders = visiting == nil ? CityOrders(city: city) { [unowned self] command, answer in order(command, then: answer) } : CityOrders(visiting: city)
        let opened = CityScreen(orders: orders, pace: HostPace(link: link, waitsForWindows: solo != nil) { [unowned self] speed in onSpeed?(speed) }, assets: assets, words: words)
        opened.photosFolder = photosFolder
        opened.add(progress.frame, dims: true, closesWithEscape: false)
        opened.add(mods.frame, dims: true)
        opened.isTyping = { [unowned self] in chat?.isTyping == true }
        opened.regionSwitch = regionSwitch
        opened.regionNews = { [unowned self] in nextRegionNews() }
        opened.onEscape = { [unowned self] in onEscape?() }
        opened.onLink = { [unowned self] link in if link == Self.chatLink { openChat() } else { onLink?(link) } }
        opened.add(founding.frame, dims: true)
        opened.add(notice.frame, dims: true)
        opened.neighbours.onGo = { [unowned self] quarter in go(to: quarter) }
        opened.neighbours.onFound = { [unowned self] quarter in founding.open(for: quarter, in: windows) }
        opened.neighbours.onChat = regionView.onChat
        if let quarter = visiting ?? own {
            opened.neighbours.region = { [unowned self] in around(quarter) }
            opened.mayorNextDoor = { [unowned self] side in quarter.next(to: side).flatMap { link.sights[$0]?.mayor?.name } }
        }
        opened.cityPanel.mayor = visiting == nil ? name : visiting.flatMap { link.sights[$0]?.mayor?.name } ?? (isSame ? old?.cityPanel.mayor : nil)
        // A player who was looking at the region goes to the city that has come, and stays where
        // they are for one that's only sent again.
        if !isSame { show(region: false) }
        let wasTalking = !isShowingRegion && isTalking
        if !isSame { for frame in splash.manager.windows { splash.manager.close(frame) } }
        (screen, shown) = (opened, visiting ?? own)
        // The way from one city to another is short, and nobody's news.
        arrivalLeft = solo == nil && (old == nil || isSame) ? Self.arrivalSeconds : 0
        onScreen?(opened)
        if visiting == nil { onLetIn?(city.name) }
        if let look = shown.flatMap({ looks[$0] }) { opened.look(as: look) }
        old?.unload()
        if !isSame {
            opened.advise(visiting == nil ? RegionRole.mayor.line(isNewToOffice ? .took : .back, name, city.name) : gameText.string(RegionText.visitingNews, city.name))
            if visiting == nil { isNewToOffice = false }
            gameLog.info("\(visiting == nil ? "Playing" : "Visiting") \(city.name) in the region, over the \(link.keyExchange?.rawValue ?? "unknown") key exchange")
        }
        if wasTalking { chat?.open(in: windows) }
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
        // A visit can be thought better of, and what's broken can only be left.
        progress.isOverCity = screen != nil && !(isTravelling && link.visiting != nil)
        progress.title = isTravelling ? .tripTitle : .progressTitle
        progress.show(showing, in: windows)
    }

    // The steps on the way, each with its share of the bar. Waiting for the host to decide can't
    // be measured, so the bar stands still for it.
    private func showing() -> ProgressWindow.Showing? {
        func step(_ text: RegionText, _ share: Double) -> ProgressWindow.Showing {
            .progress(gameText.string(text), detail: screen == nil || isTravelling ? "" : gameText.string(RegionText.keepTrying), share: share)
        }
        if let foundingName, link.stage == .withoutCity || link.stage == .playing {
            return .progress(gameText.string(RegionText.founding, foundingName), detail: "", share: 0.35)
        }
        // There's nobody to look for or to be let in by.
        if let solo, let share = link.stage.share {
            return .progress(gameText.string(RegionText.opening, destination ?? solo.name), detail: "", share: share)
        }
        switch link.stage {
        case .connecting: return .progress(gameText.string(RegionText.connecting, region.address), detail: step(.broken, 0).detail, share: link.stage.share ?? 0)
        case .securing: return step(.securing, link.stage.share ?? 0)
        case .waitingForTrust: return .progress(gameText.string(RegionText.waitingForTrust, name), detail: gameText.string(RegionText.yourKey, identity.publicIdentity.shortKey), share: link.stage.share ?? 0)
        case .withoutCity:
            isNewToOffice = true
            onLetIn?(nil)
            show(region: true)
            return nil
        case .fetching: return step(.fetching, link.stage.share ?? 0)
        case .receiving: return step(.receiving, link.stage.share ?? 0)
        case .catchingUp: return step(.catchingUp, link.stage.share ?? 0)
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
                let known = CommandRefusal.allCases.first { "\($0)" == reason }?.dealWords
                self?.screen?.advise(reason == "tooFast" ? gameText.string(RegionText.tooFast) : known ?? gameText.string(RegionText.notDone, reason))
                answer(nil)
            // The connection broke first, which the progress window says.
            case nil: answer(nil)
            }
        }
    }

    /// What's on the screen, for `CITYLIMITS_UI_SNAPSHOT`: the region's land with its bar, the
    /// city, or the windows on their own while neither is there yet.
    func snapshot(_ session: ScreenSnapshot.Session) -> ScreenSnapshot {
        if isShowingRegion {
            let panels = [
                ScreenSnapshot.Panel(name: "region", controls: regionView.snapshot()),
                ScreenSnapshot.Panel(name: "regionSwitch", controls: regionSwitch.snapshot(bottom: barTop)),
            ] + (screen.map { [$0.statusPanel()] } ?? [])
            var snapshot = ScreenSnapshot(session: session, windows: splash.manager.snapshot(), panels: panels)
            snapshot.ticker = screen?.tickerLines()
            return snapshot
        }
        return screen?.snapshot(session) ?? ScreenSnapshot(session: session, windows: splash.manager.snapshot())
    }

    func draw() {
        if isShowingRegion {
            regionView.refresh()
            splash.draw(barHeight: regionView.barHeight) { [self] in
                regionView.draw()
                screen?.drawBar()
                regionSwitch.drawAlone(bottom: barTop)
            }
        } else if let screen {
            screen.draw()
        } else {
            splash.draw()
        }
    }
}

extension RegionLink.Stage {
    /// How far along the way to a city this is, from 0 to 1, or nil when it isn't on the way.
    fileprivate var share: Double? {
        switch self {
        case .connecting: 0.05
        case .securing: 0.15
        case .waitingForTrust: 0.25
        case .fetching(let share): 0.25 + 0.15 * share
        case .receiving(let share): 0.4 + 0.3 * share
        case .catchingUp(let share): 0.7 + 0.3 * share
        case .withoutCity, .playing, .broken, .ended: nil
        }
    }
}

extension ProgressWindow.Showing {
    fileprivate var detail: String { if case .progress(_, let detail, _) = self { detail } else { "" } }
}

/// The host's clock, which a window doesn't stop unless the player is alone. Only the host sets it, so what to do when it's asked for is the session's. `RegionLink` runs the
/// city as the host says, so there's nothing left to do here each frame.
@MainActor
final class HostPace: CityPace {
    private let link: RegionLink
    private let onAsked: (GameSpeed) -> Void
    let waitsForWindows: Bool

    init(link: RegionLink, waitsForWindows: Bool, onAsked: @escaping (GameSpeed) -> Void) {
        (self.link, self.waitsForWindows, self.onAsked) = (link, waitsForWindows, onAsked)
    }

    var speed: GameSpeed { link.speed }
    var resumeSpeed: GameSpeed { speed == .paused ? .normal : speed }
    func choose(_ speed: GameSpeed) { onAsked(speed) }
    func run(_ city: CitySimulation, _ elapsed: Float) {}
    // The host keeps the player's time too, and does these for everyone.
    func withdrawOffer(from city: CitySimulation) {}
    func allowPetition(_ ordinance: String, in city: CitySimulation) {}
}
