import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The budget (`Interface/budget.uix`), in a modal window that pauses the city: a tab for income,
/// one for expenses, and one for loans, with the totals under all three. It opens by itself when a
/// year needs attention, saying why.
@MainActor
final class BudgetWindow {
    enum Tab: String, CaseIterable {
        case income
        case expenses
        case loans

        var lines: [(name: String, money: KeyPath<BudgetYear, Int>)] {
            switch self {
            case .income: [("taxes", \.taxIncome), ("ordinancesEarn", \.ordinanceIncome), ("dealsEarn", \.dealIncome)]
            case .expenses:
                [
                    ("roads", \.roadFunded), ("fire", \.fireFunded), ("police", \.policeFunded), ("power", \.powerCost), ("venues", \.venueCost),
                    ("ordinancesCost", \.ordinanceCost), ("dealsCost", \.dealCost), ("loans", \.loanCost),
                ]
            case .loans: []
            }
        }

        var sliders: [(name: String, level: WritableKeyPath<BudgetLevels, Int>)] {
            switch self {
            case .income: [("taxes", \.taxRate)]
            case .expenses: [("roads", \.roads), ("fire", \.fire), ("police", \.police)]
            case .loans: []
            }
        }
    }

    // The lenders' cards, left to right, and a card's rows, top to bottom.
    private static let cards = ["first", "second", "third"]
    private static let rows = ["One", "Two", "Three", "Four"]

    let frame: WindowFrame
    private let view = Interface.view("budget", fallbackSize: Vector2(x: 540, y: 412))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var reason = ""
    // What the sliders show while one is dragged, and until the city has what it was let go at.
    private var levels: BudgetLevels?
    /// Told when the player asks for a loan, and of anything that couldn't be done.
    var onBorrow: ((LenderSpec) -> Void)?
    var onProblem: ((String) -> Void)?
    /// Whether the city may borrow at all. One being edited builds for free, and doesn't.
    var lends = true

    init(orders: CityOrders) {
        self.orders = orders
        frame = WindowFrame(view: view, title: gameText.string(BudgetText.title))
    }

    /// Opens the budget, on a tab or the one it was last on, with the reason it opened by itself, if it did.
    func open(on tab: Tab? = nil, reason: String? = nil, in windows: WindowManager) {
        self.reason = reason ?? ""
        levels = nil
        view.clearFocus()
        if let tab { view.setSelected(true, named: tab.rawValue + "Tab") }
        show()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "continue")), .closeRequested: windows.close(frame)
            case .view(.pressed(control: let name)): press(name)
            case .view(.changed(control: let name, value: let value)): move(name, to: value)
            case .view(.committed(control: let name, value: let value)): set(name, to: value)
            default: break
            }
        }
    }

    // A card's button borrows from its lender, or pays off the loan there is.
    private func press(_ name: String) {
        guard let card = Self.cards.firstIndex(where: { name == $0 + "Act" }), city.definitions.economy.lenders.indices.contains(card) else { return }
        let lender = city.definitions.economy.lenders[card]
        guard city.budget.loans[lender.id] != nil else {
            onBorrow?(lender)
            return
        }
        orders.give(.payOff(lender.id)) { [weak self] result in
            if case .refused(let reason)? = result { self?.onProblem?(reason.words) }
        }
    }

    // The figures follow a slider as it moves, and the city is only told once it's let go.
    private func move(_ slider: String, to value: Float) {
        guard let level = Tab.allCases.flatMap(\.sliders).first(where: { $0.name == slider })?.level else { return }
        var moved = levels ?? city.budget.levels
        moved[keyPath: level] = Int(value)
        levels = moved
        show()
    }

    private func set(_ slider: String, to value: Float) {
        move(slider, to: value)
        guard let chosen = levels, chosen != city.budget.levels else {
            levels = nil
            return
        }
        let command: CityCommand = slider == "taxes"
            ? .setTaxRate(chosen.taxRate) : .setFunding(roads: chosen.roads, fire: chosen.fire, police: chosen.police)
        orders.give(command) { [weak self] _ in
            // Another may have been moved since.
            if self?.levels == chosen { self?.levels = nil }
        }
        show()
    }

    /// Shows the figures as they stand. Call while it's open, as the funds can change under it.
    func show() {
        let levels = levels ?? city.budget.levels
        let outlook = city.budgetOutlook(at: levels)
        let isShort = reason.isEmpty && outlook.yearEnd.cut
        view.setText(isShort ? gameText.string(BudgetText.shortOfMoney) : reason, named: "reason")

        for tab in Tab.allCases {
            for (name, money) in tab.lines { show(name, outlook.soFar[keyPath: money], outlook.yearEnd[keyPath: money]) }
            for (name, level) in tab.sliders {
                view.setValue(Float(levels[keyPath: level]), named: name)
                view.setText(gameText.string(BudgetText.percent, levels[keyPath: level]), named: name + "Percent")
                view.setHidden(!orders.canBeGiven, named: name)
            }
        }
        showLoans()

        let contracts = city.neighbours.contractMoney()
        for name in ["incomeContracts", "expensesContracts"] {
            view.setText(gameText.string(BudgetText.contracts, Figures.money(contracts.income), Figures.money(contracts.cost)), named: name)
            view.setHidden(contracts == (0, 0), named: name)
        }

        show("income", outlook.soFar.income, outlook.yearEnd.income)
        show("expenses", outlook.soFar.expenses, outlook.yearEnd.expenses)
        showSigned("cashFlow", outlook.soFar.cashFlow, outlook.yearEnd.cashFlow)
        showSigned("funds", city.treasury.funds, outlook.fundsAtYearEnd)
        if let last = city.budget.lastYear {
            view.show(
                gameText.string(BudgetText.lastYear, Figures.money(last.income), Figures.money(last.expenses), Figures.money(last.cashFlow)),
                named: "lastYear", warning: last.needsAttention)
        } else {
            view.show(gameText.string(BudgetText.noYearYet), named: "lastYear", warning: false)
        }
    }

    private func showLoans() {
        let lenders = city.definitions.economy.lenders
        for (index, card) in Self.cards.enumerated() where lenders.indices.contains(index) {
            let (lender, loan) = (lenders[index], city.budget.loans[lenders[index].id])
            view.setText(lender.name, named: card + "Lender")
            let rows: [(label: BudgetText, value: String)] = if let loan {
                [
                    (.owed, Figures.money(loan.owed)), (.yearly, Figures.money(loan.payment)), (.left, Self.years(loan.yearsLeft)),
                    (.overdue, Figures.money(loan.overdue)),
                ]
            } else {
                [
                    (.lends, Figures.money(lender.amount)), (.payBack, Figures.money(lender.payBack)), (.yearly, Figures.money(lender.payment)),
                    (.lasts, Self.years(lender.years)),
                ]
            }
            let isOverdue = (loan?.overdue ?? 0) > 0
            for (row, shown) in zip(Self.rows, rows) {
                // The last row is only there for a loan while something is overdue.
                let isHidden = shown.label == .overdue && !isOverdue
                view.setText(isHidden ? "" : gameText.string(shown.label), named: card + row + "Label")
                view.setText(isHidden || shown.label == .overdue ? "" : shown.value, named: card + row)
            }
            view.setText(isOverdue ? rows[3].value : "", named: card + "FourWarning")
            view.setText(gameText.string(loan == nil ? BudgetText.borrow : .payOff), named: card + "Act")
            let canAct = loan.map { city.treasury.canAfford($0.owed) } ?? (city.refusal(toBorrowFrom: lender.id) == nil)
            view.setDisabled(!canAct, named: card + "Act")
            view.setHidden(!orders.canBeGiven || !lends, named: card + "Act")
        }
        let loans = city.budget.loans
        let (note, isWarning): (String, Bool) =
            if !lends { (gameText.string(BudgetText.noLoansWhileEditing), false) }
            else if loans.comeFirst { (gameText.string(BudgetText.lendersFirst), true) }
            else if loans.overdue > 0 { (gameText.string(BudgetText.noLoansOverdue), true) }
            else if !city.disastersUnderWay.isEmpty { (gameText.string(BudgetText.noLoansDuringDisaster), false) }
            else { (gameText.string(BudgetText.loanTerms, city.firstLoanPaymentYear), false) }
        view.setText(isWarning ? "" : note, named: "loansNote")
        view.setText(isWarning ? note : "", named: "loansWarning")
    }

    private static func years(_ count: Int) -> String {
        count == 1 ? gameText.string(BudgetText.oneYear) : gameText.string(BudgetText.years, count)
    }

    private func show(_ line: String, _ soFar: Int, _ yearEnd: Int) {
        view.setText(Figures.money(soFar), named: line + "SoFar")
        view.setText(Figures.money(yearEnd), named: line + "YearEnd")
    }

    private func showSigned(_ line: String, _ soFar: Int, _ yearEnd: Int) {
        view.show(Figures.money(soFar), named: line + "SoFar", warning: soFar < 0)
        view.show(Figures.money(yearEnd), named: line + "YearEnd", warning: yearEnd < 0)
    }

    /// Draws the window, with an edge around each lender's card.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        guard view.isSelected(named: "loansTab") else { return }
        for card in Self.cards { view.outline(card + "Card", in: window) }
    }

    /// Why a settled year opens the budget by itself, or nil when it doesn't need to: the money ran
    /// out and funding was cut, a loan went unpaid, or the city spent more than it made.
    static func reason(for year: BudgetYear) -> String? {
        guard year.needsAttention else { return nil }
        if year.cut { return gameText.string(BudgetText.moneyRanOut) }
        if year.loanMissed > 0 { return gameText.string(BudgetText.loanMissed, Figures.money(year.loanMissed)) }
        return gameText.string(BudgetText.upkeepOverTaxes, Figures.money(year.expenses), Figures.money(year.income))
    }
}
