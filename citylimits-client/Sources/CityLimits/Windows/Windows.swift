import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

extension UIView {
    /// Where its window starts to sit in the middle of the screen.
    var middleOfScreen: Vector2 {
        Vector2(x: (Float(GetScreenWidth()) - windowSize.x) / 2, y: (Float(GetScreenHeight()) - windowSize.y) / 2)
    }

    /// Shows `text` in the control called `name`, or in its red twin, `name` + "Warning", hiding
    /// the other, since a document's colours are fixed by its styles.
    func show(_ text: String, named name: String, warning: Bool) {
        let shown = warning ? name + "Warning" : name
        setText(text, named: shown)
        setHidden(warning, named: name)
        setHidden(!warning, named: name + "Warning")
    }

    /// What's in a field, without the spaces around it.
    func trimmed(_ name: String) -> String { (text(named: name) ?? "").trimmingCharacters(in: .whitespaces) }

    /// Wraps `text` to the width of the control called `name`, at the size its style gives,
    /// keeping its own line breaks.
    func setWrapped(_ text: String, named name: String, fontSize: Int? = nil) {
        let width = Int(bounds(named: name, at: .zero)?.width ?? 300)
        let size = fontSize ?? theme.textSizes.body
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).flatMap { line in
            line.isEmpty ? [""] : theme.wrappedLines(for: String(line), size: size, maximumWidth: width)
        }
        setText(lines.joined(separator: "\n"), named: name)
    }
}

/// Closes or minimizes a window that asks, as most of the game's windows want.
@MainActor
func closeOrMinimize(_ event: WindowFrame.Event, _ frame: WindowFrame, in windows: WindowManager) {
    switch event {
    case .closeRequested: windows.close(frame)
    case .minimizeRequested: windows.minimize(frame)
    default: break
    }
}

extension UIView {
    /// Makes the window as high as what it shows, over the margin every window has.
    func fitHeight() { setWindowSize(Vector2(x: windowSize.x, y: fittingHeight(margin: 12))) }

    /// Draws an edge around a picture, in a window drawn at `window`.
    func outline(_ picture: String, in window: Rectangle) {
        let content = WindowFrame.content(in: window)
        guard let place = bounds(named: picture, at: Vector2(x: content.x, y: content.y)) else { return }
        DrawRectangleLinesEx(place, 1, Interface.theme.border)
    }
}

/// A yes-or-no question in a modal window that dims what's behind it. One window serves every
/// question: whoever asks passes the answers' labels and what to do with the answer.
@MainActor
final class ConfirmWindow {
    let frame: WindowFrame
    private let view = Interface.view("confirm", fallbackSize: Vector2(x: 380, y: 132))
    private var answer: ((Bool) -> Void)?

    init() {
        frame = WindowFrame(view: view)
        // A question needs an answer, so the window closes only through one of its buttons.
        frame.showsCloseButton = false
    }

    func ask(
        _ title: String, _ question: String, yes: String, no: String,
        in windows: WindowManager, then answer: @escaping (Bool) -> Void
    ) {
        frame.title = title
        view.setWrapped(question, named: "message")
        view.setText(yes, named: "yes")
        view.setText(no, named: "no")
        self.answer = answer
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "yes")): finish(true, in: windows)
            case .view(.pressed(control: "no")): finish(false, in: windows)
            default: break
            }
        }
    }

    private func finish(_ isYes: Bool, in windows: WindowManager) {
        windows.close(frame)
        let answer = self.answer
        self.answer = nil
        answer?(isYes)
    }
}

/// Something the player reads before going on, in a modal window that dims what's behind it.
@MainActor
final class NoticeWindow {
    let frame: WindowFrame
    private let view = Interface.view("notice", fallbackSize: Vector2(x: 380, y: 200))

    init() {
        frame = WindowFrame(view: view)
    }

    func show(_ title: String, _ message: String, in windows: WindowManager) {
        frame.title = title
        view.setWrapped(message, named: "message")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "ok")), .closeRequested: windows.close(frame)
            default: break
            }
        }
    }
}

/// The budget, in a modal window that pauses the city: a page for income and one for expenses,
/// with the totals under both. It opens by itself when a year needs attention, saying why.
@MainActor
final class BudgetWindow {
    private enum Page: String, CaseIterable {
        case income
        case expenses

        var lines: [(name: String, money: KeyPath<BudgetYear, Int>)] {
            switch self {
            case .income: [("taxes", \.taxIncome), ("ordinancesEarn", \.ordinanceIncome), ("dealsEarn", \.dealIncome)]
            case .expenses:
                [
                    ("roads", \.roadFunded), ("fire", \.fireFunded), ("police", \.policeFunded), ("power", \.powerCost), ("venues", \.venueCost),
                    ("ordinancesCost", \.ordinanceCost), ("dealsCost", \.dealCost),
                ]
            }
        }

        var sliders: [(name: String, level: WritableKeyPath<BudgetLevels, Int>)] {
            switch self {
            case .income: [("taxes", \.taxRate)]
            case .expenses: [("roads", \.roads), ("fire", \.fire), ("police", \.police)]
            }
        }
    }

    let frame: WindowFrame
    private let view = Interface.view("budget", fallbackSize: Vector2(x: 540, y: 452))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var page = Page.income
    private var reason = ""
    // What the sliders show while one is dragged, and until the city has what it was let go at.
    private var levels: BudgetLevels?

    init(orders: CityOrders) {
        self.orders = orders
        frame = WindowFrame(view: view, title: gameText.string(BudgetText.title))
    }

    /// Opens the budget, with the reason it opened by itself, if it did.
    func open(reason: String? = nil, in windows: WindowManager) {
        self.reason = reason ?? ""
        levels = nil
        view.clearFocus()
        show()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "continue")), .closeRequested: windows.close(frame)
            case .view(.pressed(control: let name)):
                guard let page = Page(rawValue: name) else { return }
                self.page = page
                show()
            case .view(.changed(control: let name, value: let value)): move(name, to: value)
            case .view(.committed(control: let name, value: let value)): set(name, to: value)
            default: break
            }
        }
    }

    // The figures follow a slider as it moves, and the city is only told once it's let go.
    private func move(_ slider: String, to value: Float) {
        guard let level = Page.allCases.flatMap(\.sliders).first(where: { $0.name == slider })?.level else { return }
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

        for each in Page.allCases {
            let isHidden = each != page
            view.setSelected(!isHidden, named: each.rawValue)
            for (name, money) in each.lines {
                show(name, outlook.soFar[keyPath: money], outlook.yearEnd[keyPath: money])
                for part in ["Label", "SoFar", "YearEnd"] { view.setHidden(isHidden, named: name + part) }
            }
            for (name, level) in each.sliders {
                view.setValue(Float(levels[keyPath: level]), named: name)
                view.setText(gameText.string(BudgetText.percent, levels[keyPath: level]), named: name + "Percent")
                view.setHidden(isHidden || !orders.canBeGiven, named: name)
                view.setHidden(isHidden, named: name + "Percent")
            }
        }

        let contracts = city.neighbours.contractMoney()
        view.setText(gameText.string(BudgetText.contracts, Figures.money(contracts.income), Figures.money(contracts.cost)), named: "contracts")
        view.setHidden(contracts == (0, 0), named: "contracts")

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

    private func show(_ line: String, _ soFar: Int, _ yearEnd: Int) {
        view.setText(Figures.money(soFar), named: line + "SoFar")
        view.setText(Figures.money(yearEnd), named: line + "YearEnd")
    }

    private func showSigned(_ line: String, _ soFar: Int, _ yearEnd: Int) {
        view.show(Figures.money(soFar), named: line + "SoFar", warning: soFar < 0)
        view.show(Figures.money(yearEnd), named: line + "YearEnd", warning: yearEnd < 0)
    }

    /// Why a settled year opens the budget by itself, or nil when it doesn't need to: upkeep came
    /// to more than the taxes, or the money ran out and funding was cut.
    static func reason(for year: BudgetYear) -> String? {
        guard year.needsAttention else { return nil }
        return year.cut
            ? gameText.string(BudgetText.moneyRanOut)
            : gameText.string(BudgetText.upkeepOverTaxes, Figures.money(year.expenses), Figures.money(year.taxIncome))
    }
}

/// Demand over time, in a window that stays open beside the map and minimizes.
@MainActor
final class DemandWindow {
    let frame: WindowFrame
    private let view = Interface.view("demand", fallbackSize: Vector2(x: 420, y: 300))
    private let city: CitySimulation

    init(city: CitySimulation) {
        self.city = city
        frame = WindowFrame(view: view, title: gameText.string(DemandText.title))
        frame.showsMinimizeButton = true
    }

    func open(in windows: WindowManager) {
        windows.open(frame) { [unowned self, unowned windows] event in closeOrMinimize(event, frame, in: windows) }
    }

    /// Shows the demand as it stands, and draws the chart into the document's region.
    func show() {
        let demand = city.demand, census = city.census
        view.setText(Self.span(demand.historyCount), named: "span")
        view.setText(gameText.string(SharedText.residentialDemand, Self.signed(demand.residential)), named: "residential")
        view.setText(gameText.string(SharedText.commercialDemand, Self.signed(demand.commercial)), named: "commercial")
        view.setText(gameText.string(SharedText.industrialDemand, Self.signed(demand.industrial)), named: "industrial")
        view.setText(
            gameText.string(
                DemandText.pulls, Self.signed(demand.residentialPull), Self.signed(demand.commercialPull),
                Self.signed(demand.industrialPull)),
            named: "pulls")
        view.setText(gameText.string(DemandText.taxes, city.budget.taxRate, Self.signed(demand.taxPushApplied)), named: "taxes")
        view.setText(
            gameText.string(DemandText.ratios, Self.twoPlaces(demand.jobsPerResident), Self.twoPlaces(demand.workersPerJob)),
            named: "ratios")
        let caps = city.facilities.caps
        view.show(Self.heldBack(caps), named: "heldBack", warning: !caps.isEmpty)
        view.setText(gameText.string(SharedText.population, Figures.count(census.cityPopulation)), named: "population")
        view.setText(Figures.breakdown(census), named: "breakdown")
    }

    /// Draws the chart into its region, over the window drawn in `window`. Hudini's frames draw
    /// their views with no way into a region, so the session calls this right after the frame.
    func drawChart(window: Rectangle) {
        let content = WindowFrame.content(in: window)
        guard let chart = view.bounds(named: "chart", at: Vector2(x: content.x, y: content.y)) else { return }
        let demand = city.demand
        Interface.theme.fillRectangle(chart, Interface.theme.inputBackground)
        let middle = chart.y + chart.height / 2
        DrawLineV(Vector2(x: chart.x, y: middle), Vector2(x: chart.x + chart.width, y: middle), Interface.theme.border)
        let count = demand.historyCount
        guard count >= 2 else {
            let waiting = gameText.string(DemandText.chartWaiting)
            Interface.theme.drawText(waiting, x: Int(chart.x + (chart.width - Float(Interface.theme.textWidth(of: waiting, size: 12))) / 2), y: Int(middle) - 14, size: 12, color: Interface.theme.secondaryText)
            return
        }
        // Three plain lines, oldest on the left, each against its own limit, so the middle is no
        // demand either way.
        let lines: [([Int], Int, Color)] = [
            (demand.residentialHistory, CityDemand.residentialLimit, Palette.residentialDemand),
            (demand.commercialHistory, CityDemand.businessLimit, Palette.commercialDemand),
            (demand.industrialHistory, CityDemand.businessLimit, Palette.industrialDemand),
        ]
        let step = chart.width / Float(count - 1)
        for (history, limit, color) in lines {
            func point(_ ago: Int) -> Vector2 {
                let share = Float(min(max(history[ago], -limit), limit)) / Float(limit)
                return Vector2(x: chart.x + Float(count - 1 - ago) * step, y: middle - share * (chart.height / 2 - 2))
            }
            var previous = point(count - 1)
            for ago in stride(from: count - 2, through: 0, by: -1) {
                let next = point(ago)
                DrawLineEx(previous, next, 2, color)
                previous = next
            }
        }
        Interface.theme.outlineRectangle(chart, Interface.theme.border)
    }

    private static func span(_ updates: Int) -> String {
        let months = max(updates - 1, 0) / 2
        switch months {
        case ..<1: return gameText.string(DemandText.underAMonth)
        case 1: return gameText.string(DemandText.lastMonth)
        case ..<24: return gameText.string(DemandText.lastMonths, months)
        default: return gameText.string(DemandText.lastYears, months / 12)
        }
    }

    private static func heldBack(_ caps: DemandCaps) -> String {
        guard !caps.isEmpty else { return gameText.string(DemandText.nothingHeld) }
        var wants: [String] = []
        if caps.contains(.residential) { wants.append(gameText.string(DemandText.wantsStadium)) }
        if caps.contains(.commercial) { wants.append(gameText.string(DemandText.wantsAirport)) }
        if caps.contains(.industrial) { wants.append(gameText.string(DemandText.wantsSeaport)) }
        return gameText.string(DemandText.heldAtZero, wants.joined(separator: ", "))
    }

    static func signed(_ value: Int) -> String { value > 0 ? "+\(Figures.count(value))" : Figures.count(value) }

    private static func twoPlaces(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        let fraction = abs(hundredths % 100)
        return "\(hundredths / 100).\(fraction < 10 ? "0" : "")\(fraction)"
    }
}

/// What each key and press does, and how a scenario is made, in a window that stays open beside
/// the map and minimizes.
@MainActor
final class HelpWindow {
    let frame: WindowFrame
    private let view = Interface.view("help", fallbackSize: Vector2(x: 520, y: 500))
    private let keyControls: [String]

    init() {
        frame = WindowFrame(view: view, title: gameText.string(HelpText.title))
        frame.showsMinimizeButton = true
        let view = self.view
        keyControls = (0..<64).flatMap { ["row\($0)", "key\($0)", "action\($0)"] }.filter { view.bounds(named: $0, at: .zero) != nil }
        show("keysTab")
    }

    private func show(_ tab: String) {
        for name in ["keysTab", "cityTab", "editingTab"] { view.setSelected(tab == name, named: name) }
        for name in keyControls { view.setHidden(tab != "keysTab", named: name) }
        view.setHidden(tab != "cityTab", named: "city")
        view.setHidden(tab != "editingTab", named: "editing")
    }

    /// Opens help, or closes it when it's already open.
    func toggle(in windows: WindowManager) {
        if windows.isOpen(frame), !windows.isMinimized(frame) {
            windows.close(frame)
            return
        }
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let tab)) = event {
                show(tab)
            } else {
                closeOrMinimize(event, frame, in: windows)
            }
        }
    }
}
