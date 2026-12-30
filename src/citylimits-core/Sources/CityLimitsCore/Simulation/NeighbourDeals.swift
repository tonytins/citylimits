/// The deals for power with the made-up neighbours: what one can be for, and whether a neighbour takes it.
/// The same goes whoever starts it.
extension CityNeighbours {
    /// A deal is for some number of these.
    public static let powerStep = 50
    /// The most a neighbour sells the city.
    public static let mostSold = 300

    /// The most power a deal of a kind is for, whatever the city can spare.
    public static func mostPower(_ kind: DealKind) -> Int { kind == .cityBuys ? mostSold : mostBought }

    /// A year's money for some power, from the neighbour on a side or to it.
    public func price(_ kind: DealKind, _ power: Int, on side: Side) -> Int {
        let neighbour = neighbour(side)
        return power * (kind == .cityBuys ? neighbour.charges : neighbour.pays) / 100
    }

    /// Whether the offer waiting is to go on with a deal the city has with that neighbour.
    public func asksToRenew(_ side: Side) -> Bool { offer?.side == side && deal(with: side) != nil }

    /// A neighbour whose deal is in its last year asks to go on with it, once.
    func askToRenew(at step: Int) -> Offer? {
        guard offer == nil, !renewsDeals else { return nil }
        guard let deal = deals.first(where: {
            $0.endStep - step <= CityCalendar.stepsPerYear && !renewalsAsked.contains($0.side) && nextDoor[$0.side] == nil && hasLiveLine(to: $0.side)
        }) else { return nil }
        renewalsAsked.insert(deal.side)
        offer = newOffer(deal.side, deal.kind, deal.power, at: step)
        return offer
    }

    func newOffer(_ side: Side, _ kind: DealKind, _ power: Int, at step: Int) -> Offer {
        Offer(
            side: side, kind: kind, power: power, money: price(kind, power, on: side), years: Self.termYears,
            expiresStep: step + Self.offerCounts * CityCalendar.stepsPerCount)
    }

    /// Puts a deal in force. One that renews another takes its place at once, and runs its years from that one's end.
    func sign(_ side: Side, _ kind: DealKind, power: Int, money: Int, years: Int, at step: Int) -> Deal {
        let start = asksToRenew(side) ? max(step, deal(with: side)?.endStep ?? step) : step
        deals.removeAll { $0.side == side }
        renewalsAsked.remove(side)
        if offer?.side == side { offer = nil }
        let deal = Deal(side: side, kind: kind, power: power, money: money, endStep: start + years * CityCalendar.stepsPerYear)
        deals.append(deal)
        return deal
    }
}

extension CitySimulation {
    /// The power the city has left over, which it could sell on a side. While parts of it are dark, there's none. What a deal
    /// there already sends or brings is counted as if it were over, as another would take its place.
    public func sparePower(on side: Side) -> Int {
        let standing = neighbours.deal(with: side).flatMap { neighbours.hasLiveLine(to: side) ? $0 : nil }
        let sold = standing.map { $0.kind == .citySells ? $0.power : -$0.power } ?? 0
        if power.isBrownedOut { return max(0, sold) }
        return max(0, plantCapacity + neighbours.powerTraded() + sold - power.poweredTileCount)
    }

    /// The most power a deal of a kind can be for on a side now, in whole steps: nothing when the city has none to sell.
    public func mostPower(_ kind: DealKind, on side: Side) -> Int {
        let most = kind == .cityBuys ? CityNeighbours.mostSold : min(CityNeighbours.mostBought, sparePower(on: side))
        return most / CityNeighbours.powerStep * CityNeighbours.powerStep
    }

    /// Why the made-up neighbour on a side won't deal with the city at all, or nil when it would.
    public func refusalToDeal(on side: Side) -> CommandRefusal? {
        if neighbours.nextDoor[side] != nil { return .realCityThere }
        if neighbours.deal(with: side) != nil && !neighbours.asksToRenew(side) { return .dealStanding }
        if census.cityPopulation < CityNeighbours.dealPopulation { return .tooFewPeople }
        if neighbours.holdsGrudge(side, at: tickCount) { return .holdsGrudge }
        if !neighbours.connections(to: side).contains(.power) { return .linesDontMeet }
        return neighbours.hasLiveLine(to: side) ? nil : .lineLeadsNowhere
    }

    /// How a deal on a side looks from the city's own figures.
    public func dealAdvice(on side: Side, _ kind: DealKind, power amount: Int) -> DealAdvice {
        let spare = sparePower(on: side)
        if kind == .citySells {
            if power.isBrownedOut { return .sellsInTheDark }
            let left = max(0, spare - amount)
            return left < DealAdvice.littlePower ? .leavesLittle(left) : .earnsItsKeep(left: left)
        }
        if power.isBrownedOut { return .lightsUp }
        if spare >= amount { return .notNeeded(spare: spare) }
        // What the deal there comes to now is in the year's estimate already.
        let standing = neighbours.deal(with: side).map { $0.kind == .cityBuys ? $0.money : -$0.money } ?? 0
        let cash = estimateBudget().cashFlow + standing - neighbours.price(kind, amount, on: side)
        if cash < 0 { return .runsAtALoss(-cash) }
        return spare == 0 ? .nothingSpare : .roomToGrow(spare: spare)
    }

    /// Makes a deal on the player's terms, at the neighbour's price, and says why if it can't. An offer from that neighbour is
    /// answered by it.
    func makeDeal(_ side: Side, _ kind: DealKind, power: Int) -> CommandRefusal? {
        if let refusal = refusalToDeal(on: side) { return refusal }
        guard power > 0, power <= CityNeighbours.mostPower(kind), power.isMultiple(of: CityNeighbours.powerStep) else { return .badAmount }
        guard power <= mostPower(kind, on: side) else { return .notEnoughPower }
        sign(side, kind, power: power, money: neighbours.price(kind, power, on: side), years: CityNeighbours.termYears)
        return nil
    }

    /// Takes the offer on the table as it is, and says why if it can't.
    func acceptOffer() -> CommandRefusal? {
        guard let offer = neighbours.offer else { return .noOffer }
        // It was made for what was spare then.
        guard offer.kind == .cityBuys || offer.power <= sparePower(on: offer.side) else { return .notEnoughPower }
        sign(offer.side, offer.kind, power: offer.power, money: offer.money, years: offer.years)
        return nil
    }

    private func sign(_ side: Side, _ kind: DealKind, power: Int, money: Int, years: Int) {
        let deal = neighbours.sign(side, kind, power: power, money: money, years: years, at: tickCount)
        tell(.accepted, deal.side, deal.kind, deal.power, deal.money)
    }
}

/// What there is to say of a deal for power before it's made.
public enum DealAdvice: Hashable, Sendable {
    /// Less than this is soon used up.
    static let littlePower = 100

    case lightsUp
    case notNeeded(spare: Int)
    /// The city would lose this much in a year with it.
    case runsAtALoss(Int)
    case nothingSpare
    case roomToGrow(spare: Int)
    case sellsInTheDark
    case leavesLittle(Int)
    case earnsItsKeep(left: Int)
}
