/// Someone who lends a city money. There are three, one card each in the budget window, which a mod
/// may change and can't add to.
public struct LenderSpec: Hashable, Sendable {
    public var id: String
    public var name: String
    public var amount: Int
    /// What's paid back over the amount, in percent of it, however long it takes.
    public var interest: Int
    public var years: Int

    public init(id: String, name: String, amount: Int, interest: Int, years: Int) {
        (self.id, self.name, self.amount, self.interest, self.years) = (id, name, amount, interest, years)
    }

    /// All that's paid back.
    public var payBack: Int { amount + (amount * interest + 99) / 100 }
    /// What's paid each year, the last one less when it doesn't divide evenly.
    public var payment: Int { (payBack + years - 1) / years }
}

/// Money a city has borrowed. It has its own terms, so changing a lender changes only new loans.
public struct CityLoan: Hashable, Sendable {
    /// The id of the lender it's from.
    public let lender: String
    /// What's left to pay, interest, fees, and what's overdue included.
    public internal(set) var owed: Int
    public let payment: Int
    /// What was missed and hasn't been made up, with its fees.
    public internal(set) var overdue = 0
    /// Whether the year it was taken in isn't over. That one has no payment.
    public internal(set) var waits = true

    /// This year's payment, apart from what's overdue.
    var nextPayment: Int { min(payment, owed - overdue) }
    var due: Int { overdue + nextPayment }
    /// The years left when none is missed.
    public var yearsLeft: Int { (owed - overdue + payment - 1) / payment }
}

/// What the city owes, one loan to a lender at most. They're paid once a year, as it's settled.
public struct CityLoans: Hashable, Sendable {
    /// After this many years behind in a row, lenders are paid before anything else, up to a share
    /// of the year's income, in percent. It leaves the city something to catch up with.
    public static let yearsOfPatience = 2
    public static let shareOfIncome = 50
    /// What missing money costs, once, in percent of it.
    public static let lateFee = 10

    /// In the order they were taken.
    public internal(set) var standing: [CityLoan] = []
    /// The years in a row that ended with something overdue.
    public internal(set) var yearsBehind = 0

    public init() {}

    public var isEmpty: Bool { standing.isEmpty }
    public var owed: Int { standing.reduce(0) { $0 + $1.owed } }
    public var overdue: Int { standing.reduce(0) { $0 + $1.overdue } }
    /// Whether the lenders are paid before the roads.
    public var comeFirst: Bool { yearsBehind >= Self.yearsOfPatience }
    /// The most the lenders are paid before the roads. The rest of what's due waits its turn.
    func paidFirst(ofIncome income: Int) -> Int { comeFirst ? income * Self.shareOfIncome / 100 : 0 }

    /// The loan from a lender, if there's one.
    public subscript(lender: String) -> CityLoan? { standing.first { $0.lender == lender } }

    /// What's due as the year is settled. `countingNew` counts the loans that wait for the next one too.
    func due(countingNew: Bool = false) -> Int {
        standing.reduce(0) { $0 + ($1.waits && !countingNew ? 0 : $1.due) }
    }

    /// Pays what's due from `paid`, the oldest loan first and what's overdue before the rest, and
    /// says what came of it.
    mutating func settle(paid: Int) -> LoanYear {
        var left = paid
        var year = LoanYear(paid: paid)
        let (wereFirst, wereBehind) = (comeFirst, overdue > 0)
        for index in standing.indices {
            var loan = standing[index]
            if loan.waits {
                loan.waits = false
            } else {
                let amount = min(left, loan.due)
                let newlyMissed = min(loan.nextPayment, loan.due - amount)
                let fee = (newlyMissed * Self.lateFee + 99) / 100
                left -= amount
                loan.overdue = loan.due - amount + fee
                loan.owed += fee - amount
                year.missed += newlyMissed
                year.fee += fee
            }
            standing[index] = loan
        }
        year.paidUp = standing.filter { $0.owed == 0 }.map(\.lender)
        standing.removeAll { $0.owed == 0 }
        yearsBehind = overdue > 0 ? yearsBehind + 1 : 0
        year.startsComingFirst = comeFirst && !wereFirst
        year.caughtUp = wereBehind && overdue == 0
        return year
    }

    /// Takes a loan off, paid, and gives it.
    mutating func remove(_ lender: String) -> CityLoan? {
        guard let index = standing.firstIndex(where: { $0.lender == lender }) else { return nil }
        let loan = standing.remove(at: index)
        if overdue == 0 { yearsBehind = 0 }
        return loan
    }
}

/// What a year's end came to for the loans.
public struct LoanYear: Hashable, Sendable {
    public var paid: Int
    /// What of this year's payments was missed, and the fee for it.
    public var missed = 0
    public var fee = 0
    /// The lenders who've had all their money.
    public var paidUp: [String] = []
    /// Whether the lenders are paid before anything else from here on.
    public var startsComingFirst = false
    public var caughtUp = false
}

/// Something about a loan, for whoever is watching.
public enum LoanNews: Hashable, Sendable {
    case taken(LenderSpec)
    /// Paid off by the mayor, ahead of time.
    case paidOff(lender: String, amount: Int)
    /// Paid up by the yearly payments.
    case paidUp(lender: String)
    case missed(Int, fee: Int)
    /// The lenders are paid before anything else from here on.
    case comesFirst
    case caughtUp
}

/// How a loan looks to someone who'd rather the city did without one, from its own figures.
public enum LoanAdvice: Hashable, Sendable {
    /// The city has the money already.
    case hasTheMoney
    /// It will have it by itself, in so many years.
    case waits(years: Int)
    /// A point more in taxes brings in so much a year.
    case raisesTaxes(Int)
    /// Its ordinances cost so much a year.
    case cutsOrdinances(Int)
    /// Nothing easier is left.
    case needsIt

    /// The longest a city is told to wait, and the highest tax worth raising to do without a loan.
    static let mostYearsToWait = 5
    static let highestTax = 9
}

extension CitySimulation {
    /// Why the city can't borrow from a lender now, or nil when it can.
    public func refusal(toBorrowFrom id: String) -> CommandRefusal? {
        guard let lender = definitions.lender(id) else { return .noLender }
        guard budget.loans[id] == nil else { return .loanStanding }
        guard budget.loans.overdue == 0 else { return .loanOverdue }
        guard disastersUnderWay.isEmpty else { return .disasterUnderWay }
        guard treasury.funds + lender.amount <= MoneyCrossed.mostFunds else { return .treasuryFull }
        return nil
    }

    /// Borrows from a lender, and says why if it can't.
    func borrow(from id: String) -> CommandRefusal? {
        if let refusal = refusal(toBorrowFrom: id) { return refusal }
        guard let lender = definitions.lender(id) else { return .noLender }
        budget.loans.standing.append(CityLoan(lender: id, owed: lender.payBack, payment: lender.payment))
        treasury.settle(lender.amount)
        onEvent?(.loan(.taken(lender)))
        return nil
    }

    /// Pays off all that's owed to a lender, and says why if it can't.
    func payOff(_ lender: String) -> CommandRefusal? {
        guard let loan = budget.loans[lender] else { return .noLoan }
        guard treasury.spend(loan.owed) else { return .notEnoughMoney }
        _ = budget.loans.remove(lender)
        onEvent?(.loan(.paidOff(lender: lender, amount: loan.owed)))
        return nil
    }

    /// The year a loan's first payment is due at the end of, when it's new or would be taken now.
    public var firstLoanPaymentYear: Int { CityCalendar.date(at: nextSettlement + CityCalendar.countsPerYear).year - 1 }

    /// How a loan from a lender looks from the city's own figures.
    public func loanAdvice(on lender: LenderSpec) -> LoanAdvice {
        if treasury.funds >= lender.amount { return .hasTheMoney }
        let year = estimateBudget()
        if year.cashFlow > 0 {
            let years = (lender.amount - treasury.funds + year.cashFlow - 1) / year.cashFlow
            if years <= LoanAdvice.mostYearsToWait { return .waits(years: years) }
        }
        var raised = budget.levels
        raised.taxRate += 1
        let gain = raised.taxRate <= LoanAdvice.highestTax ? estimateBudget(at: raised).taxIncome - year.taxIncome : 0
        if gain > 0 { return .raisesTaxes(gain) }
        let ordinances = ordinances.yearlyMoney(population: census.cityPopulation).cost
        return ordinances > 0 ? .cutsOrdinances(ordinances) : .needsIt
    }
}
