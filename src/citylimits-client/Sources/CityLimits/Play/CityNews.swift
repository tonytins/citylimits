import CityLimitsCore
import CityLimitsText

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

    /// The grant for a year of a good rating.
    static func granted(_ money: Int, city: String) -> NewsItem {
        NewsItem(gameText.string(NewsText.granted, city, Figures.money(money)), kind: .ordinance, link: budgetLink)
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
