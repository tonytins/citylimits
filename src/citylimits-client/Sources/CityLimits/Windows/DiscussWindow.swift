import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// A deal for power with a made-up neighbour, whichever side started it (`Interface/discuss.uix`). It opens on the
/// neighbour's terms when it has made an offer, and moving anything asks for others.
@MainActor
final class DiscussWindow {
    let frame: WindowFrame
    private let view = Interface.view("discuss", fallbackSize: Vector2(x: 440, y: 376))
    private let orders: CityOrders
    private let portraits: AdvisorPortraits
    private var city: CitySimulation { orders.city }

    private static let sliders: [(kind: DealKind, name: String)] = [(.cityBuys, "buyPower"), (.citySells, "sellPower")]
    private var side = Side.north
    private var kind = DealKind.cityBuys
    // What each slider was last left at.
    private var asked: [DealKind: Int] = [:]
    // What was last laid out, as the window is made to fit it.
    private var laidOut: [String] = []

    /// Told when the answer didn't go through, as when the city lost its spare power first.
    var onProblem: ((String) -> Void)?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        (self.orders, self.portraits) = (orders, portraits)
        frame = Interface.frame(view)
    }

    private var offer: Offer? { city.neighbours.offer.flatMap { $0.side == side ? $0 : nil } }

    /// Opens it on a neighbour, on its offer if it has made one.
    func open(on side: Side, in windows: WindowManager) {
        self.side = side
        let half = Self.whole(city.mostPower(.citySells, on: side) / 2)
        asked = [.cityBuys: CityNeighbours.mostSold, .citySells: max(CityNeighbours.powerStep, half)]
        // With no offer, it opens on what the city is likelier to want.
        kind = offer?.kind ?? (city.mostPower(.citySells, on: side) > 0 ? .citySells : .cityBuys)
        if let offer { asked[offer.kind] = offer.power }
        let neighbour = city.neighbours.neighbour(side)
        frame.title = neighbour.name
        view.setText(gameText.mayor(of: side, in: city), named: "name")
        view.setImage(portraits.portrait(of: city.definitions.neighbour(neighbour.id)), named: "mayor")
        let advisor = city.definitions.advisors.first { $0.departments.contains(.utilities) }
        if let advisor { view.setImage(portraits.thumbnail(of: advisor), named: "advisor") }
        laidOut = []
        view.clearFocus()
        refresh()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            // An offer stands, to answer later from Neighbours.
            case .closeRequested, .view(.pressed(control: "cancel")): windows.close(frame)
            case .view(.pressed(control: "buy")): pick(.cityBuys)
            case .view(.pressed(control: "sell")): pick(.citySells)
            case .view(.changed(control: let name, value: let value)), .view(.committed(control: let name, value: let value)): move(name, to: value)
            case .view(.pressed(control: "decline")): give(.declineOffer, in: windows)
            case .view(.pressed(control: "makeDeal")): give(takesOffer ? .acceptOffer : .makeDeal(side, kind, power: power), in: windows)
            default: break
            }
        }
    }

    private static func whole(_ power: Int) -> Int { power / CityNeighbours.powerStep * CityNeighbours.powerStep }

    // What's asked for, as far as the city has it to sell. An offer can be for less than a slider's steps can say.
    private var power: Int {
        let power = asked[kind] ?? CityNeighbours.powerStep
        if let offer, offer.kind == kind, offer.power == power, offer.kind == .cityBuys || power <= city.sparePower(on: side) { return power }
        return max(CityNeighbours.powerStep, min(Self.whole(power), city.mostPower(kind, on: side)))
    }

    private var takesOffer: Bool { offer.map { $0.kind == kind && $0.power == power } ?? false }

    private func pick(_ kind: DealKind) {
        self.kind = kind
        refresh()
    }

    private func move(_ slider: String, to value: Float) {
        guard let moved = Self.sliders.first(where: { $0.name == slider }) else { return }
        asked[moved.kind] = Int(value)
        refresh()
    }

    private func give(_ command: CityCommand, in windows: WindowManager) {
        windows.close(frame)
        orders.give(command) { [weak self] result in
            if case .refused(let reason)? = result { self?.onProblem?(reason.words) }
        }
    }

    /// Shows what the deal asked for would come to now. Call each frame while it's open, as a region's clock goes on.
    func refresh() {
        let refusal = city.refusalToDeal(on: side)
        let canDeal = refusal == nil && city.mostPower(kind, on: side) > 0 || takesOffer
        let (power, renews) = (power, city.neighbours.asksToRenew(side))
        view.setText(gameText.words(onDealWith: side, kind, power: power, in: city, mayor: mayorTitle()), named: "words")
        view.setSelected(kind == .cityBuys, named: "buy")
        view.setSelected(kind == .citySells, named: "sell")
        for slider in Self.sliders {
            view.setHidden(slider.kind != kind, named: slider.name)
            view.setDisabled(!canDeal, named: slider.name)
            if slider.kind == kind { view.setValue(Float(power), named: slider.name) }
        }
        view.setText(canDeal ? Figures.count(power) : "", named: "amount")
        let money = takesOffer ? offer?.money ?? 0 : city.neighbours.price(kind, power, on: side)
        view.setText(gameText.string(kind == .cityBuys ? DealText.itCosts : .itEarns), named: "moneyLabel")
        view.setText(
            canDeal ? gameText.string(renews ? DealText.yearlyMore : .yearly, Figures.money(money), CityNeighbours.termYears) : "", named: "money")
        view.setText(canDeal ? gameText.opinion(onDealWith: side, kind, power: power, in: city) : "", named: "opinion")

        let hasAdvisor = city.definitions.advisors.contains { $0.departments.contains(.utilities) }
        view.setHidden(!canDeal, named: "moneyRow")
        view.setHidden(!canDeal || !hasAdvisor, named: "opinionRow")
        view.setHidden(!canDeal || !hasAdvisor, named: "opinionPanel")
        view.setHidden(refusal != nil, named: "wantRow")
        view.setHidden(!canDeal, named: "amountRow")
        view.setHidden(offer == nil, named: "decline")
        view.setText(gameText.string(offer == nil ? DealText.neverMind : .notNow), named: "cancel")
        view.setDisabled(!canDeal, named: "makeDeal")
        fit()
    }

    // Only when the words have changed, as it's asked every frame.
    private func fit() {
        let now = ["words", "opinion", "amount"].map { view.text(named: $0) ?? "" } + [String(view.isHidden(named: "wantRow"))]
        guard now != laidOut else { return }
        laidOut = now
        view.fitSpeech(showsFigures: !view.isHidden(named: "wantRow"))
    }

    /// Draws the window, with an edge around each portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        view.outline("mayor", in: window)
        if !view.isHidden(named: "opinionRow") { view.outline("advisor", in: window) }
    }
}
