import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The city panel, a modal window that pauses the city: its title is the city's name, edited in
/// place, and its tabs show the city (with the challenge it's played as, if any), its ordinances,
/// and its neighbours. What it can't do itself, such as asking before a deal is broken or showing
/// an offer, it asks the session for through `onBreakDeal` and `onShowOffer`.
@MainActor
final class CityPanelWindow {
    enum Tab: String, CaseIterable {
        case city = "cityTab"
        case ordinances = "ordinancesTab"
        case neighbours = "neighboursTab"
    }

    private static let narrowWidth: Float = 420
    private static let wideWidth: Float = 720
    // With room for a city's name and its mayor's on one line.
    private static let nextDoorWidth: Float = 600
    private static let cityHeight: Float = 226
    private static let challengeHeight: Float = 380
    // The Edit scenario button's row, under a draft's goals.
    private static let editRow: Float = 36
    private static let neighboursHeight: Float = 226
    private static let ordinanceRow: Float = 26
    private static let noteSeconds = 2.0
    private static let mostEvents = 5

    private static let cityControls = [
        "renameNote", "renamed", "date", "mayor", "population", "breakdown", "demandLabel", "residential", "commercial", "industrial",
        "funds", "fundsWarning", "thisYear", "thisYearWarning", "lastYear", "lastYearWarning", "seed", "copySeed",
    ]
    private static let challengeControls = [
        "challengeLabel", "challengeName", "ends", "state", "stateWarning", "stateWon", "eventsLabel", "events",
        "goalsLabel", "goals", "goalStates",
    ]
    private static let neighbourControls = Side.allCases.flatMap { ["neighbour\($0.rawValue)", "links\($0.rawValue)", "deal\($0.rawValue)", "break\($0.rawValue)", "send\($0.rawValue)"] } + ["offer"]

    let frame: WindowFrame
    private let view = Interface.view("citypanel", fallbackSize: Vector2(x: narrowWidth, y: cityHeight))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var tab = Tab.city
    private var renamedAt = -Double.infinity
    private var copiedAt = -Double.infinity
    // The sides that had a real city when the neighbours were laid out.
    private var laidFor: Set<Side> = []

    /// Asked to break the deal with a side, which the session confirms first.
    var onBreakDeal: ((Side) -> Void)?
    /// Asked to send money to the real city on a side.
    var onSendMoney: ((Side) -> Void)?
    /// Asked to show the offer standing.
    var onShowOffer: (() -> Void)?
    /// The scenario being edited, as a challenge not yet begun, which the City tab shows while
    /// the city plays none; nil outside the editor, or while a test plays the real one.
    var draft: Challenge?
    /// Asked to open the scenario's details. The Edit scenario button shows only with a draft.
    var onEditScenario: (() -> Void)?

    /// The name the city's player goes by, in a region.
    var mayor: String?
    /// The mayor of a region's city on a side, if it has one.
    var mayorNextDoor: ((Side) -> String?)?
    /// Told when the neighbours are shown, to find out who their mayors are.
    var onNeighbours: (() -> Void)?

    private var challenge: Challenge? { city.challenge ?? draft }
    private var isDraft: Bool { city.challenge == nil && draft != nil }

    init(orders: CityOrders) {
        self.orders = orders
        frame = WindowFrame(view: view)
        frame.allowsTitleEditing = true
        view.setDisabled(!orders.canBeGiven, named: "cityName")
        frame.validateTitle = { name in
            CitySimulation.isValidName(name) ? nil : gameText.string(SharedText.cityNameLength, CitySimulation.maxNameLength)
        }
    }

    /// Whether the player is typing the city's name, so keys shouldn't reach the game.
    var isTyping: Bool { frame.isEditingTitle }

    func open(_ tab: Tab = .city, in windows: WindowManager) {
        frame.cancelEdit()
        view.setText(city.name, named: "cityName")
        renamedAt = -.infinity
        copiedAt = -.infinity
        show(tab)
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            handle(event, in: windows)
        }
    }

    private func handle(_ event: WindowFrame.Event, in windows: WindowManager) {
        switch event {
        case .closeRequested:
            windows.close(frame)
        case .view(.submitted(control: "cityName", let name)):
            orders.give(.rename(name)) { [weak self] result in
                guard let self else { return }
                if result?.wasTaken == true { renamedAt = GetTime() }
                view.setText(city.name, named: "cityName")
            }
        case .view(.pressed(control: let name)):
            if let picked = Tab(rawValue: name) {
                show(picked)
            } else if name == "copySeed" {
                SetClipboardText(String(city.seed))
                copiedAt = GetTime()
            } else if name == "editScenario" {
                onEditScenario?()
            } else if name == "offer" {
                onShowOffer?()
            } else if name.hasPrefix("break"), let index = Int(name.dropFirst(5)), let side = Side(rawValue: index) {
                onBreakDeal?(side)
            } else if name.hasPrefix("send"), let index = Int(name.dropFirst(4)), let side = Side(rawValue: index) {
                onSendMoney?(side)
            }
        default:
            break
        }
    }

    private func show(_ chosen: Tab) {
        tab = chosen
        for each in Tab.allCases { view.setSelected(each == chosen, named: each.rawValue) }
        let hasChallenge = challenge != nil
        for name in Self.cityControls { view.setHidden(chosen != .city, named: name) }
        for name in Self.challengeControls { view.setHidden(chosen != .city || !hasChallenge, named: name) }
        view.setHidden(chosen != .city || !isDraft || onEditScenario == nil, named: "editScenario")
        for name in Self.neighbourControls { view.setHidden(chosen != .neighbours, named: name) }
        view.setHidden(chosen != .ordinances, named: "ordinances")
        view.setHidden(chosen != .ordinances, named: "ordinanceNote")

        switch chosen {
        case .city:
            view.setWindowSize(Vector2(
                x: hasChallenge ? Self.wideWidth : Self.narrowWidth,
                y: (hasChallenge ? Self.challengeHeight : Self.cityHeight) + (isDraft && onEditScenario != nil ? Self.editRow : 0)))
        case .ordinances:
            // The rows run as far as the city's ordinances go, mods' included, with the note under them.
            let rows = Float(city.ordinances.all.count) * Self.ordinanceRow
            view.setBounds(Rectangle(x: 12, y: 8, width: Self.narrowWidth - 24, height: rows), named: "ordinances")
            view.setBounds(Rectangle(x: 12, y: 8 + rows + 8, width: Self.narrowWidth - 24, height: 12), named: "ordinanceNote")
            view.setWindowSize(Vector2(x: Self.narrowWidth, y: 8 + rows + 30))
        case .neighbours:
            layNeighbours()
            onNeighbours?()
        }
        refresh()
    }

    /// Shows the city as it stands. Call each frame while it's open.
    func refresh() {
        switch tab {
        case .city:
            showCity()
            if let challenge { showChallenge(challenge) }
        case .ordinances:
            showOrdinanceNote()
        case .neighbours:
            showNeighbours()
        }
    }

    // MARK: City

    private func showCity() {
        let now = GetTime()
        let renamed = now - renamedAt < Self.noteSeconds
        view.setHidden(!renamed || tab != .city, named: "renamed")
        view.setHidden(renamed || tab != .city || !orders.canBeGiven, named: "renameNote")
        view.setText(
            gameText.string(frame.isEditingTitle ? CityPanelText.renameKeys : .renameHint),
            named: "renameNote")

        view.setText(Figures.monthAndAge(city), named: "date")
        view.setText(mayor.map { gameText.string(RegionText.mayor, $0) } ?? "", named: "mayor")
        let census = city.census
        view.setText(gameText.string(SharedText.population, Figures.count(census.cityPopulation)), named: "population")
        view.setText(Figures.breakdown(census), named: "breakdown")
        view.setText(gameText.string(SharedText.residentialDemand, DemandWindow.signed(city.demand.residential)), named: "residential")
        view.setText(gameText.string(SharedText.commercialDemand, DemandWindow.signed(city.demand.commercial)), named: "commercial")
        view.setText(gameText.string(SharedText.industrialDemand, DemandWindow.signed(city.demand.industrial)), named: "industrial")

        let funds = city.treasury.funds
        view.show(gameText.string(SharedText.fundsAndTax, Figures.money(funds), city.budget.taxRate), named: "funds", warning: funds < 0)
        let cashFlow = city.estimateBudget().cashFlow
        view.show(gameText.string(CityPanelText.thisYear, Self.signedMoney(cashFlow)), named: "thisYear", warning: cashFlow < 0)
        if let last = city.budget.lastYear {
            view.show(gameText.string(CityPanelText.lastYear, Self.signedMoney(last.cashFlow)), named: "lastYear", warning: last.cashFlow < 0)
        } else {
            view.show(gameText.string(CityPanelText.noYearYet), named: "lastYear", warning: false)
        }

        view.setText(gameText.string(CityPanelText.seed, city.seed), named: "seed")
        view.setText(gameText.string(now - copiedAt < Self.noteSeconds ? CityPanelText.copied : .copySeed), named: "copySeed")
    }

    // The challenge the city is played as: its name, its end, how it stands, the disasters still
    // to come, and its goals, each with what the city measures now.
    private func showChallenge(_ challenge: Challenge) {
        view.setText(gameText.string(isDraft ? CityPanelText.scenarioLabel : .challengeLabel), named: "challengeLabel")
        view.setText(challenge.name, named: "challengeName")
        view.setText(gameText.string(CityPanelText.ends, challenge.ends), named: "ends")
        let state = challenge.won
        view.setText(gameText.string(isDraft ? CityPanelText.beingEdited : .underWay), named: "state")
        view.setText(gameText.string(CityPanelText.lost), named: "stateWarning")
        view.setText(gameText.string(CityPanelText.won), named: "stateWon")
        view.setHidden(state != nil, named: "state")
        view.setHidden(state != false, named: "stateWarning")
        view.setHidden(state != true, named: "stateWon")

        let upcoming = challenge.upcomingEvents
        var events = upcoming.prefix(Self.mostEvents).map { gameText.string(CityPanelText.event, $0.disaster.title, $0.date) }
        if upcoming.count > Self.mostEvents { events.append(gameText.string(CityPanelText.moreEvents, upcoming.count - Self.mostEvents)) }
        view.setText(events.isEmpty ? gameText.string(CityPanelText.noEvents) : events.joined(separator: "\n"), named: "events")

        view.setText(gameText.string(CityPanelText.goalsLabel, challenge.ends), named: "goalsLabel")
        var goals: [String] = [], states: [String] = []
        for goal in challenge.goals {
            let report = ScenarioRunner.judge(goal, in: city)
            let shown = goal.measure == .funds ? Figures.money(report.found) : Figures.count(report.found)
            goals.append(goal.text)
            let verdict: CityPanelText = report.met ? .goalMet : state == nil ? .goalNotYet : .goalMissed
            states.append(gameText.string(verdict, shown))
        }
        view.setText(goals.joined(separator: "\n"), named: "goals")
        view.setText(states.joined(separator: "\n"), named: "goalStates")
    }

    private static func signedMoney(_ amount: Int) -> String { amount > 0 ? "+" + Figures.money(amount) : Figures.money(amount) }

    // MARK: Ordinances

    private func ordinanceRow(at point: Vector2) -> Int? {
        guard let region = regionBounds() else { return nil }
        guard CheckCollisionPointRec(point, region) else { return nil }
        let row = Int((point.y - region.y) / Self.ordinanceRow)
        return city.ordinances.all.indices.contains(row) ? row : nil
    }

    private func regionBounds() -> Rectangle? {
        guard let windows = frameBounds else { return nil }
        let content = WindowFrame.content(in: windows)
        return view.bounds(named: "ordinances", at: Vector2(x: content.x, y: content.y))
    }

    // Where the window was last drawn, for finding its region.
    private var frameBounds: Rectangle?

    /// Toggles the ordinance under a press, on the Ordinances tab. Call while it's the front
    /// window, after the window manager's update.
    func handleOrdinances(isFront: Bool) {
        guard orders.canBeGiven, isFront, tab == .ordinances, IsMouseButtonPressed(.left), let row = ordinanceRow(at: GetMousePosition()) else { return }
        let ordinance = city.ordinances.all[row]
        orders.give(.setOrdinance(ordinance.id, enacted: !city.ordinances.isEnacted(ordinance.id)))
    }

    private func showOrdinanceNote() {
        let pointer = GetMousePosition()
        if let row = ordinanceRow(at: pointer) {
            view.setText(Self.effects(of: city.ordinances.all[row]), named: "ordinanceNote")
            return
        }
        let population = city.census.cityPopulation
        let (income, cost) = city.ordinances.yearlyMoney(population: population)
        view.setText(
            city.ordinances.enacted.isEmpty
                ? gameText.string(orders.canBeGiven ? CityPanelText.ordinanceHint : .ordinancesNone)
                : gameText.string(CityPanelText.ordinanceMoney, Figures.money(income), Figures.money(cost), Figures.count(population)),
            named: "ordinanceNote")
    }

    private static func effects(of ordinance: OrdinanceSpec) -> String {
        guard !ordinance.effects.isEmpty else { return gameText.string(CityPanelText.noEffects, ordinance.name) }
        let order: [OrdinanceEffect] = [
            .residentialDemand, .commercialDemand, .industrialDemand, .crime, .industrialPollution, .fires, .powerCapacity, .traffic,
        ]
        let parts = order.compactMap { effect in ordinance.effects[effect].map { (effect, $0) } }.map { effect, amount in
            let signed = amount > 0 ? "+\(amount)" : "\(amount)"
            return switch effect {
            case .residentialDemand: gameText.string(CityPanelText.residentialEffect, signed)
            case .commercialDemand: gameText.string(CityPanelText.commercialEffect, signed)
            case .industrialDemand: gameText.string(CityPanelText.industrialEffect, signed)
            case .crime: gameText.string(CityPanelText.crimeEffect, signed)
            case .industrialPollution: gameText.string(CityPanelText.pollutionEffect, signed)
            case .fires: gameText.string(CityPanelText.firesEffect, signed)
            case .powerCapacity: gameText.string(CityPanelText.powerEffect, signed)
            case .traffic: gameText.string(CityPanelText.trafficEffect, signed)
            }
        }
        return gameText.string(CityPanelText.effects, ordinance.name, parts.joined(separator: ", "))
    }

    /// Draws the window and its ordinance rows, which the document leaves to the game.
    func draw(in bounds: Rectangle) {
        frameBounds = bounds
        frame.draw(in: bounds)
        guard tab == .ordinances, let region = regionBounds() else { return }
        let hovered = ordinanceRow(at: GetMousePosition())
        let theme = Interface.theme
        for (index, ordinance) in city.ordinances.all.enumerated() {
            let row = Rectangle(x: region.x, y: region.y + Float(index) * Self.ordinanceRow, width: region.width, height: Self.ordinanceRow - 4)
            let enacted = city.ordinances.isEnacted(ordinance.id)
            theme.fillRectangle(row, enacted ? theme.accent : theme.inputBackground)
            theme.outlineRectangle(row, enacted ? theme.accent : index == hovered ? theme.secondaryText : theme.border)
            let textY = Int(row.y + (row.height - 14) / 2)
            theme.drawText(ordinance.name, x: Int(row.x) + 8, y: textY, size: 14, color: enacted ? Palette.onAccent : theme.text)
            let money = gameText.string(CityPanelText.moneyPerThousand, Self.signedMoney(ordinance.money))
            theme.drawText(money, x: Int(row.x + row.width) - 8 - theme.textWidth(of: money, size: 12), y: textY + 2, size: 12, color: enacted ? Palette.onAccent : theme.secondaryText)
        }
    }

    // MARK: Neighbours

    // The document has them at the narrow width, and the rest of each line is the window's.
    private func layNeighbours() {
        laidFor = Set(city.neighbours.nextDoor.keys)
        let width = laidFor.isEmpty ? Self.narrowWidth : Self.nextDoorWidth
        for side in Side.allCases {
            let (index, y) = (side.rawValue, Float(side.rawValue) * 48)
            view.setBounds(Rectangle(x: 12, y: 10 + y, width: width - 24, height: 14), named: "neighbour\(index)")
            // A real city has Send at the end of its line, with Break before it while an old deal runs.
            let send: Float = laidFor.contains(side) ? 64 : 0
            for line in ["links", "deal"] { view.setBounds(Rectangle(x: 12, y: 30 + y, width: width - 90 - send, height: 12), named: "\(line)\(index)") }
            view.setBounds(Rectangle(x: width - 70 - send, y: 24 + y, width: 58, height: 20), named: "break\(index)")
            view.setBounds(Rectangle(x: width - 70, y: 24 + y, width: 58, height: 20), named: "send\(index)")
        }
        view.setBounds(Rectangle(x: 12, y: 200, width: width - 24, height: 18), named: "offer")
        view.setWindowSize(Vector2(x: width, y: Self.neighboursHeight))
    }

    // What runs off the map, and for a real city next door, which of it stops at the border.
    private static func links(_ connections: Connections, joined: Connections?) -> String {
        func list(_ connections: Connections) -> String {
            [(Connections.road, CityPanelText.roadLink), (.rail, .railLink), (.power, .powerLink)]
                .filter { connections.contains($0.0) }.map { gameText.string($0.1) }.joined(separator: ", ")
        }
        let across = connections.intersection(joined ?? connections)
        let short = connections.subtracting(across)
        var parts: [String] = []
        if !across.isEmpty { parts.append(list(across)) }
        if !short.isEmpty { parts.append(gameText.string(CityPanelText.stopsShort, list(short))) }
        let text = parts.isEmpty ? gameText.string(CityPanelText.notConnected) : parts.joined(separator: "; ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func showNeighbours() {
        let neighbours = city.neighbours
        if Set(neighbours.nextDoor.keys) != laidFor { layNeighbours() }
        let population = city.census.cityPopulation
        for side in Side.allCases {
            let index = side.rawValue
            let neighbour = neighbours.neighbour(side)
            let nextDoor = neighbours.nextDoor[side]
            let (name, people) = nextDoor.map { ($0.name, $0.people) } ?? (neighbour.name, neighbour.population(beside: population))
            let mayor = nextDoor == nil ? nil : mayorNextDoor?(side)
            view.setText(
                mayor.map { gameText.string(CityPanelText.neighbourWithMayor, name, side.title, Figures.count(people), $0) }
                    ?? gameText.string(CityPanelText.neighbour, name, side.title, Figures.count(people)),
                named: "neighbour\(index)")
            let connections = neighbours.connections(to: side)
            let links = Self.links(connections, joined: nextDoor?.joined)
            let deal = neighbours.deal(with: side)
            if let deal {
                let ends = CityCalendar.date(at: deal.endStep / CityCalendar.stepsPerCount)
                // A deal from before a real city came is still with the one that made it.
                let about = nextDoor == nil ? links : neighbour.name
                let terms = deal.kind == .cityBuys
                    ? gameText.string(CityPanelText.sellsPower, about, Figures.count(deal.power), Figures.money(deal.money), ends)
                    : gameText.string(CityPanelText.buysPower, about, Figures.count(deal.power), Figures.money(deal.money), ends)
                view.setText(terms, named: "deal\(index)")
            } else {
                let money = nextDoor == nil ? nil : neighbours.money[side]
                view.setText(
                    money.map { gameText.string(CityPanelText.moneyCrossed, links, Figures.money($0.sent), Figures.money($0.received)) } ?? links,
                    named: "links\(index)")
            }
            view.setHidden(deal == nil, named: "deal\(index)")
            view.setHidden(deal != nil, named: "links\(index)")
            view.setHidden(deal == nil || !orders.canBeGiven, named: "break\(index)")
            view.setHidden(nextDoor == nil || !orders.canBeGiven, named: "send\(index)")
        }
        if let offer = neighbours.offer {
            let until = CityCalendar.date(at: offer.expiresStep / CityCalendar.stepsPerCount)
            view.setText(gameText.string(CityPanelText.offer, neighbours.neighbour(offer.side).name, until), named: "offer")
        } else {
            view.setText(gameText.string(CityPanelText.noOffer), named: "offer")
        }
        view.setHidden(!orders.canBeGiven, named: "offer")
        view.setDisabled(neighbours.offer == nil, named: "offer")
    }
}

/// A neighbour's offer of a power deal, in a modal window over whatever opened it.
@MainActor
final class DealWindow {
    let frame: WindowFrame
    private let view = Interface.view("deal", fallbackSize: Vector2(x: 420, y: 200))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }

    init(orders: CityOrders) {
        self.orders = orders
        frame = WindowFrame(view: view)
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
        let until = CityCalendar.date(at: offer.expiresStep / CityCalendar.stepsPerCount)
        frame.title = gameText.string(DealText.title, name)
        view.setWrapped(
            gameText.string(
                DealText.message, name, people, offer.side.title, what, offer.years, name, name, CityNeighbours.grudgeYears, until),
            named: "message")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "accept")):
                orders.give(.acceptOffer)
                windows.close(frame)
            case .view(.pressed(control: "decline")):
                orders.give(.declineOffer)
                windows.close(frame)
            case .closeRequested:
                // Closing leaves the offer standing, to answer later from the city panel.
                windows.close(frame)
            default:
                break
            }
        }
    }
}

/// Sends money to the real city on a side, in a modal window over the city panel.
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
        frame = WindowFrame(view: view)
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
            case .view(.pressed(control: "send")):
                send(to: side, name: other.name, in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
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
        guard let amount = Self.amount(view.text(named: "amount") ?? "") else {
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

    // As it's typed, with the dollar sign and commas the game writes or without.
    private static func amount(_ text: String) -> Int? {
        let digits = text.filter { !"$, ".contains($0) }
        guard !digits.isEmpty, digits.allSatisfy({ ("0"..."9").contains($0) }), let amount = Int(digits), amount > 0 else { return nil }
        return amount
    }
}
