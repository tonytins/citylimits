import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// A neighbour's offer of power, made up or a real city's, in a modal window over whatever opened it.
@MainActor
final class DealWindow {
    let frame: WindowFrame
    private let view = Interface.view("deal", fallbackSize: Vector2(x: 420, y: 200))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }

    /// Told when the answer didn't go through, as when the offer was taken back first.
    var onProblem: ((String) -> Void)?

    init(orders: CityOrders) {
        self.orders = orders
        frame = Interface.frame(view)
    }

    /// Opens the offer standing, if there is one.
    func open(in windows: WindowManager) {
        let neighbours = city.neighbours
        guard let offer = neighbours.offer else { return }
        let neighbour = neighbours.neighbour(offer.side)
        let (name, cityName) = (neighbour.name, city.name)
        let people = Figures.count(neighbour.population(beside: city.census.cityPopulation))
        let what = offer.kind == .cityBuys
            ? gameText.string(DealText.offerToSell, name, cityName, Figures.count(offer.power), Figures.money(offer.money))
            : gameText.string(DealText.offerToBuy, name, Figures.count(offer.power), cityName, Figures.money(offer.money))
        frame.title = gameText.string(DealText.title, name)
        view.setWrapped(
            gameText.string(
                DealText.message, name, people, offer.side.title, what, offer.years, name, name, CityNeighbours.grudgeYears,
                Int(PlayerTime.offerSeconds / 60)),
            named: "message")
        ask(accept: .acceptOffer, decline: .declineOffer, in: windows)
    }

    /// Opens the offer of a contract from the real city on a side, if it has made one.
    func open(from side: Side, in windows: WindowManager) {
        guard let other = city.neighbours.nextDoor[side], let terms = city.neighbours.power[side]?.asked else { return }
        let (power, money) = (Figures.count(terms.power), Figures.money(terms.money))
        let what = terms.kind == .cityBuys
            ? gameText.string(DealText.offerToSell, other.name, city.name, power, money)
            : gameText.string(DealText.offerToBuy, other.name, power, city.name, money)
        frame.title = gameText.string(DealText.title, other.name)
        view.setWrapped(
            gameText.string(DealText.contractMessage, other.name, Figures.count(other.people), side.title, what, terms.years), named: "message")
        ask(accept: .power(side, .accept(terms)), decline: .power(side, .decline), in: windows)
    }

    private func ask(accept: CityCommand, decline: CityCommand, in windows: WindowManager) {
        func answer(_ command: CityCommand) {
            windows.close(frame)
            orders.give(command) { [weak self] result in
                if case .refused(let reason)? = result { self?.onProblem?(reason.words) }
            }
        }
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "accept")): answer(accept)
            case .view(.pressed(control: "decline")): answer(decline)
            case .closeRequested:
                // Closing leaves the offer standing, to answer later from the Neighbours map.
                windows.close(frame)
            default:
                break
            }
        }
    }
}

/// Sends money to the real city on a side, in a modal window.
@MainActor
final class SendMoneyWindow {
    let frame: WindowFrame
    private let view = Interface.view("sendmoney", fallbackSize: Vector2(x: 300, y: 146))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    /// Told when the city wouldn't send it after all, as when the money went on something else first.
    var onProblem: ((String) -> Void)?

    init(orders: CityOrders) {
        self.orders = orders
        frame = Interface.frame(view)
    }

    func open(to side: Side, in windows: WindowManager) {
        guard let other = city.neighbours.nextDoor[side] else { return }
        frame.title = gameText.string(DealText.sendTitle, other.name)
        view.setText("", named: "amount")
        view.setText("", named: "problem")
        refresh()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "cancel")):
                windows.close(frame)
            case .view(.submittedForm(form: "sendForm", texts: _)):
                send(to: side, name: other.name, in: windows)
            default:
                break
            }
        }
        view.textField(named: "amount")?.setFocused(true)
    }

    /// Shows what the city has. Call each frame while it's open.
    func refresh() { view.setText(gameText.string(DealText.sendFunds, city.name, Figures.money(city.treasury.funds)), named: "funds") }

    private func send(to side: Side, name: String, in windows: WindowManager) {
        guard let amount = Figures.typed(view.text(named: "amount")), amount > 0 else {
            view.setText(gameText.string(DealText.badAmount), named: "problem")
            return
        }
        guard city.treasury.canAfford(amount) else {
            view.setText(gameText.string(DealText.tooMuch, city.name), named: "problem")
            return
        }
        windows.close(frame)
        let sent = city.neighbours.money[side]?.sent ?? 0
        orders.give(.sendMoney(side, total: sent + amount)) { [weak self] result in
            if case .refused? = result { self?.onProblem?(gameText.string(DealText.notSent, name)) }
        }
    }
}

/// Offers the real city on a side a power contract, in a modal window. An offer that stands
/// can be changed, or withdrawn.
@MainActor
final class PowerOfferWindow {
    // What a made-up neighbour asks for its power.
    private static let usual = PowerTerms(
        .cityBuys, power: CityNeighbours.powerSold, money: CityNeighbours.powerSold / 100 * CityNeighbours.buyPricePer100, years: CityNeighbours.termYears)

    let frame: WindowFrame
    private let view = Interface.view("power", fallbackSize: Vector2(x: 360, y: 212))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var kind = DealKind.cityBuys
    /// Told when the offer didn't go through.
    var onProblem: ((String) -> Void)?

    init(orders: CityOrders) {
        self.orders = orders
        frame = Interface.frame(view)
    }

    func open(to side: Side, in windows: WindowManager) {
        guard let other = city.neighbours.nextDoor[side] else { return }
        let offered = city.neighbours.power[side]?.offered
        let terms = offered ?? Self.usual
        frame.title = gameText.string(DealText.powerTitle, other.name)
        view.setText(Figures.count(terms.power), named: "tiles")
        view.setText(Figures.count(terms.money), named: "money")
        view.setText(String(terms.years), named: "years")
        view.setHidden(offered == nil, named: "withdraw")
        pick(terms.kind)
        // Without a line there's nothing to offer, so it says so before anything is typed.
        let meets = other.joined.contains(.power)
        view.setText(meets ? "" : gameText.string(DealText.linesDontMeet), named: "problem")
        view.setDisabled(!meets, named: "offer")
        refresh()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "cancel")): windows.close(frame)
            case .view(.pressed(control: "buy")): pick(.cityBuys)
            case .view(.pressed(control: "sell")): pick(.citySells)
            case .view(.pressed(control: "withdraw")): give(.power(side, .withdraw), in: windows)
            // Disabled where no power line meets, which holds back Enter too.
            case .view(.submittedForm(form: "offerForm", texts: _)): offer(to: side, in: windows)
            default: break
            }
        }
        if meets { view.textField(named: "tiles")?.setFocused(true) }
    }

    /// Shows what the city's plants make and how much of it goes. Call each frame while it's open.
    func refresh() {
        view.setText(
            gameText.string(DealText.plants, city.name, Figures.count(city.plantCapacity), Figures.count(city.power.poweredTileCount)), named: "plants")
    }

    private func pick(_ kind: DealKind) {
        self.kind = kind
        view.setSelected(kind == .cityBuys, named: "buy")
        view.setSelected(kind == .citySells, named: "sell")
    }

    private func offer(to side: Side, in windows: WindowManager) {
        func field(_ name: String, from least: Int, to most: Int) -> Int? {
            Figures.typed(view.text(named: name)).flatMap { (least...most).contains($0) ? $0 : nil }
        }
        func refuse(_ text: String) { view.setText(text, named: "problem") }
        guard let power = field("tiles", from: 1, to: PowerTerms.mostPower) else {
            return refuse(gameText.string(DealText.badPower, Figures.count(PowerTerms.mostPower)))
        }
        guard let money = field("money", from: 0, to: PowerTerms.mostMoney) else {
            return refuse(gameText.string(DealText.badMoney, Figures.money(PowerTerms.mostMoney)))
        }
        guard let years = field("years", from: 1, to: PowerTerms.mostYears) else {
            return refuse(gameText.string(DealText.badYears, PowerTerms.mostYears))
        }
        give(.power(side, .offer(PowerTerms(kind, power: power, money: money, years: years))), in: windows)
    }

    private func give(_ command: CityCommand, in windows: WindowManager) {
        windows.close(frame)
        orders.give(command) { [weak self] result in
            if case .refused(let reason)? = result { self?.onProblem?(reason.words) }
        }
    }
}

extension CommandRefusal {
    /// What the player is told when an order is refused.
    var words: String { dealWords ?? loanWords ?? gameText.string(DealText.couldntBeDone) }

    private var loanWords: String? {
        switch self {
        case .loanOverdue: gameText.string(BudgetText.noLoansOverdue)
        case .disasterUnderWay: gameText.string(BudgetText.noLoansDuringDisaster)
        case .noLender, .loanStanding, .noLoan: gameText.string(BudgetText.couldntBorrow)
        default: nil
        }
    }

    /// The reason, if it's one a deal with a neighbour can be refused for.
    var dealWords: String? {
        let text: DealText? = switch self {
        case .noOffer: .offerGone
        case .offerChanged: .offerChanged
        case .dealStanding: .dealStanding
        case .linesDontMeet: .linesDontMeet
        case .notEnoughMoney: .notEnoughMoney
        case .noDeal: .dealOver
        case .noCityThere: .noCityThere
        case .badName, .taxRateOutOfRange, .fundingOutOfRange, .noService, .ordinanceUnchanged, .noPetition, .badNeighbour, .badAmount, .treasuryFull, .badTerms,
            .noLender, .loanStanding, .loanOverdue, .disasterUnderWay, .noLoan, .nothingToUndo, .nothingToRedo, .modNotMissing, .badEffect, .tooManyEffects, .noEffect,
            .fundsOutOfRange, .ratingOutOfRange, .nothingToStrike, .notLocked: nil
        }
        return text.map { gameText.string($0) }
    }
}
