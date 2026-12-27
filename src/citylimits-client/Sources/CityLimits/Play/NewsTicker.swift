import CityLimitsCore
import CityLimitsText
import Raylib

/// The news ticker, after Tony Bark's mock-up in `docs/design`: a strip of news that scrolls from
/// right to left and never stops. Lines posted to it wait their turn in a `NewsQueue`, disasters
/// and advisories ahead of headlines, and when nothing is waiting a filler line keeps it running.
/// A line that can be clicked is underlined, and blue unless it's a disaster's; any other is in its
/// kind's colour.
///
/// A disaster takes the strip over: its lines go round in red until it's over, with only the
/// game's notices between them, and then the news goes on from where it was.
///
/// The strip runs on while the city is paused, and says so among its lines until it isn't.
@MainActor
final class NewsTicker {
    static let gameFontSize = 14

    // Pixels a second: slow enough to read a line as it passes.
    nonisolated static let speed: Float = 90
    // The space between one line and the next, which is all that parts them.
    private static let spacing: Float = 40
    // More lines than can ever fit across a screen at once, so the list never grows.
    private static let mostShowing = 64
    // While the city is paused, one line in this many says so, which keeps one on most screens.
    private static let pausedLineEvery = 3

    private var queue = NewsQueue()
    /// Gives a line whenever nothing is waiting. Without one, the strip waits for news.
    var filler: (() -> NewsItem?)?
    private var showing: [(item: NewsItem, x: Float, width: Float)] = []
    // The lines a disaster took the strip from, where they were, while it lasts.
    private var heldBack: [(item: NewsItem, x: Float, width: Float)]?
    private var disasterLine = 0
    private var isPaused = false
    private var untilPausedLine = 0
    private let fontSize: Int
    // How wide the strip was at the last move, past which lines wait their turn.
    private var stripWidth: Float = 0

    /// A ticker with text of the given size; the loading screen's is bigger than the game's.
    init(fontSize: Int = NewsTicker.gameFontSize) {
        self.fontSize = fontSize
        showing.reserveCapacity(Self.mostShowing)
    }

    func post(_ item: NewsItem) { queue.post(item) }

    /// The lines on the strip now, from left to right, leaving out those still waiting past its
    /// right edge.
    var lines: [NewsItem] { showing.filter { $0.x < stripWidth }.map(\.item) }

    var isEmpty: Bool { showing.isEmpty }

    /// Puts a line right behind the last one showing, but no nearer than the right edge of a strip
    /// `width` wide, and gives where it ends.
    func add(_ item: NewsItem, width: Float) -> Float {
        let x = max(width, showing.last.map { $0.x + $0.width + Self.spacing } ?? width)
        let textWidth = Float(Interface.theme.textWidth(of: item.text, size: fontSize))
        showing.append((item, x, textWidth))
        return x + textWidth
    }

    /// Queues a line from the game, such as a save or a warning, in amber.
    func advise(_ text: String) { queue.post(NewsItem(text, kind: .notice)) }

    /// Moves the lines on by the time a frame took, across a strip `width` wide, and brings on the
    /// next line once the last is clear of the right edge. An empty ticker starts its first line
    /// at `startShare` of the width, so the strip isn't bare. `disasters` are the lines of the
    /// disasters under way.
    func update(_ elapsed: Float, width: Float, startShare: Float = 1, isPaused: Bool = false, disasters: [NewsItem] = []) {
        // A long frame moves the lines on at most a screen, so a stall doesn't skip the news.
        move(by: min(Self.speed * max(0, elapsed.isNaN ? 0 : elapsed), width), width: width, startShare: startShare, isPaused: isPaused, disasters: disasters)
    }

    /// Moves the lines `pixels` to the left, as `update` does by the time.
    func move(by pixels: Float, width: Float, startShare: Float = 1, isPaused: Bool = false, disasters: [NewsItem] = []) {
        stripWidth = width
        for index in showing.indices { showing[index].x -= pixels }
        showing.removeAll { $0.x + $0.width < 0 }
        giveWay(to: disasters, width: width)
        tellOfPause(isPaused)

        while showing.count < Self.mostShowing {
            let x: Float
            if let last = showing.last {
                x = last.x + last.width + Self.spacing
                if x > width { break }
            } else {
                x = width * min(max(startShare, 0), 1)
            }
            guard let item = nextLine(disasters) else { break }
            showing.append((item, x, Float(Interface.theme.textWidth(of: item.text, size: fontSize))))
        }
    }

    // A disaster clears the strip of all but red lines; when it's over, the lines it cleared come
    // back on behind the last of them.
    private func giveWay(to disasters: [NewsItem], width: Float) {
        if !disasters.isEmpty, heldBack == nil {
            heldBack = showing.filter { $0.item.kind != .disaster }
            showing.removeAll { $0.item.kind != .disaster }
            disasterLine = 0
        } else if disasters.isEmpty, let back = heldBack {
            heldBack = nil
            guard let first = back.first else { return }
            let start = max(width, showing.last.map { $0.x + $0.width + Self.spacing } ?? width)
            showing += back.map { ($0.item, $0.x - first.x + start, $0.width) }
        }
    }

    // The next line on says the city is paused. Once it goes on, that isn't so, and the lines that
    // say it go, wherever they are.
    private func tellOfPause(_ isPaused: Bool) {
        guard isPaused != self.isPaused else { return }
        self.isPaused = isPaused
        untilPausedLine = 0
        guard !isPaused else { return }
        let pausedLine = Self.pausedLine
        showing.removeAll { $0.item == pausedLine }
        heldBack?.removeAll { $0.item == pausedLine }
    }

    private static var pausedLine: NewsItem { NewsItem(gameText.string(StatusText.simulationPaused), kind: .notice) }

    private func nextLine(_ disasters: [NewsItem]) -> NewsItem? {
        if isPaused {
            if untilPausedLine == 0 {
                untilPausedLine = Self.pausedLineEvery - 1
                return Self.pausedLine
            }
            untilPausedLine -= 1
        }
        guard !disasters.isEmpty else { return queue.next() ?? filler?() }
        if let urgent = queue.nextDuringDisaster() { return urgent }
        defer { disasterLine += 1 }
        return disasters[disasterLine % disasters.count]
    }

    /// Draws the strip in `bounds`, which runs the screen's width.
    func draw(in bounds: Rectangle) {
        let textY = Int(bounds.y + (bounds.height - Float(fontSize)) / 2)
        for line in showing {
            let color = Self.color(of: line.item)
            Interface.theme.drawText(line.item.text, x: Int(bounds.x + line.x), y: textY, size: fontSize, color: color)
            if line.item.link != nil {
                DrawRectangleV(Vector2(x: bounds.x + line.x, y: Float(textY + fontSize)), Vector2(x: line.width, y: 1), color)
            }
        }
    }

    /// The line under `point` that opens something when clicked, on a strip drawn in `bounds`.
    func link(at point: Vector2, in bounds: Rectangle) -> NewsItem? {
        guard CheckCollisionPointRec(point, bounds) else { return nil }
        let x = point.x - bounds.x
        return showing.first { $0.item.link != nil && x >= $0.x && x < $0.x + $0.width }?.item
    }

    static func color(of item: NewsItem) -> Color {
        if item.link != nil, item.kind != .disaster { return Palette.newsLink }
        return switch item.kind {
        case .disaster: Palette.newsDisaster
        case .advisory: Palette.newsAdvisory
        case .notice, .tip: Palette.newsNotice
        case .headline, .ordinance, .neighbour, .advisor: Palette.newsHeadline
        }
    }
}

/// What the ticker says about the city's petitions, ordinances, deals, and neighbours.
enum CityNews {
    static func petition(_ petition: Petition, in place: CitySimulation, mayor: String) -> NewsItem {
        let city = place.name
        let text = petition.spec?.headline(in: city, mayor: mayor) ?? {
            switch petition {
            case .ordinance(let ordinance): gameText.string(NewsText.petition, city, mayor, GameText.headlineCase(ordinance.name))
            case .taxCut(let cut): gameText.string(NewsText.taxCut, city, mayor, "\(cut.to)%")
            case .deal(let building, _): gameText.string(NewsText.dealOffered, gameText.words(for: petition, in: place, mayor: mayor).petitioner, city, GameText.headlineCase(building.name))
            }
        }()
        return NewsItem(text, kind: .ordinance, link: petition.id)
    }

    static func deal(_ news: DealNews, city: String, mayor: String) -> NewsItem {
        let name = GameText.headlineCase(news.building.name)
        let text = switch news.kind {
        case .agreed: gameText.string(NewsText.dealAgreed, name, city)
        case .backedOut: gameText.string(NewsText.dealBackedOut, mayor, name)
        case .lost: gameText.string(NewsText.dealLost, name, city)
        }
        return NewsItem(text, kind: .ordinance)
    }

    static func ordinance(_ news: OrdinanceNews, mayor: String) -> NewsItem {
        let name = GameText.headlineCase(news.ordinance.name)
        let text = switch news.kind {
        case .enacted: gameText.string(NewsText.enacted, mayor, name)
        case .repealed: gameText.string(NewsText.repealed, mayor, name)
        case .moved(let level): gameText.string(NewsText.ordinanceMoved, mayor, name, GameText.headlineCase(level))
        }
        return NewsItem(text, kind: .ordinance, link: news.ordinance.id)
    }

    /// A disaster's line, which goes to it when clicked if it `hasPlace`.
    static func disaster(_ message: CityMessage, _ words: TickerText, hasPlace: Bool) -> NewsItem {
        NewsItem(words.string(message), kind: .disaster, link: hasPlace ? message.rawValue : nil)
    }

    /// What the link of a line about something unlocked starts with, before the names of all it's about.
    static let unlockedLink = "unlocked:"

    /// What the city has unlocked, and the people it `reached`, if it did by growing. It opens the town's sign where there's one to open. Nil for what the city's
    /// rules no longer have.
    static func unlocked(_ names: [String], in city: CitySimulation, reached: Int?, opensSign: Bool) -> NewsItem? {
        let definitions = city.definitions, called = names.compactMap { PaletteTool.unlocked(by: $0, definitions)?.name }
        guard !called.isEmpty else { return nil }
        let list = gameText.list(called)
        let text = if let reached {
            gameText.string(NewsText.unlockedByGrowth, city.name, Figures.count(reached), list)
        } else {
            gameText.string(NewsText.unlocked, list, city.name)
        }
        return NewsItem(text, kind: .ordinance, link: opensSign ? unlockedLink + names.joined(separator: " ") : nil)
    }

    static func grew(to people: Int, money: Int, city: String) -> NewsItem {
        NewsItem(gameText.string(NewsText.grew, city, Figures.count(people), Figures.money(money)), kind: .ordinance)
    }

    /// What a line about the year's money opens.
    static let budgetLink = "budget"

    /// A year that went badly again, or nil for one that went well, or missed a loan payment, which has news of its own.
    static func budget(_ year: BudgetYear, city: String) -> NewsItem? {
        let text: String? = switch year.trouble {
        case .cut: gameText.string(NewsText.stillCut, city)
        case .overspent: gameText.string(NewsText.stillOverspent, city, Figures.money(-year.cashFlow))
        case .loanMissed, nil: nil
        }
        return text.map { NewsItem($0, kind: .ordinance, link: budgetLink) }
    }

    /// What a line about a loan opens: the budget, on its loans.
    static let loansLink = "loans"

    static func loan(_ news: LoanNews, in city: CitySimulation, mayor: String) -> NewsItem {
        func name(_ lender: String) -> String { city.definitions.lender(lender)?.name ?? lender }
        let text = switch news {
        case .taken(let lender): gameText.string(NewsText.loanTaken, mayor, Figures.money(lender.amount), lender.name)
        case .paidOff(let lender, _): gameText.string(NewsText.loanPaidOff, mayor, name(lender))
        case .paidUp(let lender): gameText.string(NewsText.loanPaidUp, city.name, name(lender))
        case .missed(let amount, let fee): gameText.string(NewsText.loanMissed, city.name, Figures.money(amount), Figures.money(fee))
        case .comesFirst: gameText.string(NewsText.lendersFirst, city.name)
        case .caughtUp: gameText.string(NewsText.loansCaughtUp, city.name)
        }
        return NewsItem(text, kind: .ordinance, link: loansLink)
    }

    /// A neighbour's news, or nil for what needs no saying: a deal the player has just signed, or
    /// an offer they let go.
    static func neighbour(_ news: NeighbourNews, city: String, mayor: String) -> NewsItem? {
        let name = news.neighbour.name
        let (power, money) = (Figures.count(news.power), Figures.money(news.money))
        let text: String? = switch (news.kind, news.deal) {
        case (.offer, .cityBuys): gameText.string(NewsText.offerToSell, name, city, power, money)
        case (.offer, .citySells): gameText.string(NewsText.offerToBuy, name, power, city, money)
        case (.renewal, _): gameText.string(NewsText.asksToRenew, name, city)
        case (.accepted, _), (.lapsed, _): nil
        case (.declined, _): gameText.string(NewsText.dealDeclined, mayor, name)
        case (.ended, _): gameText.string(NewsText.dealEnded, city, name)
        case (.broken, _): gameText.string(NewsText.dealBroken, mayor, name)
        }
        return text.map { NewsItem($0, kind: .neighbour, link: news.neighbour.side.name) }
    }

    /// A power contract's news, or nil for one that's just been signed, which both mayors know.
    /// The other city speaks for its mayor when `otherMayor` isn't known.
    static func contract(_ news: ContractNews, city: String, mayor: String, otherMayor: String?) -> NewsItem? {
        let (other, terms) = (news.name, news.terms)
        let (power, money) = (Figures.count(terms.power), Figures.money(terms.money))
        let (seller, buyer) = terms.kind == .cityBuys ? (other, city) : (city, other)
        func between(_ text: NewsText, byOther: Bool) -> String { gameText.string(text, byOther ? other : city, byOther ? city : other) }
        func byMayor(_ text: NewsText, byOther: Bool) -> String { gameText.string(text, byOther ? otherMayor ?? other : mayor, byOther ? city : other) }
        let text: String? = switch news.kind {
        case .asked where terms.kind == .cityBuys: gameText.string(NewsText.offerToSell, other, city, power, money)
        case .asked: gameText.string(NewsText.offerToBuy, other, power, city, money)
        case .withdrawn: between(.offerWithdrawn, byOther: true)
        case .signed: nil
        case .declined(let byOther): byMayor(.dealDeclined, byOther: byOther)
        case .ended: between(.dealEnded, byOther: false)
        case .broken(let byOther): byMayor(.dealBroken, byOther: byOther)
        case .short(let tiles): gameText.string(NewsText.powerShort, Figures.count(tiles), power, seller, buyer)
        case .whole: gameText.string(NewsText.powerWhole, power, seller, buyer)
        case .unpaid: between(.powerUnpaid, byOther: false)
        }
        return text.map { NewsItem($0, kind: .neighbour, link: news.side.name) }
    }

    /// Money across the border. The other city speaks for its mayor when `otherMayor` isn't known.
    static func money(_ news: MoneyNews, city: String, mayor: String, otherMayor: String?) -> NewsItem {
        let (from, to) = news.isReceived ? (otherMayor ?? news.name, city) : (mayor, news.name)
        return NewsItem(gameText.string(NewsText.moneySent, from, Figures.money(news.amount), to), kind: .neighbour, link: news.side.name)
    }
}
