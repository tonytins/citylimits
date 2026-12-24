import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// The city panel, a modal window that pauses the city: its title is the city's name, edited in
/// place, and its tabs show the city (with the challenge it's played as, if any) and its
/// ordinances.
@MainActor
final class CityPanelWindow {
    enum Tab: String, CaseIterable {
        case city = "cityTab"
        case ordinances = "ordinancesTab"
    }

    private static let narrowWidth: Float = 420
    private static let wideWidth: Float = 720
    private static let cityHeight: Float = 226
    private static let challengeHeight: Float = 380
    // The Edit Scenario button's row, under a draft's goals.
    private static let editRow: Float = 36
    private static let ordinanceRow: Float = 26
    // More than this and the list scrolls, rather than the window outgrowing the screen.
    private static let shownOrdinances = 10
    // A mod's description of an ordinance, under the note, a control to a line.
    private static let aboutControls = ["ordinanceAbout0", "ordinanceAbout1"]
    private static let aboutRow: Float = 14
    // The bar beside a list that scrolls.
    private static let scrollBar: Float = 6
    private static let noteSeconds = 2.0
    private static let mostEvents = 5

    private static let cityControls = [
        "renameNote", "renamed", "date", "mayor", "nameMayor", "population", "breakdown", "demandLabel", "residential", "commercial", "industrial",
        "funds", "fundsWarning", "thisYear", "thisYearWarning", "lastYear", "lastYearWarning", "seed", "copySeed",
    ]
    private static let challengeControls = [
        "challengeLabel", "challengeName", "ends", "state", "stateWarning", "stateWon", "eventsLabel", "events",
        "goalsLabel", "goals", "goalStates",
    ]

    let frame: WindowFrame
    private let view = Interface.view("citypanel", fallbackSize: Vector2(x: narrowWidth, y: cityHeight))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var tab = Tab.city
    private var renamedAt = -Double.infinity
    private var copiedAt = -Double.infinity

    /// The scenario being edited, as a challenge not yet begun, which the City tab shows while
    /// the city plays none; nil outside the editor, or while a test plays the real one.
    var draft: Challenge?
    /// Asked to open the scenario's details. The Edit Scenario button shows only with a draft.
    var onEditScenario: (() -> Void)?

    /// The name the city's player goes by, in a region.
    var mayor: String?
    /// Asked to name the mayor of a city outside a region. Without it, the mayor's name is only shown.
    var onNameMayor: (() -> Void)?

    private var challenge: Challenge? { city.challenge ?? draft }
    private var isDraft: Bool { city.challenge == nil && draft != nil }

    init(orders: CityOrders) {
        self.orders = orders
        frame = Interface.frame(view)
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
            } else if name == "nameMayor" {
                onNameMayor?()
            } else if name == "editScenario" {
                onEditScenario?()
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
        view.setHidden(chosen != .ordinances, named: "ordinances")
        view.setHidden(chosen != .ordinances, named: "ordinanceNote")
        for name in Self.aboutControls { view.setHidden(chosen != .ordinances, named: name) }

        switch chosen {
        case .city:
            view.setWindowSize(Vector2(
                x: hasChallenge ? Self.wideWidth : Self.narrowWidth,
                y: (hasChallenge ? Self.challengeHeight : Self.cityHeight) + (isDraft && onEditScenario != nil ? Self.editRow : 0)))
        case .ordinances:
            // The rows run as far as the city's ordinances go, mods' included, up to a screenful, with the note under them.
            let rows = Float(min(city.ordinances.all.count, Self.shownOrdinances)) * Self.ordinanceRow
            view.setBounds(Rectangle(x: 12, y: 8, width: Self.narrowWidth - 24, height: rows), named: "ordinances")
            view.setBounds(Rectangle(x: 12, y: 8 + rows + 8, width: Self.narrowWidth - 24, height: 12), named: "ordinanceNote")
            for (index, name) in Self.aboutControls.enumerated() {
                view.setBounds(Rectangle(x: 12, y: 8 + rows + 8 + Float(index + 1) * Self.aboutRow, width: Self.narrowWidth - 24, height: 12), named: name)
            }
            // The base game's say what they do by their effects alone.
            let about = city.ordinances.all.contains { $0.description != nil } ? Float(Self.aboutControls.count) * Self.aboutRow : 0
            view.setWindowSize(Vector2(x: Self.narrowWidth, y: 8 + rows + 30 + about))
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
        let namesMayor = onNameMayor != nil && orders.canBeGiven
        view.setHidden(namesMayor, named: "mayor")
        view.setHidden(!namesMayor, named: "nameMayor")
        view.setText(mayor.map { RegionRole.mayor.line(.mayor, $0) } ?? "", named: "mayor")
        if namesMayor {
            let size = Interface.theme.textSizes.tooltip
            view.setText(Interface.shortened(MayorTitle.of(city.mayor), size: size, to: 180, theme: Interface.boldTheme), named: "nameMayor")
        }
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

    // The first ordinance in view, when there are more than fit.
    private var firstOrdinance = 0

    private var lastFirstOrdinance: Int { max(0, city.ordinances.all.count - Self.shownOrdinances) }

    private func ordinanceRow(at point: Vector2) -> Int? {
        guard let region = regionBounds() else { return nil }
        guard CheckCollisionPointRec(point, region) else { return nil }
        let row = firstOrdinance + Int((point.y - region.y) / Self.ordinanceRow)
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
        firstOrdinance = min(firstOrdinance, lastFirstOrdinance)
        if isFront, tab == .ordinances, let region = regionBounds(), CheckCollisionPointRec(GetMousePosition(), region) {
            let wheel = GetMouseWheelMove()
            if wheel != 0 { firstOrdinance = max(0, min(lastFirstOrdinance, firstOrdinance - Int(wheel.rounded(wheel > 0 ? .up : .down)))) }
        }
        guard orders.canBeGiven, isFront, tab == .ordinances, IsMouseButtonPressed(.left), let row = ordinanceRow(at: GetMousePosition()) else { return }
        let ordinance = city.ordinances.all[row]
        orders.give(.setOrdinance(ordinance.id, enacted: !city.ordinances.isEnacted(ordinance.id)))
    }

    private func showOrdinanceNote() {
        let row = ordinanceRow(at: GetMousePosition())
        showAbout(row.flatMap { city.ordinances.all[$0].description })
        if let row {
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

    // Wrapped when it changes, not each frame.
    private var shownAbout: String?

    private func showAbout(_ text: String?) {
        guard text != shownAbout else { return }
        shownAbout = text
        let lines = text.map { Interface.theme.wrappedLines(for: $0, size: 12, maximumWidth: Int(Self.narrowWidth) - 24) } ?? []
        for (index, name) in Self.aboutControls.enumerated() { view.setText(index < lines.count ? lines[index] : "", named: name) }
    }

    /// What an ordinance does, in the units its definition uses.
    static func effects(of ordinance: OrdinanceSpec) -> String { list(ordinance.effects, of: ordinance.name) }

    /// Effects in a line, after the name of what has them.
    static func list(_ effects: [OrdinanceEffect: Int], of name: String) -> String {
        guard !effects.isEmpty else { return gameText.string(CityPanelText.noEffects, name) }
        let order: [OrdinanceEffect] = [
            .residentialDemand, .commercialDemand, .industrialDemand, .crime, .industrialPollution, .fires, .powerCapacity, .traffic,
        ]
        let parts = order.compactMap { effect in effects[effect].map { (effect, $0) } }.map { effect, amount in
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
        return gameText.string(CityPanelText.effects, name, parts.joined(separator: ", "))
    }

    /// Draws the window and its ordinance rows, which the document leaves to the game.
    func draw(in bounds: Rectangle) {
        frameBounds = bounds
        frame.draw(in: bounds)
        guard tab == .ordinances, let region = regionBounds() else { return }
        let hovered = ordinanceRow(at: GetMousePosition())
        let theme = Interface.theme
        let all = city.ordinances.all
        let scrolls = all.count > Self.shownOrdinances
        let width = scrolls ? region.width - Self.scrollBar - 4 : region.width
        let shown = firstOrdinance..<min(all.count, firstOrdinance + Self.shownOrdinances)
        for index in shown {
            let ordinance = all[index]
            let row = Rectangle(x: region.x, y: region.y + Float(index - firstOrdinance) * Self.ordinanceRow, width: width, height: Self.ordinanceRow - 4)
            let enacted = city.ordinances.isEnacted(ordinance.id)
            theme.fillRectangle(row, enacted ? theme.accent : theme.inputBackground)
            theme.outlineRectangle(row, enacted ? theme.accent : index == hovered ? theme.secondaryText : theme.border)
            let textY = Int(row.y + (row.height - 14) / 2)
            theme.drawText(ordinance.name, x: Int(row.x) + 8, y: textY, size: 14, color: enacted ? Palette.onAccent : theme.text)
            let money = gameText.string(CityPanelText.moneyPerThousand, Self.signedMoney(ordinance.money))
            theme.drawText(money, x: Int(row.x + row.width) - 8 - theme.textWidth(of: money, size: 12), y: textY + 2, size: 12, color: enacted ? Palette.onAccent : theme.secondaryText)
        }
        guard scrolls else { return }
        let track = Rectangle(x: region.x + region.width - Self.scrollBar, y: region.y, width: Self.scrollBar, height: region.height - 4)
        let thumbHeight = track.height * Float(Self.shownOrdinances) / Float(all.count)
        let thumbY = track.y + (track.height - thumbHeight) * Float(firstOrdinance) / Float(lastFirstOrdinance)
        theme.fillRectangle(track, theme.inputBackground)
        theme.fillRectangle(Rectangle(x: track.x, y: thumbY, width: track.width, height: thumbHeight), theme.secondaryText)
    }
}
