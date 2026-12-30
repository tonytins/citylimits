import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// A city on the screen: its map in a camera, the tools, the bar and ticker, the mini map, the
/// windows about the city (budget, demand, the data views, queries, help, the city panel, deals, questions, and notices),
/// and the pace it runs at. Playing and editing are sessions that each own
/// one and add their own rules around it; it knows nothing of saving or of either session.
///
/// A frame runs as the session calls it: `handleInput`, then the session's own keys, then `run`.
@MainActor
final class CityScreen {
    // How long what a stroke came to stays beside the pointer once it's let go.
    private static let hintSeconds: Float = 3
    // How long a drawer takes to slide in or out.
    private static let slideSeconds: Float = 0.2
    private static let iconSize = Vector2(x: 110, y: 22)
    // Between the shelf and the mini map.
    private static let shelfGap: Float = 8

    let city: CitySimulation
    let view: CityView
    let windows = WindowManager()
    private lazy var wholeWindows = WholeWindows(windows)
    let confirm = ConfirmWindow()
    let notice = NoticeWindow()
    let status: StatusBar
    let cityPanel: CityPanelWindow
    private let tools: ToolStrip
    private let zoneTypeArt: ZoneTypeArt
    private let buildingArt: BuildingArt
    private let portraits: AdvisorPortraits
    private let miniMap: MiniMap
    private let edges = MapEdges()
    private let data: DataWindow
    let neighbours: NeighboursDrawer
    private let query: QueryWindow
    private let meet: MeetWindow
    private let petition: PetitionWindow
    private let advisor: AdvisorWindow
    private let budget: BudgetWindow
    private let loan: LoanWindow
    private let demand: DemandWindow
    private let deal: DealWindow
    private let discuss: DiscussWindow
    private let sendMoney: SendMoneyWindow
    private let offer: PowerOfferWindow
    private let milestones: MilestonesDrawer
    // What the city has unlocked, until there's a moment to show it.
    private var waitingForSign: [String] = []
    // What the city was already big enough for when it was opened, as with a new mod, which isn't news of its growth.
    private let outgrown: Set<String>
    private let help = HelpWindow()
    private let mayorWindow: MayorWindow
    private let mods: ModDesk
    // Only where the session offers it.
    private var console: ConsoleWindow?

    // Where the last of each kind of disaster struck, and the last of any, for its line to go to.
    private var struck: [CityMessage: (x: Int, y: Int)] = [:]
    private var lastStruck: (x: Int, y: Int)?
    // What went wrong with the last year's money.
    private var budgetTrouble: BudgetTrouble?

    private let orders: CityOrders
    private let pace: any CityPace
    var speed: GameSpeed { pace.speed }
    private var hint: String?
    private var hintLeft: Float = 0
    // Where the last stroke that built something ended, until the pointer leaves that tile.
    private var builtAt: (x: Int, y: Int)?
    private var messages = CityMessageFilter()
    private var playerTime = PlayerTime()
    private let words: TickerText
    private var newsDesk: NewsDesk
    // What the advisors would raise, or nil where the city has nobody to advise.
    private var advisors: AdvisorDesk?
    // Headlines are for show, so they use random numbers of their own, never the city's.
    private var newsRandom = SystemRandomNumberGenerator()

    // The session's own windows: which dim what's behind them, and how to draw one with a region.
    private var dimming: [WindowFrame] = []
    private var drawers: [ObjectIdentifier: (Rectangle) -> Void] = [:]
    // The windows only their own buttons close.
    private var staying: [WindowFrame] = []

    /// FNN's news from beyond the city: a headline when one is due, or nil for the city's own. There's
    /// none in the editor.
    var cableNews: (() -> NewsItem?)?
    /// The mayor of a region's city on a side, if it has one.
    var mayorNextDoor: ((Side) -> String?)?
    /// What the bar shows in place of the city's name, if anything.
    var barName: String?
    /// Where photos of the city go, or nil where none are taken, as in the editor.
    var photosFolder: URL? {
        didSet {
            tools.onCamera = photosFolder == nil ? nil : { [unowned self] in isPhotoDue = true }
            album = photosFolder.map { AlbumWindow(folder: $0) }
            if let album { add(album.frame, dims: true) }
            album?.onProblem = { [unowned self] problem in advise(problem) }
            tools.onAlbum = { [unowned self] in album?.open(of: city.id, in: windows) }
        }
    }
    /// Backs the city up and then goes on, or nil where there's no backup, as in a region.
    var backUp: ((_ goOn: @escaping () -> Void) -> Void)?
    /// Gives the way back to the backup, or nil when there's none.
    var findBackup: (() -> (() -> Void)?)?
    // Whether the next frame takes a photo, which can't be drawn while input is handled.
    private var isPhotoDue = false
    private var album: AlbumWindow?
    private var savingPhoto: InBackground<Result<URL, FormatError>>?
    // What a link to a photo starts with, before its path.
    private static let photoLink = "photo:"
    // How long leaving the city waits for its last photo.
    private static let photoSeconds = 3.0
    /// Told when Escape is pressed and there's no stroke, window, row, or tool for it to close or put down.
    var onEscape: (() -> Void)?
    /// Told when Escape closes a window, so a session can act on it, as settings are saved.
    var onClosedByEscape: ((WindowFrame) -> Void)?
    /// Told when a line the session put on the ticker is clicked, with the link it gave.
    var onLink: ((String) -> Void)?
    /// Whether a disaster brings the city back to normal speed. Never where the speed is shared.
    var slowsForDisasters: () -> Bool = { false }
    /// Whether tips run among the ticker's headlines.
    var showsTips: () -> Bool = { true }
    /// Told whether the player may type in a window, so Escape leaves the window alone.
    var isTyping: () -> Bool = { false }

    /// A city played or edited on this computer, starting at `speed`.
    convenience init(city: CitySimulation, assets: GameAssets, speed: GameSpeed, words: TickerText) {
        self.init(orders: CityOrders(city: city), pace: OwnPace(speed: speed), assets: assets, words: words)
    }

    /// `words` are what the ticker says, with the player's own mods' among them.
    init(orders: CityOrders, pace: any CityPace, assets: GameAssets, words: TickerText) {
        self.words = words
        status = StatusBar(words: words)
        let city = orders.city
        (self.city, self.orders, self.pace) = (city, orders, pace)
        zoneTypeArt = ZoneTypeArt(city: city)
        buildingArt = BuildingArt(definitions: city.definitions, assets: assets)
        portraits = AdvisorPortraits(definitions: city.definitions, assets: assets)
        view = CityView(orders: orders, assets: assets, zoneTypeArt: zoneTypeArt, buildingArt: buildingArt)
        tools = ToolStrip(assets: assets, zoneTypeArt: zoneTypeArt, buildingArt: buildingArt, definitions: city.definitions, canBuild: orders.canBeGiven)
        miniMap = MiniMap(city: city)
        data = DataWindow(city: city)
        neighbours = NeighboursDrawer(orders: orders)
        query = QueryWindow(city: city)
        meet = MeetWindow(orders: orders, portraits: portraits)
        petition = PetitionWindow(orders: orders, portraits: portraits)
        advisor = AdvisorWindow(orders: orders, portraits: portraits)
        budget = BudgetWindow(orders: orders)
        loan = LoanWindow(city: city, portraits: portraits)
        demand = DemandWindow(city: city)
        cityPanel = CityPanelWindow(orders: orders)
        deal = DealWindow(orders: orders)
        discuss = DiscussWindow(orders: orders, portraits: portraits)
        sendMoney = SendMoneyWindow(orders: orders)
        offer = PowerOfferWindow(orders: orders)
        mayorWindow = MayorWindow(orders: orders)
        mods = ModDesk(city: city, portraits: portraits)
        outgrown = Set(city.definitions.unlockNames.filter { !city.isUnlocked($0) && city.milestone(among: [$0]) != nil })
        milestones = MilestonesDrawer(city: city, buildingArt: buildingArt, canBuild: orders.canBeGiven)
        budgetTrouble = city.budget.lastYear?.trouble
        newsDesk = NewsDesk(city: city, headlines: words.headlines)
        staying = [confirm.frame]
        dimming = [confirm.frame, notice.frame, budget.frame, cityPanel.frame, deal.frame, discuss.frame, sendMoney.frame, offer.frame, mayorWindow.frame]
        drawers[ObjectIdentifier(cityPanel.frame)] = { [unowned self] bounds in cityPanel.draw(in: bounds) }
        drawers[ObjectIdentifier(demand.frame)] = { [unowned self] bounds in
            demand.frame.draw(in: bounds)
            demand.drawChart(window: bounds)
        }
        drawers[ObjectIdentifier(data.frame)] = { [unowned self] bounds in data.draw(in: bounds, outlining: view, bottom: mapBottom) }
        drawers[ObjectIdentifier(query.frame)] = { [unowned self] bounds in query.draw(in: bounds, map: view.renderer, fireFrame: view.fireFrame) }
        drawers[ObjectIdentifier(budget.frame)] = { [unowned self] bounds in budget.draw(in: bounds) }
        drawers[ObjectIdentifier(loan.frame)] = { [unowned self] bounds in loan.draw(in: bounds) }
        loan.mayorTitle = { [unowned self] in mayorTitle }
        budget.onProblem = { [unowned self] problem in advise(problem) }
        budget.onBorrow = { [unowned self] lender in
            loan.open(on: lender, backsUp: backUp != nil, over: budget.frame, in: windows) { [unowned self] in borrow(from: lender) }
        }
        query.onBudget = { [unowned self] earns in openBudget(on: earns ? .income : .expenses) }
        if orders.canBeGiven { query.onBackOut = { [unowned self] x, y in askToBackOut(BuildStroke(.bulldoze, x, y)) } }
        tools.onBudget = { [unowned self] in openBudget() }
        tools.onData = { [unowned self] in data.toggle(in: windows) }
        tools.onNeighbours = { [unowned self] in toggleNeighbours() }
        tools.showsNeighbours = { [unowned self] in neighbours.isOpen(in: windows) }
        meet.mayorTitle = { [unowned self] in mayorTitle }
        drawers[ObjectIdentifier(meet.frame)] = { [unowned self] bounds in meet.draw(in: bounds) }
        meet.topics = { [unowned self] in advisors?.standing(in: city) ?? [] }
        meet.petitions = { [unowned self] in playerTime.openPetitions(in: city) }
        meet.onAdvisor = { [unowned self] in advisor.open($0, in: windows) }
        advisor.mayorTitle = { [unowned self] in mayorTitle }
        advisor.topics = { [unowned self] in advisors?.standing(in: city) ?? [] }
        drawers[ObjectIdentifier(advisor.frame)] = { [unowned self] bounds in advisor.draw(in: bounds) }
        mods.mayorTitle = { [unowned self] in mayorTitle }
        meet.modRows = { [unowned self] in mods.questions + mods.windows }
        meet.onMod = { [unowned self] link in _ = mods.open(link, in: windows) }
        meet.onPetition = { [unowned self] in petition.open(on: $0, in: windows) }
        petition.mayorTitle = { [unowned self] in mayorTitle }
        petition.petitions = { [unowned self] in playerTime.openPetitions(in: city) }
        petition.onPlace = { [unowned self] building in
            // Both out of the way of the map.
            windows.minimize(petition.frame)
            windows.minimize(meet.frame)
            tools.hold(offered: building)
        }
        petition.onProblem = { [unowned self] problem in advise(problem) }
        drawers[ObjectIdentifier(petition.frame)] = { [unowned self] bounds in petition.draw(in: bounds) }
        drawers[ObjectIdentifier(petition.reply.frame)] = { [unowned self] bounds in petition.reply.draw(in: bounds) }
        drawers[ObjectIdentifier(petition.opinionFrame)] = { [unowned self] bounds in petition.drawOpinion(in: bounds) }
        if orders.canBeGiven {
            advisors = AdvisorDesk(topics: city.definitions.advisorTopics)
            tools.onMeet = { [unowned self] in meet.toggle(in: windows) }
        }
        // The scenario editor, which builds for free, has nothing locked and nothing to unlock.
        let hasMilestones = { [unowned self] in !self.city.builder.buildsForFree && !self.city.definitions.unlocks.isEmpty }
        (status.opensMilestones, tools.hasMilestones) = (hasMilestones, hasMilestones)
        status.nextMilestone = { [unowned self] in self.city.nextMilestone.map { [gameText.milestone($0)] } ?? [] }
        miniMap.sideRoom = { [unowned self] in status.origin.x }
        tools.shelf.end = { [unowned self] in miniMap.bounds(bottom: mapBottom).x - Self.shelfGap }
        tools.shelf.standing.isLocked = { [unowned self] in !self.city.builder.buildsForFree && !self.city.isUnlocked($0) }
        tools.shelf.standing.isPlaced = { [unowned self] in self.city.hasReward($0) }
        tools.shelf.standing.needs = { [unowned self] name in
            guard let progress = self.city.unlockProgress(of: name), let tool = PaletteTool.unlocked(by: name, self.city.definitions) else { return [] }
            if progress.isEarned { return [gameText.string(ToolText.oneToACity)] }
            return gameText.lockedLines(progress, name: tool.name, in: self.city.definitions)
        }
        milestones.onBuild = { [unowned self] in pickUp($0) }
        // Escape drops a stroke first, as it does everywhere.
        let putAway = { [unowned self] in if view.stroke != nil { view.cancelStroke() } else { _ = windows.closeDrawer() } }
        (milestones.onClose, neighbours.onClose) = (putAway, putAway)
        tools.onMilestones = { [unowned self] in toggleMilestones() }
        tools.showsMilestones = { [unowned self] in milestones.isOpen(in: windows) }
        tools.onTakeUp = { [unowned self] in windows.closeDrawer() }
        tools.shelf.standing.cover = { [unowned self] in self.city.cover(of: $0) }
        tools.showsMeet = { [unowned self] in meet.isShown(in: windows) }
        tools.showsData = { [unowned self] in data.isShown(in: windows) }
        status.ticker.filler = { [unowned self] in cableNews?() ?? newsDesk.next(for: city, mayor: mayorTitle, givesTips: showsTips(), random: &newsRandom) }
        city.onEvent = { [unowned self] event in hear(event) }
        help.tips = { [unowned self] in tips }
        neighbours.onBreakDeal = { [unowned self] side in askToBreakDeal(side) }
        neighbours.onSendMoney = { [unowned self] side in sendMoney.open(to: side, in: windows) }
        neighbours.onPower = { [unowned self] side in
            if openOffer(from: side) { return }
            if city.neighbours.nextDoor[side] == nil { discuss.open(on: side, in: windows) } else { offer.open(to: side, in: windows) }
        }
        sendMoney.onProblem = { [unowned self] problem in advise(problem) }
        offer.onProblem = { [unowned self] problem in advise(problem) }
        deal.onProblem = { [unowned self] problem in advise(problem) }
        discuss.mayorTitle = { [unowned self] in mayorTitle }
        discuss.onProblem = { [unowned self] problem in advise(problem) }
        drawers[ObjectIdentifier(discuss.frame)] = { [unowned self] bounds in discuss.draw(in: bounds) }
        for problem in zoneTypeArt.problems + buildingArt.problems + portraits.problems {
            gameLog.warning("\(problem.text)\(problem.file.map { ": \($0)" } ?? "")")
            advise(problem.text)
        }
    }

    /// Every tip, the game's and then the mods', in the words of this city.
    var tips: [String] { words.headlines.tips.map { NewsDesk.filled($0, for: city, mayor: mayorTitle) } }

    /// What the city calls its mayor: the player's name in a region, or else the name it has.
    var mayorTitle: String { MayorTitle.of(cityPanel.mayor ?? city.mayor) }

    // The mayor of the city next door in a region, or nil when it has none to name.
    private func otherMayor(to side: Side) -> String? { mayorNextDoor?(side).map { MayorTitle.of($0) } }

    /// Puts a button for the host's window on the strip, for a player who hosts the region.
    func offerHosting(isShown: @escaping () -> Bool, toggle: @escaping () -> Void) {
        (tools.onHosting, tools.showsHosting) = (toggle, isShown)
    }

    /// Lets the player open the developer console, unless they're only looking at the city. Alone, they
    /// have the clock too. What's typed for the city goes to `carryOut`.
    func offerConsole(isAlone: Bool, carryOut: @escaping (CityCommand, @escaping CityOrders.Answer) -> Void) {
        guard orders.canBeGiven else { return }
        console = ConsoleWindow(CityConsole(city: city, isAlone: isAlone, carryOut: carryOut))
    }

    /// Says what a mod's script printed, or what came of it, in the console.
    func sayInConsole(_ text: String) { console?.console.say(text) }

    /// Runs the city on for a mod's script, or says why not.
    func runAhead(months: Int) -> String? {
        guard let console else { return CityConsole.notHere }
        return console.console.run(months: months)
    }

    /// Shows the mayor what mods' scripts have to say, and tells of the questions that were waiting already.
    func listenToMods(_ talk: ModTalk) {
        mods.talk = talk
        for question in talk.questions() { tellOfQuestion(question) }
    }

    /// Puts a mod's script's headline on the ticker.
    func tellHeadline(_ text: String, of mod: String) { status.ticker.post(mods.headline(text, of: mod)) }

    /// Tells of a mod's question on the ticker, whose line opens it.
    func tellOfQuestion(_ question: ModQuestion) { status.ticker.post(mods.line(for: question)) }

    /// Leaves out the advisors, the petitioners, and the lenders, for a city that's only being edited.
    func leaveOutAdvisors() { (tools.onMeet, advisors, budget.lends) = (nil, nil, false) }

    /// Lets the player name the city's mayor from its panel, and tells `named` of the names taken.
    func namesMayor(_ named: @escaping (String) -> Void) {
        mayorWindow.onNamed = named
        cityPanel.onNameMayor = { [unowned self] in mayorWindow.open(in: windows) }
    }

    /// Takes a session's window: whether it dims what's behind it, and how to draw it when the
    /// frame alone can't, as with a map in a region.
    func add(_ frame: WindowFrame, dims: Bool, closesWithEscape: Bool = true, draw: ((Rectangle) -> Void)? = nil) {
        if !closesWithEscape { staying.append(frame) }
        if dims { dimming.append(frame) }
        if let draw { drawers[ObjectIdentifier(frame)] = draw }
    }

    /// Releases what the screen drew with. Call before `CloseWindow`.
    func unload() {
        // The game may be closing, which would end the thread partway through the file.
        let deadline = Date(timeIntervalSinceNow: Self.photoSeconds)
        while let savingPhoto, savingPhoto.value == nil, Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
        hearOfPhoto()
        city.onEvent = nil
        status.ticker.filler = nil
        miniMap.unload()
        data.unload()
        neighbours.unload()
        view.unload()
        zoneTypeArt.unload()
        buildingArt.unload()
        portraits.unload()
        album?.unload()
    }

    /// Where the map is looked at from, and with which tool.
    struct Look {
        fileprivate let zoom: Float
        fileprivate let center: Vector2
        fileprivate let tool: PaletteTool?
        fileprivate let group: ToolGroup?
        fileprivate let tab: ShelfTab
    }

    var look: Look { Look(zoom: view.camera.zoom, center: view.camera.centerPoint, tool: tools.selected, group: tools.open, tab: tools.shelf.tab) }

    /// Looks at the map as another screen of the same city did, as when this one takes its place.
    func look(as look: Look) {
        view.camera.zoom(to: look.zoom)
        view.camera.center(on: look.center)
        tools.take(look.tool, open: look.group, tab: look.tab)
    }

    /// Puts a line from the game on the ticker, in amber. With a link it can be clicked, which
    /// `onLink` hears of.
    func advise(_ text: String, link: String? = nil) { status.ticker.post(NewsItem(text, kind: .notice, link: link)) }

    /// Shows a line beside the pointer for a moment, for what the player's own keys did.
    func note(_ text: String) {
        hint = text
        hintLeft = Self.hintSeconds
    }

    // The city's speed as it runs now, which a window may hold still.
    private var shownSpeed: GameSpeed { pace.waitsForWindows && windows.hasModal ? .paused : speed }

    /// Whether the session's keys may act: no window holds the city, and nothing is typed.
    var takesKeys: Bool { !windows.hasModal && !isTyping() && !isTypingInConsole }

    private var isTypingInConsole: Bool { console?.isTyping(in: windows) == true }

    // MARK: What the city says

    // A disaster goes on the ticker in red the moment it starts, every time, since each one is
    // news, and the ticker keeps at it while it lasts; the city's other messages go in yellow, unless
    // one was said too lately. Ordinances and neighbours have news of their own.
    private func hear(_ event: CityEvent) {
        view.show(event)
        let ticker = status.ticker
        switch event {
        case .struck(let disaster, let x, let y):
            struck[disaster] = (x, y)
            lastStruck = (x, y)
        case .message(let message) where message.isDisaster:
            ticker.post(CityNews.disaster(message, words, hasPlace: place(of: message) != nil))
            if slowsForDisasters(), speed.rawValue > GameSpeed.normal.rawValue { pace.choose(.normal) }
        case .message(let message) where messages.shouldPass(message, cityTime: playerTime.counts):
            ticker.post(NewsItem(words.string(message), kind: .advisory))
        case .petition(let petition):
            if playerTime.hearsPetition(for: petition.id) { ticker.post(CityNews.petition(petition, in: city, mayor: mayorTitle)) }
        case .ordinance(let news):
            ticker.post(CityNews.ordinance(news, mayor: mayorTitle))
        case .deal(let news):
            ticker.post(CityNews.deal(news, city: city.name, mayor: mayorTitle))
        // An offer is told of by the player's time, in `keepPlayerTime`.
        case .neighbour(let news) where news.kind != .offer:
            if let item = CityNews.neighbour(news, city: city.name, mayor: mayorTitle) { ticker.post(item) }
        case .contract(let news):
            if let item = CityNews.contract(news, city: city.name, mayor: mayorTitle, otherMayor: otherMayor(to: news.side)) { ticker.post(item) }
        case .money(let news):
            ticker.post(CityNews.money(news, city: city.name, mayor: mayorTitle, otherMayor: otherMayor(to: news.side)))
        case .loan(let news):
            ticker.post(CityNews.loan(news, in: city, mayor: mayorTitle))
            if news == .comesFirst { tellOfLenders() }
        case .yearSettled(let year):
            // A year that went worse than the last opens the budget by itself, unless a question is
            // open or the console is running on. One that's no worse is only news.
            let isWorse = year.isWorse(than: budgetTrouble)
            budgetTrouble = year.trouble
            guard orders.canBeGiven, let reason = BudgetWindow.reason(for: year) else { return }
            if isWorse, !windows.hasModal, !isRunningAhead {
                view.cancelStroke()
                budget.open(reason: reason, in: windows)
            } else if let item = CityNews.budget(year, city: city.name) {
                ticker.post(item)
            }
        case .unlocked(let names):
            guard !city.builder.buildsForFree else { return }
            let reached = reached(with: names)
            if let item = CityNews.unlocked(names, in: city, reached: reached, opensSign: orders.canBeGiven) { ticker.post(item) }
            // The sign comes in by itself only for the city's growth.
            if orders.canBeGiven, reached != nil { waitingForSign += names }
        case .grew(let people, let money):
            ticker.post(CityNews.grew(to: people, money: money, city: city.name))
        case .challengeFinished(let won, let goals):
            showResult(won: won, goals: goals)
        default:
            break
        }
    }

    // The sign comes in once the player's hands are free: no stroke under way, no tools open, no window to answer,
    // no neighbours being looked at, and nothing on fire. What was unlocked while it waited comes with it.
    private func putUpSign() {
        guard !waitingForSign.isEmpty, view.stroke == nil, !tools.hasRow, !neighbours.isOpen(in: windows), !windows.hasModal, !isTyping(), !isTypingInConsole, !isRunningAhead, city.disastersUnderWay.isEmpty else { return }
        openMilestones(on: waitingForSign)
    }

    // The people the city has grown to by unlocking these, if that's how it did.
    private func reached(with names: [String]) -> Int? { city.milestone(among: names.filter { !outgrown.contains($0) }) }

    // Slides it in from the left, where the tools make room for it.
    private func openMilestones(on earned: [String] = []) {
        tools.closeRow()
        milestones.open(earned: earned, isMoving: Interface.slidesMenus, in: windows)
        waitingForSign = []
        footColor = Palette.road
    }

    private func openNeighbours(on side: Side? = nil) {
        tools.closeRow()
        neighbours.open(on: side, in: windows)
        footColor = Interface.theme.panelBottom ?? Interface.theme.panel
    }

    private func toggleNeighbours() {
        view.cancelStroke()
        if neighbours.isOpen(in: windows) { windows.closeDrawer() } else { openNeighbours() }
    }

    // The player's own way to it. What's waiting to be shown is shown.
    private func toggleMilestones() {
        view.cancelStroke()
        if milestones.isOpen(in: windows) { windows.closeDrawer() } else { openMilestones(on: waitingForSign) }
    }

    // Holds the tool, for the player to pick a place, and clears the way to it. Nothing is spent until then.
    private func pickUp(_ tool: PaletteTool) {
        tools.take(tool, open: nil)
        windows.closeDrawer()
    }

    // The challenge's result, on the ticker and in a notice. Win or lose, the city plays on.
    private func showResult(won: Bool, goals: [GoalReport]) {
        guard let challenge = city.challenge else { return }
        let missed = goals.filter { !$0.met }.map(\.text)
        let title = gameText.string(won ? AlertText.challengeWonTitle : .challengeLostTitle)
        let message = won
            ? gameText.string(AlertText.challengeWon, challenge.name, challenge.ends)
            : gameText.string(AlertText.challengeLost, challenge.name, challenge.ends, missed.count, goals.count, missed.joined(separator: "; "))
        status.ticker.advise(title)
        view.cancelStroke()
        notice.show(title, message, in: windows)
    }

    // The city is backed up before its first loan, while it has yet to borrow anything.
    private func borrow(from lender: LenderSpec) {
        let order = { [unowned self] in
            orders.give(.borrow(lender.id)) { [weak self] result in
                if case .refused(let reason)? = result { self?.advise(reason.words) }
            }
        }
        if city.budget.loans.isEmpty, city.refusal(toBorrowFrom: lender.id) == nil, let backUp { backUp(order) } else { order() }
    }

    // The city has been behind for so long that the lenders are paid first. Only a player who runs
    // it can do anything about that.
    private func tellOfLenders() {
        guard orders.canBeGiven else { return }
        view.cancelStroke()
        let title = gameText.string(AlertText.lendersFirstTitle)
        guard let open = findBackup?() else {
            notice.show(title, gameText.string(AlertText.lendersFirst, city.name), in: windows)
            return
        }
        confirm.ask(
            title, gameText.string(AlertText.lendersFirstWithBackup, city.name),
            yes: gameText.string(AlertText.openBackup), no: gameText.string(AlertText.carryOn), in: windows
        ) { isYes in
            if isYes { open() }
        }
    }

    private func askToBreakDeal(_ side: Side) {
        if let contract = city.neighbours.power[side]?.contract, let other = city.neighbours.nextDoor[side] {
            askToBreak(contract, with: other.name, on: side)
            return
        }
        guard let standing = city.neighbours.deal(with: side) else { return }
        let neighbour = city.neighbours.neighbour(side), name = neighbour.name
        confirm.ask(
            gameText.string(DealText.breakTitle, name),
            gameText.string(DealText.breakCost, Figures.money(standing.money), name, neighbour.grudgeYears),
            yes: gameText.string(DealText.breakDeal), no: gameText.string(DealText.keepDeal), in: windows
        ) { [unowned self] isYes in
            if isYes { orders.give(.breakDeal(side)) }
        }
    }

    // A contract can only be broken with the year's money in the treasury.
    private func askToBreak(_ contract: PowerContract, with name: String, on side: Side) {
        let cost = contract.terms.money
        let title = gameText.string(DealText.breakTitle, name)
        guard city.treasury.canAfford(cost) else {
            notice.show(title, gameText.string(DealText.contractTooDear, Figures.money(cost), city.name, Figures.money(city.treasury.funds)), in: windows)
            return
        }
        confirm.ask(
            title, gameText.string(DealText.contractBreakCost, Figures.money(cost), name),
            yes: gameText.string(DealText.breakDeal), no: gameText.string(DealText.keepDeal), in: windows
        ) { [unowned self] isYes in
            guard isYes else { return }
            orders.give(.breakDeal(side)) { [weak self] result in
                if case .refused(let reason)? = result { self?.advise(reason.words) }
            }
        }
    }

    // Bulldozing a building that stands by a deal costs a fee, so it's asked about first. What can't
    // be done, or paid for, says so beside the pointer.
    private func askToBackOut(_ stroke: BuildStroke) {
        let plan = BuildPlan()
        city.builder.plan(stroke, into: plan)
        let building = plan.tiles.lazy.compactMap { [city] in city.definitions.building(of: city.map[$0.x, $0.y], on: city.map) }.first { $0.deal != nil }
        guard plan.willChange, plan.fees > 0, let building else {
            order(stroke)
            return
        }
        confirm.ask(
            gameText.string(QueryText.backOutTitle, building.name), gameText.string(QueryText.backOutCost, Figures.money(plan.cost)),
            yes: gameText.string(QueryText.backOut), no: gameText.string(QueryText.keep), in: windows
        ) { [unowned self] isYes in
            if isYes { order(stroke) }
        }
    }

    // Orders a stroke, and says beside the pointer what came of it. A building that was offered is
    // placed once.
    private func order(_ stroke: BuildStroke) {
        view.order(stroke) { [unowned self] action, result in
            hint = StrokeText.result(action, result, free: city.builder.buildsForFree || result.cost == 0)
            hintLeft = Self.hintSeconds
            if result.changed { builtAt = (stroke.endX, stroke.endY) }
            // There's no second one to place.
            if let held = tools.selected, held.action == action, held.type == stroke.type, held.unlockName.map(city.hasReward) == true { tools.putDown() }
            if action.namesBuilding, result.changed {
                tools.hold(offered: nil)
                petition.placed(stroke.type, in: windows)
            }
        }
    }

    /// Undoes or redoes a stroke when its keys are pressed, and says beside the pointer what came of
    /// it. A stroke still being dragged is dropped instead. For the sessions whose city waits.
    func undoByKeys() {
        guard let command = ShortcutKeys.undoOrRedo else { return }
        if view.stroke != nil {
            if command == .undo { view.cancelStroke() }
            return
        }
        orders.give(command) { [unowned self] result in
            guard let result else { return }
            note(StrokeText.result(of: command, result))
            builtAt = nil
        }
    }

    // MARK: Each frame

    /// The bottom of the space the map has to itself, above the tools and the bar. It shows between
    /// the tools' buttons and beside the bar too, further down.
    private var mapBottom: Float { tools.top(bottom: status.origin.y) }

    // The same in the screen's pixels, which the map is in, whatever size the interface is.
    private var mapBottomPixels: Float { mapBottom * Interface.scale.factor }

    // The drawer stops above the tools, and what's at its foot goes on behind them and the bar, to the screen's bottom.
    private var footColor = Palette.road
    private var drawerFoot: Rectangle? {
        windows.drawerBounds.map { Rectangle(x: $0.x, y: mapBottom, width: $0.width, height: Interface.screen.y - mapBottom) }
    }

    private func isOverInterface(_ point: Vector2) -> Bool {
        windows.contains(point) || drawerFoot.map { CheckCollisionPointRec(point, $0) } == true || minimizedIcon(at: point) != nil
            || tools.contains(point, bottom: status.origin.y) || CheckCollisionPointRec(point, miniMap.bounds(bottom: mapBottom)) || status.contains(point)
    }

    // Minimized windows wait as icons above the tools, or above the shelf while it's open, leftwards from the mini
    // map; a click restores one.
    private func iconBounds(_ index: Int) -> Rectangle {
        let bottom = tools.shelfBounds(bottom: status.origin.y)?.y ?? mapBottom
        return Rectangle(
            x: miniMap.bounds(bottom: mapBottom).x - 8 - Self.iconSize.x - Float(index) * (Self.iconSize.x + 6), y: bottom - Self.iconSize.y - 6,
            width: Self.iconSize.x, height: Self.iconSize.y)
    }

    private func minimizedIcon(at point: Vector2) -> WindowFrame? {
        // An open row of tools covers them.
        guard !tools.contains(point, bottom: status.origin.y) else { return nil }
        return windows.minimizedWindows.enumerated().first { CheckCollisionPointRec(point, iconBounds($0.offset)) }?.element
    }

    /// Handles the frame's input: the windows first, then, while no window holds the city, the
    /// keys and the pointer on the map and the HUD.
    func handleInput(_ elapsed: Float) {
        // Where the pointer is on the interface. The map goes by the screen's pixels.
        let pointer = Interface.pointer
        // The room above the tools, which windows open in and the drawer fills.
        let room = Rectangle(x: 0, y: 0, width: Interface.screen.x, height: mapBottom)
        if windows.workArea != room { windows.workArea = room }
        windows.drawerSlideTime = Interface.slidesMenus ? Self.slideSeconds : 0
        let isOverWindow = windows.contains(pointer)
        // While a name is typed, Escape drops the edit, not the window.
        let wasTyping = isTyping() || cityPanel.isTyping
        // Windows sit above everything else, so they take the pointer first; their handlers act.
        wholeWindows.update()
        cityPanel.scrollOrdinances(isFront: windows.frontWindow === cityPanel.frame)
        if windows.hasModal {
            view.cancelStroke()
            if !windows.tookInput { closeFrontByKey(wasTyping: wasTyping) }
            _ = status.update(city: city, name: barName, speed: speed, elapsed: pace.waitsForWindows ? 0 : elapsed, takesInput: false)
            return
        }

        let wheel = GetMouseWheelMove()
        if wheel != 0 {
            if !isOverInterface(pointer) { view.camera.zoom(at: GetMousePosition(), by: wheel) } else if !isOverWindow { tools.scroll(at: pointer, by: wheel, bottom: status.origin.y) }
        }
        tools.update(pointer: pointer, bottom: status.origin.y)

        // The letters are the sessions' shortcuts while Control or Command is held.
        let isShortcut = ShortcutKeys.areHeld
        // Nor do letters typed in a window that leaves the city be.
        let isTyping = isTyping() || isTypingInConsole
        if !isTyping {
            view.panWithKeys(elapsed: elapsed, arrows: (windows.frontWindow ?? windows.drawer)?.view?.focusedControl == nil)
            view.zoomWithKeys(at: Vector2(x: Float(GetScreenWidth()) / 2, y: mapBottomPixels / 2))
        }

        if !isTyping {
            if IsKeyPressed(.space), !windows.tookInput { pace.choose(speed == .paused ? pace.resumeSpeed : .paused) }
            if IsKeyPressed(.comma) { pace.choose(GameSpeed(rawValue: max(speed.rawValue - 1, 0)) ?? .paused) }
            if IsKeyPressed(.period) { pace.choose(GameSpeed(rawValue: min(speed.rawValue + 1, GameSpeed.superFast.rawValue)) ?? .superFast) }
            if !isShortcut, IsKeyPressed(.b) { openBudget() }
            if !isShortcut, IsKeyPressed(.p), photosFolder != nil { isPhotoDue = true }
        }
        if IsKeyPressed(.escape), !windows.tookInput {
            if view.stroke != nil {
                view.cancelStroke()
            } else if let front = windows.frontWindow {
                windows.close(front)
            } else if tools.hasRow {
                tools.closeRow()
            } else if windows.drawer != nil {
                windows.closeDrawer()
            } else if tools.selected != nil {
                tools.putDown()
            } else {
                onEscape?()
            }
        }
        if IsKeyPressed(.f1) { help.toggle(in: windows) }
        if ShortcutKeys.opensConsole, !self.isTyping() {
            view.cancelStroke()
            console?.toggle(in: windows)
        }

        // The HUD takes the pointer only between strokes and off the windows, so a drag across it
        // doesn't click it.
        let takesPointer = view.stroke == nil && !isOverWindow
        if takesPointer {
            if IsMouseButtonPressed(.left), let icon = minimizedIcon(at: pointer) { windows.restore(icon) }
        }
        miniMap.update(view, bottom: mapBottom, takesPress: takesPointer && !tools.contains(pointer, bottom: status.origin.y))
        data.update(view, bottom: mapBottom, in: windows)
        if let action = status.update(city: city, name: barName, speed: speed, elapsed: elapsed, takesInput: takesPointer) { carryOut(action) }

        if view.stroke != nil || !isOverWindow { handleStroke(pointer) }
    }

    // Escape closes the window in front, and B, which opens the budget, closes it. A key the window used,
    // such as Escape on a question's No, doesn't come here.
    private func closeFrontByKey(wasTyping: Bool) {
        guard let front = windows.frontWindow else { return }
        if front === budget.frame, IsKeyPressed(.b) {
            windows.close(front)
        } else if IsKeyPressed(.escape), !staying.contains(where: { $0 === front }), !wasTyping, !isTyping(), !cityPanel.isTyping {
            windows.close(front)
            onClosedByEscape?(front)
        }
    }

    // Does what a click on the bar asks for.
    private func carryOut(_ action: StatusBar.Action) {
        switch action {
        case .pause: pace.choose(.paused)
        case .play: if speed == .paused { pace.choose(pace.resumeSpeed) }
        case .speed(let chosen): pace.choose(chosen)
        case .funds: openBudget()
        case .demand: demand.open(in: windows)
        case .population: toggleMilestones()
        case .help: help.toggle(in: windows)
        case .cityName: openCityPanel()
        case .rating: openCityPanel(.city)
        case .link(let item): openLink(item)
        }
    }

    /// Runs the city for the frame's time, and moves the animations on.
    func run(_ elapsed: Float) {
        console?.refresh(in: windows)
        // A window that holds the city holds a run too.
        if !pace.waitsForWindows || !windows.hasModal {
            if isRunningAhead { console?.console.runOn() } else { pace.run(city, elapsed) }
        }
        keepPlayerTime(elapsed)
        hearOfPhoto()
        album?.refresh(in: windows)
        view.animate(elapsed, speed: shownSpeed)
        if windows.isOpen(budget.frame) { budget.show() }
        if windows.isOpen(demand.frame) { demand.show() }
        if windows.isOpen(cityPanel.frame) { cityPanel.refresh() }
        if neighbours.isOpen(in: windows) { neighbours.refresh(in: windows) }
        if windows.isOpen(discuss.frame) { discuss.refresh() }
        if windows.isOpen(sendMoney.frame) { sendMoney.refresh() }
        if windows.isOpen(query.frame) { query.refresh(in: windows) }
        if meet.isShown(in: windows) { meet.refresh(in: windows) }
        if windows.isOpen(advisor.frame) { advisor.refresh() }
        if windows.isOpen(petition.frame) { petition.refresh(in: windows) }
        if windows.isOpen(offer.frame) { offer.refresh() }
        if windows.isOpen(mayorWindow.frame) { mayorWindow.refresh() }
        mods.refresh(in: windows)
        putUpSign()
        if milestones.isOpen(in: windows) { milestones.refresh(elapsed, in: windows) }
        hintLeft = max(0, hintLeft - elapsed)
        view.aim = aim()
        view.update(covered: Float(GetScreenHeight()) - mapBottomPixels)
    }

    // The tile the pointer is on, or nil when it's off the map or on something over it.
    private var tileUnderPointer: (x: Int, y: Int)? { isOverInterface(Interface.pointer) ? nil : view.tile(at: GetMousePosition()) }

    private var isRunningAhead: Bool { console?.console.isRunning == true }

    // What a click would build with the tool held. There's none on the tile that was just built on,
    // where it would say at once that nothing more can be.
    private func aim() -> BuildStroke? {
        guard view.stroke == nil, !windows.hasModal, let tile = tileUnderPointer else { return nil }
        if let builtAt, builtAt == tile { return nil }
        builtAt = nil
        guard let held = tools.selected, let action = held.action else { return nil }
        return BuildStroke(action, tile.x, tile.y, type: held.type)
    }

    // The player's time stands still while the city does.
    private func keepPlayerTime(_ elapsed: Float) {
        guard shownSpeed != .paused else { return }
        switch playerTime.advance(Double(elapsed), offer: city.neighbours.offer) {
        case .tell(let offer):
            if let item = CityNews.neighbour(city.neighbours.news(of: offer), city: city.name, mayor: mayorTitle) { status.ticker.post(item) }
        case .withdraw: pace.withdrawOffer(from: city)
        case nil: break
        }
        for petition in playerTime.refusalsOver(in: city.ordinances) { pace.allowPetition(petition, in: city) }
        if let topic = advisors?.lookOver(city, at: playerTime.seconds),
            let words = gameText.advice(on: topic, in: city, mayor: mayorTitle)
        {
            status.ticker.post(NewsItem(words.headline, kind: .advisor, link: topic.id))
        }
    }

    func openCityPanel(_ tab: CityPanelWindow.Tab? = nil) {
        view.cancelStroke()
        cityPanel.open(tab, in: windows)
    }

    // A fire has no line of its own when something else set it, so it's looked for near that.
    private func place(of disaster: CityMessage) -> (x: Int, y: Int)? { city.place(of: disaster, struckAt: struck[disaster] ?? lastStruck) }

    // A blue line on the ticker opens what it's about: an advisor's advice, a petition or that
    // neighbour's offer while it stands, or else Neighbours, its ordinances, or its budget,
    // which a deal's money is in. A disaster's goes to where it is.
    private func openLink(_ item: NewsItem) {
        if item.kind == .disaster {
            view.cancelStroke()
            if let place = item.link.flatMap(CityMessage.init(rawValue:)).flatMap(place) { view.look(at: place, bottom: mapBottomPixels) }
            return
        }
        if let link = item.link, link.hasPrefix(CityNews.unlockedLink) {
            view.cancelStroke()
            let names = link.dropFirst(CityNews.unlockedLink.count).split(separator: " ").map(String.init)
            openMilestones(on: names)
            return
        }
        if let link = item.link, ModDesk.isLink(link) {
            view.cancelStroke()
            // One that's been answered or taken away since. What's left is there.
            if !mods.open(link, in: windows) { meet.open(in: windows) }
            return
        }
        if item.kind == .notice {
            view.cancelStroke()
            guard let link = item.link else { return }
            if link.hasPrefix(Self.photoLink) {
                album?.open(at: URL(fileURLWithPath: String(link.dropFirst(Self.photoLink.count))), of: city.id, in: windows)
            } else {
                onLink?(link)
            }
            return
        }
        if item.kind == .advisor {
            view.cancelStroke()
            if let topic = city.definitions.advisorTopics.first(where: { $0.id == item.link }) { advisor.open(on: topic, in: windows) }
            return
        }
        if item.kind == .ordinance, tools.onMeet != nil, let asked = playerTime.openPetitions(in: city).first(where: { $0.id == item.link }) {
            view.cancelStroke()
            petition.open(on: asked, in: windows)
            return
        }
        if item.kind == .neighbour {
            view.cancelStroke()
            let side = item.link.flatMap(Side.init(name:))
            if let side, orders.canBeGiven, openOffer(from: side) { return }
            openNeighbours(on: side)
            return
        }
        if item.link == CityNews.budgetLink {
            openBudget()
            return
        }
        if item.link == CityNews.loansLink {
            openBudget(on: .loans)
        } else if item.link == Petition.taxCutID || item.link.flatMap(Petition.buildingID(ofDeal:)) != nil {
            openBudget()
        } else {
            openCityPanel(.ordinances)
        }
    }

    // Opens the offer that waits from a side, a real city's or a made-up neighbour's, and says whether there is one.
    private func openOffer(from side: Side) -> Bool {
        if city.neighbours.nextDoor[side] != nil, city.neighbours.power[side]?.asked != nil {
            deal.open(from: side, in: windows)
        } else if city.neighbours.offer?.side == side {
            discuss.open(on: side, in: windows)
        } else {
            return false
        }
        return true
    }

    private func openBudget(on tab: BudgetWindow.Tab? = nil) {
        view.cancelStroke()
        budget.open(on: tab, in: windows)
    }

    private func handleStroke(_ pointer: Vector2) {
        let tile = tileUnderPointer
        guard view.stroke != nil else {
            guard IsMouseButtonPressed(.left) else { return }
            if tools.contains(pointer, bottom: status.origin.y) {
                tools.press(at: pointer, bottom: status.origin.y)
                return
            }
            if tools.selected?.tool == .query, let tile { query.open(tile.x, tile.y, in: windows) }
            if let held = tools.selected, let action = held.action, let tile {
                view.beginStroke(action, type: held.type, at: tile)
                hintLeft = 0
            }
            return
        }
        if IsMouseButtonDown(.left) {
            if let tile { view.stretchStroke(to: tile) }
            return
        }
        guard let stroke = view.stroke else { return }
        let isBackingOut = view.preview.willChange && view.preview.fees > 0
        view.cancelStroke()
        if isBackingOut { askToBackOut(stroke) } else { order(stroke) }
    }

    // Takes a picture of what the player is looking at, and saves it on a thread of its own. One at a time, so
    // that two never pick the same name.
    private func takePhoto() {
        guard let photosFolder, savingPhoto == nil else { return }
        isPhotoDue = false
        let mayor = (cityPanel.mayor ?? city.mayor).flatMap { MayorTitle.plain($0) }
        do throws(FormatError) {
            let photo = try CityPhoto(of: view, bottom: mapBottomPixels)
            let details = CityPhotos.details(of: city, mayor: mayor)
            savingPhoto = InBackground {
                Result { () throws(FormatError) in try CityPhotos.save(photo.png(), details, in: photosFolder) }
            }
        } catch {
            tellPhotoFailed(error)
        }
    }

    // Says on the ticker how saving a photo went, once it's done.
    private func hearOfPhoto() {
        guard let saved = savingPhoto?.value else { return }
        savingPhoto = nil
        switch saved {
        case .success(let file):
            gameLog.info("Saved a photo of \(city.name) to \(file.path)")
            advise(gameText.string(PhotoText.saved, city.name), link: Self.photoLink + file.path)
        case .failure(let error): tellPhotoFailed(error)
        }
    }

    private func tellPhotoFailed(_ error: FormatError) {
        warn("No photo taken: \(error.message)")
        advise(gameText.string(PhotoText.notTaken, error.message))
    }

    // MARK: Snapshot

    /// What's on the screen, for `CITYLIMITS_UI_SNAPSHOT`: the windows, then the panels.
    func snapshot(_ session: ScreenSnapshot.Session) -> ScreenSnapshot {
        var snapshot = ScreenSnapshot(session: session, windows: windows.snapshot(), panels: panels())
        snapshot.map = mapView()
        snapshot.ticker = status.ticker.lines.map { ScreenSnapshot.TickerLine(text: $0.text, kind: "\($0.kind)", isLink: $0.link != nil) }
        return snapshot
    }

    /// The map as the camera shows it, in the space above the tools.
    func mapView() -> ScreenSnapshot.MapView { view.snapshot(bottom: mapBottomPixels) }

    /// The panels around the map: the tools, the bar, the mini map, and the icons of
    /// minimized windows.
    func panels() -> [ScreenSnapshot.Panel] {
        let minimized = windows.minimizedWindows.enumerated().map { index, frame in
            ControlSnapshot(name: frame.title, kind: .button, bounds: Interface.scale.pixels(under: iconBounds(index)), text: frame.title)
        }
        // Once it's in, so that where its controls are is where they stay.
        let drawer = windows.drawerProgress == 1 ? windows.drawerSnapshot() : nil
        return (drawer.map { [ScreenSnapshot.Panel(name: neighbours.isOpen(in: windows) ? "neighbours" : "milestones", controls: $0.controls)] } ?? []) + [
            ScreenSnapshot.Panel(name: "tools", controls: tools.snapshot(bottom: status.origin.y)),
            ScreenSnapshot.Panel(name: "status", controls: status.snapshot(speed: shownSpeed)),
            ScreenSnapshot.Panel(name: "miniMap", controls: miniMap.snapshot(bottom: mapBottom)),
            ScreenSnapshot.Panel(name: "minimized", controls: minimized),
        ]
    }

    // MARK: Drawing

    /// Draws the frame. `beforeFrame` draws the session's textures, which can't be drawn inside it.
    func draw(beforeFrame: () -> Void = {}) {
        view.refresh()
        miniMap.refresh()
        data.refresh(in: windows)
        neighbours.redraw(in: windows)
        if isPhotoDue { takePhoto() }
        beforeFrame()
        BeginDrawing()
        ClearBackground(Palette.background)
        let hover = windows.hasModal ? nil : tileUnderPointer
        view.drawMap(hover: hover)
        edges.draw(city, view.camera, bottom: mapBottomPixels)
        Interface.scale.apply { drawInterface(hover: hover) }
        EndDrawing()
    }

    // What's over the map, whose tile under the pointer is `hover`.
    private func drawInterface(hover: (x: Int, y: Int)?) {
        let pointer = Interface.pointer
        miniMap.draw(view, bottom: mapBottom)
        if let foot = drawerFoot { DrawRectangleRec(foot, footColor) }
        status.draw(city: city, speed: shownSpeed, resumeSpeed: pace.resumeSpeed)
        drawMinimizedIcons(pointer)
        windows.drawDrawer()
        tools.draw(pointer: windows.hasModal || windows.contains(pointer) ? nil : pointer, bottom: status.origin.y)
        status.drawHover(windows.hasModal || windows.contains(pointer) || tools.contains(pointer, bottom: status.origin.y) ? nil : pointer, city: city, top: mapBottom)
        drawWindows()

        // Beside the pointer: what the stroke being dragged would cost, what the last one came
        // to, the building waiting for a place, which has no button to name it, or, with Query,
        // what the tile under the pointer is. A building says what it would reach.
        let reach = view.reach.map { StrokeText.reach($0, city.definitions) } ?? []
        if view.stroke != nil {
            HoverText.draw([StrokeText.preview(view.preview)] + reach, beside: pointer, bottom: mapBottom)
        } else if hintLeft > 0, let hint, !tools.contains(pointer, bottom: status.origin.y) {
            HoverText.draw([hint], beside: pointer, bottom: mapBottom)
        } else if let building = tools.selected?.offered, hover != nil {
            HoverText.draw([building.name] + reach, beside: pointer, bottom: mapBottom)
        } else if !reach.isEmpty, hover != nil {
            HoverText.draw(reach, beside: pointer, bottom: mapBottom)
        } else if tools.selected?.tool == .query, let hover {
            let readout = gameText.readout(hover.x, hover.y, on: city.map, definitions: city.definitions, hazards: city.hazards)
            HoverText.draw([gameText.string(ToolText.tile, hover.x, hover.y), readout], beside: pointer, bottom: mapBottom)
        }
        windows.drawTooltip()
        FrameRate.draw()
    }

    // The windows, back to front. Hudini's manager would draw them itself, but its frames give no
    // way to draw into a view's region, as the demand chart and the city panel's ordinances need;
    // so each frame is drawn here, with its drawer when it has one. A modal one dims what's behind.
    private func drawWindows() {
        for frame in windows.windows where !windows.isMinimized(frame) {
            guard let bounds = windows.bounds(of: frame) else { continue }
            if dimming.contains(where: { $0 === frame }) {
                Interface.dim()
            }
            if let drawer = drawers[ObjectIdentifier(frame)] {
                drawer(bounds)
            } else if !mods.draw(frame, in: bounds) {
                frame.draw(in: bounds)
            }
        }
        // An open list goes over every window.
        if let front = windows.frontWindow, let bounds = windows.bounds(of: front) { front.drawPopup(in: bounds) }
    }

    private func drawMinimizedIcons(_ pointer: Vector2) {
        let theme = Interface.theme
        for (index, frame) in windows.minimizedWindows.enumerated() {
            let bounds = iconBounds(index)
            let isHovered = CheckCollisionPointRec(pointer, bounds)
            theme.fillRectangle(bounds, isHovered ? theme.selectedItem : theme.titleBar)
            theme.outlineRectangle(bounds, theme.border)
            let size = theme.textSizes.body
            Interface.boldTheme.drawText(
                Interface.shortened(frame.title, size: size, to: bounds.width - 16, theme: Interface.boldTheme), x: Int(bounds.x) + 8, y: Int(bounds.y + (bounds.height - Float(size)) / 2), size: size,
                color: isHovered ? theme.accent : theme.text)
        }
    }
}
