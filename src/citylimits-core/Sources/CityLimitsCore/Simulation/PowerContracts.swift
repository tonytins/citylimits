/// What a power contract with the real city next door says, from one city's side of the border.
public struct PowerTerms: Hashable, Sendable {
    /// Most of a map's tiles.
    public static let mostPower = 10_000
    public static let mostMoney = 1_000_000
    public static let mostYears = 100

    public let kind: DealKind
    /// Tiles' worth of power.
    public let power: Int
    /// A year's money, for all of the power.
    public let money: Int
    public let years: Int

    public init(_ kind: DealKind, power: Int, money: Int, years: Int) { (self.kind, self.power, self.money, self.years) = (kind, power, money, years) }

    public var isValid: Bool { (1...Self.mostPower).contains(power) && (0...Self.mostMoney).contains(money) && (1...Self.mostYears).contains(years) }

    /// The same contract as the other city has it.
    public var mirrored: PowerTerms { PowerTerms(kind == .cityBuys ? .citySells : .cityBuys, power: power, money: money, years: years) }

    /// What some of the power costs in a month of the contract, counted from 0. A year's bills add
    /// up to the year's money, whatever it divides into.
    func bill(month: Int, tiles: Int) -> Int {
        let year = money * tiles / power
        return year * (month % 12 + 1) / 12 - year * (month % 12) / 12
    }
}

/// A power contract in force. It begins at the next month after both cities agreed, and each city
/// counts its years on its own clock, as they may be at different dates in a region from when one could be played alone.
public struct PowerContract: Hashable, Sendable {
    /// Which contract across this border it is, from 1.
    public let number: Int
    public let terms: PowerTerms
    public let startStep: Int
    /// The months the buyer has been billed for. The seller's isn't kept.
    public internal(set) var months = 0
    /// The power crossing now, which is less than agreed when the seller can't make it, and none
    /// when the buyer couldn't pay or the lines don't meet.
    public internal(set) var delivered = 0
    /// The money paid, or for the seller received, so far.
    public internal(set) var paid = 0

    public var endStep: Int { startStep + terms.years * CityCalendar.stepsPerYear }
}

/// What a city and the one across a border have between them about power.
public struct PowerDealings: Hashable, Sendable {
    /// What this city has offered, until it's answered or withdrawn.
    public internal(set) var offered: PowerTerms?
    /// What the other has.
    public internal(set) var asked: PowerTerms?
    public internal(set) var contract: PowerContract?
    /// The number of the last contract agreed, and of the last one broken. Both only grow, so a
    /// region can tell which city has the news.
    public internal(set) var agreed = 0
    public internal(set) var broken = 0

    public init() {}
}

/// News of a power contract with the real city next door, or of an offer of one.
public struct ContractNews: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case asked
        case withdrawn
        case signed
        /// Turned down, by the other city or by this one.
        case declined(byOther: Bool)
        case ended
        case broken(byOther: Bool)
        /// Less of the power arrives than was agreed.
        case short(tiles: Int)
        /// All of it arrives again.
        case whole
        /// This city couldn't pay for a month's power, and gets none.
        case unpaid
    }

    public let side: Side
    /// The other city's name.
    public let name: String
    public let kind: Kind
    /// From this city's side of the border.
    public let terms: PowerTerms
}

/// What's done about power across a border. The player makes offers and answers them, and the region
/// tells each city what the other did.
public enum PowerCommand: Hashable, Sendable {
    case offer(PowerTerms)
    case withdraw
    /// The terms are the ones the player saw, in case the offer has changed since.
    case accept(PowerTerms)
    case decline

    /// The other city's offer as it stands, or none.
    case asked(PowerTerms?)
    /// The other city turned this one's offer down.
    case declined
    /// The other city accepted.
    case agreed(Int, PowerTerms)
    /// The other city broke the contract.
    case broken(Int)
    /// The buyer gets this much power for a month, and pays for it.
    case bill(month: Int, tiles: Int)
    /// The seller gives this much from now on, and has been paid this much in all.
    case supply(tiles: Int, paid: Int)

    var isRegionOnly: Bool {
        switch self {
        case .offer, .withdraw, .accept, .decline: false
        case .asked, .declined, .agreed, .broken, .bill, .supply: true
        }
    }
}

extension CityNeighbours {
    /// Whether nothing on a side stands in the way of a contract with the city there.
    func isFreeForContract(_ side: Side) -> Bool { power[side]?.contract == nil && deal(with: side) == nil }

    /// What the contracts come to in a year, at the power that crosses now. They're paid each month,
    /// so the year's settlement has no part in it.
    public func contractMoney() -> (income: Int, cost: Int) {
        var (income, cost) = (0, 0)
        for contract in power.values.compactMap(\.contract) {
            let money = contract.terms.money * contract.delivered / contract.terms.power
            if contract.terms.kind == .cityBuys { cost += money } else { income += money }
        }
        return (income, cost)
    }

    /// Where the power bought from real cities comes onto the map.
    func powerEntries() -> [(x: Int, y: Int)] {
        Side.allCases.filter { side in power[side]?.contract.map { $0.terms.kind == .cityBuys && $0.delivered > 0 } ?? false }.flatMap(powerLines)
    }
}

extension CitySimulation {
    /// The power the city's own plants can make, as they stand.
    public var plantCapacity: Int {
        var made = 0
        for y in 0..<map.height {
            for x in 0..<map.width where map[x, y].isBuildingCenter { made += definitions.power(of: map[x, y], on: map) ?? 0 }
        }
        return made * max(0, scaled(.powerCapacity, 100)) / 100
    }

    /// The power left to sell across a side, after what's sold on the others: none when the line there isn't joined to a plant.
    public func spareToSell(on side: Side) -> Int {
        guard neighbours.hasLiveLine(to: side) else { return 0 }
        let contracts = neighbours.power.filter { $0.key != side }.compactMap(\.value.contract).filter { $0.terms.kind == .citySells }.map(\.delivered)
        let deals = neighbours.deals.filter { $0.kind == .citySells }.map(\.power)
        return max(0, plantCapacity - (contracts + deals).reduce(0, +))
    }

    func carryOut(_ command: PowerCommand, on side: Side) -> CommandRefusal? {
        var dealings = neighbours.power[side] ?? PowerDealings()
        var news: (kind: ContractNews.Kind, terms: PowerTerms)?
        switch command {
        case .offer(let terms):
            guard terms.isValid else { return .badTerms }
            if let refusal = whyNoContract(on: side) { return refusal }
            dealings.offered = terms
        case .withdraw:
            guard dealings.offered != nil else { return .noOffer }
            dealings.offered = nil
        case .accept(let terms):
            guard let asked = dealings.asked else { return .noOffer }
            guard asked == terms else { return .offerChanged }
            if let refusal = whyNoContract(on: side) { return refusal }
            agree(&dealings, dealings.agreed + 1, terms)
            news = (.signed, terms)
        case .decline:
            guard let asked = dealings.asked else { return .noOffer }
            news = (.declined(byOther: false), asked)
            dealings.asked = nil
        case .asked(let terms):
            guard terms?.isValid != false else { return .badTerms }
            if let terms {
                news = (.asked, terms)
            } else if let asked = dealings.asked {
                news = (.withdrawn, asked)
            }
            dealings.asked = terms
        case .declined:
            guard let offered = dealings.offered else { return .noOffer }
            news = (.declined(byOther: true), offered)
            dealings.offered = nil
        case .agreed(let number, let terms):
            guard terms.isValid, number > dealings.agreed else { return .badTerms }
            agree(&dealings, number, terms)
            news = (.signed, terms)
        case .broken(let number):
            guard number > dealings.broken else { return .noDeal }
            (dealings.broken, dealings.agreed) = (number, max(number, dealings.agreed))
            if let contract = dealings.contract, contract.number <= number {
                dealings.contract = nil
                news = (.broken(byOther: true), contract.terms)
            }
        case .bill(let month, let tiles):
            guard var contract = dealings.contract, contract.terms.kind == .cityBuys else { return .noDeal }
            guard (contract.months..<contract.terms.years * 12).contains(month), (0...contract.terms.power).contains(tiles) else { return .badTerms }
            let bill = contract.terms.bill(month: month, tiles: tiles)
            let isPaid = bill == 0 || treasury.spend(bill)
            let (isFirst, before) = (contract.months == 0, contract.delivered)
            contract.months = month + 1
            contract.delivered = isPaid ? tiles : 0
            contract.paid += isPaid ? bill : 0
            if isFirst || contract.delivered != before {
                news = isPaid ? Self.arrival(of: contract, wasFlowing: !isFirst).map { ($0, contract.terms) } : (.unpaid, contract.terms)
            }
            dealings.contract = contract
        case .supply(let tiles, let paid):
            guard var contract = dealings.contract, contract.terms.kind == .citySells else { return .noDeal }
            guard (0...contract.terms.power).contains(tiles), (contract.paid...MoneyCrossed.most).contains(paid) else { return .badTerms }
            let amount = max(0, min(paid - contract.paid, MoneyCrossed.mostFunds - treasury.funds))
            guard amount > 0 || contract.delivered != tiles else { return .treasuryFull }
            treasury.settle(amount)
            let before = contract.delivered
            contract.delivered = tiles
            if tiles != before { news = Self.arrival(of: contract, wasFlowing: before > 0 || contract.paid > 0).map { ($0, contract.terms) } }
            contract.paid += amount
            dealings.contract = contract
        }
        neighbours.power[side] = dealings == PowerDealings() ? nil : dealings
        if let news { tell(news.kind, side, news.terms) }
        return nil
    }

    // What there is to say of a month's power: nothing when all of it starts to arrive.
    private static func arrival(of contract: PowerContract, wasFlowing: Bool) -> ContractNews.Kind? {
        if contract.delivered < contract.terms.power { return .short(tiles: contract.delivered) }
        return wasFlowing ? .whole : nil
    }

    private func tell(_ kind: ContractNews.Kind, _ side: Side, _ terms: PowerTerms) {
        guard let other = neighbours.nextDoor[side] else { return }
        onEvent?(.contract(ContractNews(side: side, name: other.name, kind: kind, terms: terms)))
    }

    /// Breaks the contract with the real city on a side. A year's money goes to it, as money sent,
    /// so unlike a made-up city's it has to be there: a debt would make money for the other city.
    func breakContract(with side: Side) -> CommandRefusal? {
        guard var dealings = neighbours.power[side], let contract = dealings.contract else { return .noDeal }
        guard contract.terms.money == 0 || treasury.spend(contract.terms.money) else { return .notEnoughMoney }
        (dealings.contract, dealings.broken) = (nil, contract.number)
        neighbours.power[side] = dealings
        if contract.terms.money > 0 { neighbours.money[side, default: MoneyCrossed()].sent += contract.terms.money }
        rating.hold(MayorRating.dealPoints, on: .deals)
        tell(.broken(byOther: false), side, contract.terms)
        return nil
    }

    /// Ends the contracts whose years are up.
    func endContracts() {
        for side in Side.allCases {
            guard let contract = neighbours.power[side]?.contract, tickCount >= contract.endStep else { continue }
            neighbours.power[side]?.contract = nil
            tell(.ended, side, contract.terms)
        }
    }

    private func whyNoContract(on side: Side) -> CommandRefusal? {
        guard let other = neighbours.nextDoor[side] else { return .noCityThere }
        guard neighbours.isFreeForContract(side) else { return .dealStanding }
        return other.joined.contains(.power) ? nil : .linesDontMeet
    }

    private func agree(_ dealings: inout PowerDealings, _ number: Int, _ terms: PowerTerms) {
        let start = (tickCount / CityCalendar.stepsPerMonth + 1) * CityCalendar.stepsPerMonth
        (dealings.offered, dealings.asked, dealings.agreed) = (nil, nil, number)
        dealings.contract = PowerContract(number: number, terms: terms, startStep: start)
    }
}

// MARK: - As words

extension PowerTerms {
    var words: String { "\(kind == .cityBuys ? "buy" : "sell") \(power) \(money) \(years)" }

    init(words: some Collection<String>) throws(FormatError) {
        let usage = "Power's terms are written: buy|sell <tiles> <money a year> <years>"
        let words = Array(words)
        guard words.count == 4, ["buy", "sell"].contains(words[0]), let power = Int(words[1]), let money = Int(words[2]), let years = Int(words[3]) else {
            throw FormatError(usage)
        }
        self.init(words[0] == "buy" ? .cityBuys : .citySells, power: power, money: money, years: years)
    }
}

extension PowerCommand {
    /// As it's written after `power <side>`.
    var words: String {
        switch self {
        case .offer(let terms): "offer \(terms.words)"
        case .withdraw: "withdraw"
        case .accept(let terms): "accept \(terms.words)"
        case .decline: "decline"
        case .asked(let terms): "asked \(terms?.words ?? "none")"
        case .declined: "declined"
        case .agreed(let number, let terms): "agreed \(number) \(terms.words)"
        case .broken(let number): "broken \(number)"
        case .bill(let month, let tiles): "bill \(month) \(tiles)"
        case .supply(let tiles, let paid): "supply \(tiles) \(paid)"
        }
    }

    init(words: some Collection<String>) throws(FormatError) {
        let (what, rest) = (words.first ?? "", Array(words.dropFirst()))
        func numbers(_ count: Int, _ usage: String) throws(FormatError) -> [Int] {
            let numbers = rest.prefix(count).compactMap { Int($0) }
            guard numbers.count == count else { throw FormatError("'power <side> \(what)' is written: \(usage)") }
            return numbers
        }
        func end(_ count: Int) throws(FormatError) {
            guard rest.count == count else { throw FormatError("'power <side> \(what)' takes \(count) more.") }
        }
        switch what {
        case "offer": self = .offer(try PowerTerms(words: rest))
        case "accept": self = .accept(try PowerTerms(words: rest))
        case "withdraw":
            try end(0)
            self = .withdraw
        case "decline":
            try end(0)
            self = .decline
        case "asked": self = .asked(rest == ["none"] ? nil : try PowerTerms(words: rest))
        case "declined":
            try end(0)
            self = .declined
        case "agreed":
            let number = try numbers(1, "agreed <number> <terms>")[0]
            self = .agreed(number, try PowerTerms(words: rest.dropFirst()))
        case "broken":
            try end(1)
            self = .broken(try numbers(1, "broken <number>")[0])
        case "bill":
            try end(2)
            let given = try numbers(2, "bill <month> <tiles>")
            self = .bill(month: given[0], tiles: given[1])
        case "supply":
            try end(2)
            let given = try numbers(2, "supply <tiles> <money paid in all>")
            self = .supply(tiles: given[0], paid: given[1])
        default: throw FormatError("power: '\(what)' isn't offer, withdraw, accept, or decline.")
        }
    }
}
