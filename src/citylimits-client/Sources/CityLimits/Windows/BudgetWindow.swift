import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The budget (`Interface/budget.uix`), in a modal window that pauses the city: a tab for income,
/// one for expenses, and one for loans, with a line of totals under all three. It opens by itself when a
/// year needs attention, saying why.
@MainActor
final class BudgetWindow {
    enum Tab: String, CaseIterable {
        case income
        case expenses
        case loans

        var lines: [(name: String, money: KeyPath<BudgetYear, Int>)] {
            switch self {
            case .income: [("taxes", \.taxIncome), ("ordinancesEarn", \.ordinanceIncome), ("dealsEarn", \.dealIncome), ("grant", \.grantIncome)]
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
    private static let rows = ["One", "Two", "Three"]

    // The lines, from the top, a little closer together when mods bring many to the expenses. Then what's under
    // them, and under the page, which moves with them.
    private static let firstLine: Float = 42
    private static let lineHeight: Float = 23
    private static let closeLineHeight: Float = 20
    private static let mostRoomyLines = 11
    private static let mostServices = 8
    // As many as fit in the smallest window, with the eight that are always there.
    private static let mostExpenses = 18
    private static let ownExpenses = 8
    private static let lineParts = ["Label", "", "Percent", "SoFar", "YearEnd", "YearEndNone"]
    private static let totals = [
        "reason", "fundsLabel", "funds", "fundsWarning", "thisYearLabel", "thisYear", "thisYearGood", "thisYearWarning", "lastYearLabel", "lastYear",
        "lastYearGood", "lastYearWarning", "continue",
    ]

    let frame: WindowFrame
    private let view = Interface.view("budget", fallbackSize: Vector2(x: 540, y: 412))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var reason = ""
    // What mods earn and cost, a line for each, and how many there was last room made for.
    private var modLines: (earns: [ModLine], costs: [ModLine]) = ([], [])
    private var laidOut: (earns: Int, costs: Int)?
    // Where the document has the line under the expenses' total, and how far down it is now.
    private var contractsTop: Float = 0
    private var stretched: Float = 0
    // What the sliders show while one is dragged, and until the city has what it was let go at.
    private var levels: BudgetLevels?
    /// Told when the player asks for a loan, and of anything that couldn't be done.
    var onBorrow: ((LenderSpec) -> Void)?
    var onProblem: ((String) -> Void)?
    /// Whether the city may borrow at all. One being edited builds for free, and doesn't.
    var lends = true

    init(orders: CityOrders) {
        self.orders = orders
        frame = Interface.frame(view, title: gameText.string(BudgetText.title))
        contractsTop = view.bounds(named: "expensesContracts", at: .zero)?.y ?? 0
        nameServices()
        layOut()
    }

    // The mods' public services, with the names their lines have in the document.
    private var services: [(name: String, service: PublicServiceSpec)] {
        city.definitions.publicServices.prefix(Self.mostServices).enumerated().map { ("service\($0.offset + 1)", $0.element) }
    }

    private var grant: RatingGrant? { city.definitions.economy.grant }

    // Makes room for the lines there are on each page, and leaves out the document's others.
    private func layOut() {
        let services = services.map(\.name)
        let (earns, costs) = (Self.names("modEarns", modLines.earns), Self.names("modCosts", modLines.costs))
        let spare = (services.count..<Self.mostServices).map { "service\($0 + 1)" }
            + (grant == nil ? ["grant"] : []) + (earns.count..<ModLine.most).map { "modEarns\($0 + 1)" } + (costs.count..<ModLine.most).map { "modCosts\($0 + 1)" }
        for line in spare { for part in Self.lineParts { view.setHidden(true, named: line + part) } }
        for line in earns + costs { for part in ["Label", "SoFar"] { view.setHidden(false, named: line + part) } }

        place(["taxes", "ordinancesEarn", "dealsEarn"] + (grant == nil ? [] : ["grant"]) + earns, over: "income")
        let end = place(["roads", "fire", "police"] + services + ["power", "venues", "ordinancesCost", "dealsCost"] + costs + ["loans"], over: "expenses")

        // The contracts' line is under the total, and the page ends a little below it.
        let down = max(0, end + Self.lineHeight - contractsTop) - stretched
        guard down != 0 else { return }
        stretched += down
        for name in ["incomeContracts", "expensesContracts"] + Self.totals { move(name) { $0.y += down } }
        for name in ["incomePanel", "expensesPanel"] { move(name) { $0.height += down } }
        view.setWindowSize(Vector2(x: view.windowSize.x, y: view.windowSize.y + down))
    }

    // Puts a page's lines from its top and its total under them, and says where that is.
    @discardableResult
    private func place(_ lines: [String], over total: String) -> Float {
        let height = lines.count > Self.mostRoomyLines ? Self.closeLineHeight : Self.lineHeight
        for (index, line) in lines.enumerated() {
            for part in Self.lineParts { move(line + part) { $0.y = Self.firstLine + Float(index) * height } }
        }
        let rule = Self.firstLine + Float(lines.count) * height
        move(total + "Rule") { $0.y = rule }
        for name in ["Label", "SoFar", "YearEnd"] { move(total + name) { $0.y = rule + 9 } }
        return rule + 9
    }

    private static func names(_ prefix: String, _ lines: [ModLine]) -> [String] { lines.indices.map { "\(prefix)\($0 + 1)" } }

    private func move(_ name: String, _ change: (inout Rectangle) -> Void) {
        guard var place = view.bounds(named: name, at: .zero) else { return }
        change(&place)
        view.setBounds(place, named: name)
    }

    // A mod's name can be too long for its line.
    private func nameServices() {
        guard !services.isEmpty else { return }
        Interface.whenResized(view, "services") { [weak self] _ in self?.nameServices() }
        for (name, service) in services { label(name, service.name) }
    }

    private func label(_ line: String, _ text: String) {
        let room = view.bounds(named: line + "Label", at: .zero)?.width ?? 0
        view.setText(Interface.shortened(text, size: Interface.theme.textSizes.body, to: room, theme: Interface.theme), named: line + "Label")
    }

    /// Something of a mod's in the budget: what it's called, and its money so far and by the year's end.
    struct ModLine: Equatable {
        /// How many the document has on each page.
        static let most = 4

        var name: String
        var soFar: Int
        var yearEnd: Int

        /// A line for each that earned or cost something, and the last for the rest when there are too many.
        static func all(in outlook: BudgetOutlook, _ money: KeyPath<BudgetYear.ModPay, Int>, most: Int = most) -> [ModLine] {
            // By the year's end there's all there is so far, in the same order.
            let lines = outlook.yearEnd.mods.map { line in
                ModLine(
                    name: line.name, soFar: outlook.soFar.mods.first { $0.line == line.line }?[keyPath: money] ?? 0, yearEnd: line[keyPath: money])
            }.filter { $0.yearEnd != 0 }
            guard lines.count > most else { return lines }
            let rest = lines[(most - 1)...]
            return lines.prefix(most - 1) + [ModLine(
                name: gameText.string(BudgetText.moreFromMods), soFar: rest.reduce(0) { $0 + $1.soFar }, yearEnd: rest.reduce(0) { $0 + $1.yearEnd })]
        }
    }

    // A script can start or end something while the window is open in a region, whose clock goes on.
    private func showMods(_ outlook: BudgetOutlook) {
        modLines = (ModLine.all(in: outlook, \.income), ModLine.all(in: outlook, \.cost, most: min(ModLine.most, Self.mostExpenses - Self.ownExpenses - services.count)))
        if laidOut?.earns != modLines.earns.count || laidOut?.costs != modLines.costs.count {
            layOut()
            laidOut = (modLines.earns.count, modLines.costs.count)
        }
        for (prefix, lines) in [("modEarns", modLines.earns), ("modCosts", modLines.costs)] {
            for (name, line) in zip(Self.names(prefix, lines), lines) {
                label(name, line.name)
                show(name, line.soFar, line.yearEnd)
            }
        }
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
        guard let card = Self.cards.firstIndex(where: { name == $0 + "Act" || name == $0 + "PayOff" }),
            city.definitions.economy.lenders.indices.contains(card)
        else { return }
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
        var moved = levels ?? city.budget.levels
        if let level = Tab.allCases.flatMap(\.sliders).first(where: { $0.name == slider })?.level {
            moved[keyPath: level] = Int(value)
        } else if let service = services.first(where: { $0.name == slider })?.service {
            moved[publicService: service.id] = Int(value)
        } else {
            return
        }
        levels = moved
        show()
    }

    private func set(_ slider: String, to value: Float) {
        move(slider, to: value)
        guard let chosen = levels, chosen != city.budget.levels else {
            levels = nil
            return
        }
        let command: CityCommand = if slider == "taxes" {
            .setTaxRate(chosen.taxRate)
        } else if let service = services.first(where: { $0.name == slider })?.service {
            .setPublicServiceFunding(service.id, chosen[publicService: service.id])
        } else {
            .setFunding(roads: chosen.roads, fire: chosen.fire, police: chosen.police)
        }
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
            for (name, level) in tab.sliders { showSlider(name, at: levels[keyPath: level]) }
        }
        for (name, service) in services {
            show(name, outlook.soFar.paid(toPublicService: service.id), outlook.yearEnd.paid(toPublicService: service.id))
            showSlider(name, at: levels[publicService: service.id])
        }
        showMods(outlook)
        showLoans()

        let contracts = city.neighbours.contractMoney()
        if let grant { label("grant", gameText.string(BudgetText.grant, DemandWindow.signed(grant.rating))) }
        for name in ["incomeContracts", "expensesContracts"] {
            view.setText(gameText.string(BudgetText.contracts, Figures.money(contracts.income), Figures.money(contracts.cost)), named: name)
            view.setHidden(contracts == (0, 0), named: name)
        }

        for (name, soFar, yearEnd) in [
            ("income", outlook.soFar.income, outlook.yearEnd.income), ("expenses", outlook.soFar.expenses, outlook.yearEnd.expenses),
        ] {
            view.setText(Figures.money(soFar), named: name + "SoFar")
            view.setText(Figures.money(yearEnd), named: name + "YearEnd")
        }
        view.show(Figures.money(city.treasury.funds), named: "funds", warning: city.treasury.funds < 0)
        view.showChange(outlook.yearEnd.cashFlow, named: "thisYear")
        view.showChange(city.budget.lastYear?.cashFlow, named: "lastYear", otherwise: gameText.string(BudgetText.noYearYet))
    }

    private func showSlider(_ name: String, at percent: Int) {
        view.setValue(Float(percent), named: name)
        view.setText(gameText.string(BudgetText.percent, percent), named: name + "Percent")
        view.setHidden(!orders.canBeGiven, named: name)
    }

    private func showLoans() {
        let lenders = city.definitions.economy.lenders
        for (index, card) in Self.cards.enumerated() where lenders.indices.contains(index) {
            let (lender, loan) = (lenders[index], city.budget.loans[lenders[index].id])
            view.setText(lender.name, named: card + "Lender")
            view.setText(loan.map { gameText.string(BudgetText.owed, Figures.money($0.owed)) } ?? Figures.money(lender.amount), named: card + "Amount")
            let rows: [(label: BudgetText, value: String)] = if let loan {
                [(.yearly, Figures.money(loan.payment)), (.left, Self.years(loan.yearsLeft)), (.overdue, Figures.money(loan.overdue))]
            } else {
                [(.payBack, Figures.money(lender.payBack)), (.yearly, Figures.money(lender.payment)), (.lasts, Self.years(lender.years))]
            }
            let isOverdue = (loan?.overdue ?? 0) > 0
            for (row, shown) in zip(Self.rows, rows) {
                // The last row is only there for a loan while something is overdue.
                let isHidden = shown.label == .overdue && !isOverdue
                view.setText(isHidden ? "" : gameText.string(shown.label), named: card + row + "Label")
                view.setText(isHidden || shown.label == .overdue ? "" : shown.value, named: card + row)
            }
            view.setText(isOverdue ? rows[2].value : "", named: card + "ThreeWarning")
            // Borrowing is a card's way on, and paying off isn't, so each has a button of its own look.
            let canAct = loan.map { city.treasury.canAfford($0.owed) } ?? (city.refusal(toBorrowFrom: lender.id) == nil)
            for (button, label, isShown) in [("Act", BudgetText.borrow, loan == nil), ("PayOff", .payOff, loan != nil)] {
                view.setText(gameText.string(label), named: card + button)
                view.setDisabled(!canAct, named: card + button)
                view.setHidden(!isShown || !orders.canBeGiven || !lends, named: card + button)
            }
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

    static func years(_ count: Int) -> String {
        count == 1 ? gameText.string(BudgetText.oneYear) : gameText.string(BudgetText.years, count)
    }

    // A line that comes to nothing by the year's end isn't in bold.
    private func show(_ line: String, _ soFar: Int, _ yearEnd: Int) {
        view.setText(Figures.money(soFar), named: line + "SoFar")
        for (name, isShown) in [("YearEnd", yearEnd != 0), ("YearEndNone", yearEnd == 0)] {
            view.setText(Figures.money(yearEnd), named: line + name)
            view.setHidden(!isShown, named: line + name)
        }
    }

    /// Draws the window, with a line over the page's total.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        for tab in [Tab.income, .expenses] where view.isSelected(named: tab.rawValue + "Tab") {
            view.fill(tab.rawValue + "Rule", with: Interface.theme.border, in: window)
        }
    }

    /// Why a settled year opens the budget by itself, or nil when it doesn't need to: the money ran
    /// out and funding was cut, a loan went unpaid, or the city spent more than it made.
    static func reason(for year: BudgetYear) -> String? {
        switch year.trouble {
        case .cut: gameText.string(BudgetText.moneyRanOut)
        case .loanMissed: gameText.string(BudgetText.loanMissed, Figures.money(year.loanMissed))
        case .overspent: gameText.string(BudgetText.upkeepOverTaxes, Figures.money(year.expenses), Figures.money(year.income))
        case nil: nil
        }
    }
}

extension BudgetYear {
    fileprivate func paid(toPublicService id: String) -> Int { publicServices.first { $0.service == id }?.funded ?? 0 }
}
