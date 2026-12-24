import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// The city panel, a modal window that pauses the city: its title is the city's name, edited in
/// place, and its tabs show an overview of it, its ordinances, and the goals of the challenge it's
/// played as, if any. It's one size on them all.
@MainActor
final class CityPanelWindow {
    enum Tab: String, CaseIterable {
        case city = "cityTab"
        case ordinances = "ordinancesTab"
        case goals = "goalsTab"
    }

    // The rows for ordinances in `citypanel.uix`, which scroll when a city has more.
    private static let ordinanceRows = 10
    // The room for an ordinance's description, a control to a line.
    private static let aboutControls = ["ordinanceAbout0", "ordinanceAbout1"]
    // The bar beside a list that scrolls.
    private static let scrollBar: Float = 6
    private static let noteSeconds = 2.0
    private static let mostEvents = 20
    // The challenge's disasters, over the editor's button, and without it.
    private static let shortEvents: Float = 44
    private static let longEvents: Float = 80
    private static let zoneMarks = [
        ("residentialMark", Palette.residentialDemand), ("commercialMark", Palette.commercialDemand), ("industrialMark", Palette.industrialDemand),
    ]

    // A row in `citypanel.uix` for each topic residents judge the mayor by.
    private static let topicRows = (0..<RatingTopic.allCases.count).map { "topic\($0)" }
    // The blocks each side of the rating's middle, ten points to a block.
    private static let meterBlocks = 10

    // What the rating was worked out from, so it's only done again when the month or the rating has moved.
    private struct RatedAt: Equatable {
        var date: GameDate
        var rating: MayorRating
    }

    let frame: WindowFrame
    private let view = Interface.view("citypanel", fallbackSize: Vector2(x: 600, y: 300))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private var tab: Tab { Tab.allCases.first { view.isSelected(named: $0.rawValue) } ?? .city }
    private var renamedAt = -Double.infinity
    private var copiedAt = -Double.infinity
    private var opinion: MayorOpinion?
    private var ratedAt: RatedAt?

    /// The scenario being edited, as a challenge not yet begun, which the Goals tab shows while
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
        let drawOthers = view.drawButton
        view.drawButton = { [unowned self] name, bounds, state in drawLevelButton(name, bounds, state) || drawOthers?(name, bounds, state) == true }
        frame.validateTitle = { name in
            CitySimulation.isValidName(name) ? nil : gameText.string(SharedText.cityNameLength, CitySimulation.maxNameLength)
        }
    }

    /// Whether the player is typing the city's name, so keys shouldn't reach the game.
    var isTyping: Bool { frame.isEditingTitle }

    /// Opens the panel on a tab, or on the overview, or on the goals of a scenario being edited.
    func open(_ tab: Tab? = nil, in windows: WindowManager) {
        frame.cancelEdit()
        view.setText(city.name, named: "cityName")
        renamedAt = -.infinity
        copiedAt = -.infinity
        ratedAt = nil
        choosing = nil
        view.clearFocus()
        view.setDisabled(challenge == nil, named: Tab.goals.rawValue)
        view.setHidden(!isDraft || onEditScenario == nil, named: "editScenario")
        if let events = view.bounds(named: "events", at: .zero) {
            let height = view.isHidden(named: "editScenario") ? Self.longEvents : Self.shortEvents
            view.setBounds(Rectangle(x: events.x, y: events.y, width: events.width, height: height), named: "events")
        }
        view.setSelected(true, named: (tab ?? (isDraft ? .goals : .city)).rawValue)
        refresh()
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
            if name == "copySeed" {
                SetClipboardText(String(city.seed))
                copiedAt = GetTime()
            } else if name == "nameMayor" {
                onNameMayor?()
            } else if name == "editScenario" {
                onEditScenario?()
            } else {
                pressLevel(name)
            }
        case .view(.toggled(control: let name, isOn: let isOn)):
            guard let row = Self.ordinanceControls.firstIndex(of: name), let ordinance = ordinance(inRow: row) else { return }
            orders.give(.setOrdinance(ordinance.id, enacted: isOn))
        default:
            break
        }
    }

    /// Shows the city as it stands. Call each frame while it's open.
    func refresh() {
        if tab != .ordinances { choosing = nil }
        switch tab {
        case .city: showCity()
        case .ordinances: showOrdinances()
        case .goals: if let challenge { showChallenge(challenge) }
        }
    }

    // MARK: City

    private func showCity() {
        let now = GetTime()
        let renamed = now - renamedAt < Self.noteSeconds
        view.setHidden(!renamed, named: "renamed")
        view.setHidden(renamed || !orders.canBeGiven, named: "renameNote")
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
            let title = Interface.shortened(MayorTitle.of(city.mayor), size: size, to: 196, theme: Interface.boldTheme)
            if title != view.text(named: "nameMayor"), let link = view.bounds(named: "nameMayor", at: .zero) {
                // A button's words are in its middle, so it's as wide as they are, to begin at the edge.
                let width = Float(Interface.boldTheme.textWidth(of: title, size: size))
                view.setText(title, named: "nameMayor")
                view.setBounds(Rectangle(x: link.x, y: link.y, width: width, height: link.height), named: "nameMayor")
            }
        }
        let census = city.census
        view.setText(gameText.string(CityPanelText.people, Figures.count(census.cityPopulation)), named: "population")
        for (zone, people, demand) in [
            ("residential", census.residentPopulation, city.demand.residential), ("commercial", census.commercialPopulation, city.demand.commercial),
            ("industrial", census.industrialPopulation, city.demand.industrial),
        ] {
            view.setText(Figures.count(people), named: zone + "People")
            view.setText(DemandWindow.signed(demand), named: zone + "Demand")
        }

        let funds = city.treasury.funds
        view.show(Figures.money(funds), named: "funds", warning: funds < 0)
        // The same figure as the budget's.
        view.showChange(city.budgetOutlook().yearEnd.cashFlow, named: "thisYear")
        view.showChange(city.budget.lastYear?.cashFlow, named: "lastYear", otherwise: gameText.string(CityPanelText.noYearYet))

        showRating()

        view.setText(gameText.string(CityPanelText.seed, city.seed), named: "seed")
        view.setText(gameText.string(now - copiedAt < Self.noteSeconds ? CityPanelText.copied : .copySeed), named: "copySeed")
    }

    // What residents think of the mayor, topic by topic.
    private func showRating() {
        let now = RatedAt(date: city.date, rating: city.rating)
        guard now != ratedAt else { return }
        ratedAt = now
        let opinion = city.mayorOpinion()
        self.opinion = opinion
        view.showChange(city.rating.value, named: "rating", as: DemandWindow.signed)
        let trend: CityPanelText = switch opinion.trend {
        case .rising: .ratingRising
        case .steady: .ratingSteady
        case .falling: .ratingFalling
        }
        view.setText(gameText.string(trend), named: "ratingTrend")
        for (row, (topic, _)) in zip(Self.topicRows, opinion.topics) { view.setText(gameText.string(Self.name(of: topic)), named: row) }
    }

    static func name(of topic: RatingTopic) -> CityPanelText {
        switch topic {
        case .crime: .crimeTopic
        case .pollution: .pollutionTopic
        case .traffic: .trafficTopic
        case .taxes: .taxesTopic
        case .jobs: .jobsTopic
        case .power: .powerTopic
        case .services: .servicesTopic
        case .leaving: .leavingTopic
        case .petitions: .petitionsTopic
        case .deals: .dealsTopic
        case .loans: .loansTopic
        }
    }

    // The challenge the city is played as: its name, how it stands, its goals, each with what
    // the city measures now, and the disasters still to come.
    private func showChallenge(_ challenge: Challenge) {
        let room = view.bounds(named: "challengeName", at: .zero)?.width ?? 0
        view.setText(
            Interface.shortened(challenge.name, size: Interface.theme.textSizes.largeTitle, to: room, theme: Interface.boldTheme), named: "challengeName")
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
        show(events.isEmpty ? [gameText.string(CityPanelText.noEvents)] : events, in: "events")

        view.setText(gameText.string(CityPanelText.goalsLabel, challenge.ends), named: "goalsLabel")
        show(
            challenge.goals.map { goal in
                let report = ScenarioRunner.judge(goal, in: city)
                let shown = goal.measure == .funds ? Figures.money(report.found) : Figures.count(report.found)
                let verdict: CityPanelText = report.met ? .goalMet : state == nil ? .goalNotYet : .goalMissed
                return gameText.string(CityPanelText.goal, goal.text, gameText.string(verdict, shown))
            }, in: "goalList")
    }

    // The lists are pick lists, as only those open at their first line, but with nothing to pick.
    private func show(_ lines: [String], in name: String) {
        guard let list = view.list(named: name) else { return }
        if list.items != lines { list.items = lines }
        list.selectedIndex = nil
    }

    // MARK: Ordinances

    private static let ordinanceControls = (0..<ordinanceRows).map { "ordinance\($0)" }

    // The first ordinance in view, when there are more than fit.
    private var firstOrdinance = 0

    private var lastFirstOrdinance: Int { max(0, city.ordinances.all.count - Self.ordinanceRows) }

    private func ordinance(inRow row: Int) -> OrdinanceSpec? {
        let all = city.ordinances.all
        return all.indices.contains(firstOrdinance + row) ? all[firstOrdinance + row] : nil
    }

    private var ordinanceUnderPointer: OrdinanceSpec? {
        guard choosing == nil else { return nil }
        let row = Self.ordinanceControls.firstIndex { name in place(of: name).map { CheckCollisionPointRec(GetMousePosition(), $0) } ?? false }
        return row.flatMap(ordinance(inRow:))
    }

    // Where a control is on the screen, once the window has been drawn.
    private func place(of control: String) -> Rectangle? {
        guard let window = frameBounds else { return nil }
        let content = WindowFrame.content(in: window)
        return view.bounds(named: control, at: Vector2(x: content.x, y: content.y))
    }

    private var frameBounds: Rectangle?

    /// Scrolls the ordinances by the wheel, when there are more than fit. Call once a frame, after
    /// the window manager's update.
    func scrollOrdinances(isFront: Bool) {
        firstOrdinance = min(firstOrdinance, lastFirstOrdinance)
        let wheel = GetMouseWheelMove()
        guard isFront, wheel != 0, tab == .ordinances, choosing == nil, let list = place(of: "ordinanceList"), CheckCollisionPointRec(GetMousePosition(), list) else { return }
        firstOrdinance = max(0, min(lastFirstOrdinance, firstOrdinance - Int(wheel.rounded(wheel > 0 ? .up : .down))))
    }

    private func showOrdinances() {
        for (row, name) in Self.ordinanceControls.enumerated() {
            let ordinance = ordinance(inRow: row)
            view.setHidden(ordinance == nil, named: name)
            view.setText(ordinance?.name ?? "", named: name)
            view.setDisabled(!orders.canBeGiven, named: name)
            // As the city has it, whatever was clicked: an order can be refused, or be on its way.
            view.setSelected(ordinance.map { city.ordinances.isEnacted($0.id) } ?? false, named: name)
            view.show(ordinance.map { Figures.change($0.money) } ?? "", named: name + "Money", warning: (ordinance?.money ?? 0) < 0)

            let picked = ordinance.flatMap { city.ordinances.choices(for: $0.id).first(where: \.isPicked) }
            view.setHidden(picked == nil, named: name + "Level")
            view.setDisabled(!orders.canBeGiven, named: name + "Level")
            view.setText(picked?.name ?? "", named: name + "Level")
            // The checkbox's click reaches as far as its width, so it stops short of a level.
            if let box = view.bounds(named: name, at: .zero) {
                view.setBounds(Rectangle(x: box.x, y: box.y, width: picked == nil ? Self.wideCheckbox : Self.narrowCheckbox, height: box.height), named: name)
            }
        }
        showLevels()

        let pointedAt = ordinanceUnderPointer
        view.setText(pointedAt.map(Self.effects) ?? "", named: "ordinanceNote")
        showAbout(pointedAt?.description)
        let (income, cost) = city.ordinances.yearlyMoney(population: city.census.cityPopulation)
        let hasEnacted = !city.ordinances.enacted.isEmpty
        view.show(gameText.string(CityPanelText.enacted, Figures.change(income - cost)), named: "enacted", warning: income < cost)
        view.setText(gameText.string(CityPanelText.ordinancesNone), named: "enactedNone")
        view.setHidden(pointedAt != nil, named: "perThousand")
        view.setHidden(pointedAt != nil || hasEnacted, named: "enactedNone")
        if pointedAt != nil || !hasEnacted {
            for name in ["enacted", "enactedWarning"] { view.setHidden(true, named: name) }
        }
    }

    // MARK: Levels

    private static let wideCheckbox: Float = 456
    private static let narrowCheckbox: Float = 288
    private static let levelControls = (0..<SpecFormat.maxOrdinanceLevels).map { "level\($0)" }
    private static let levelRow: Float = 38
    private static let levelPadding: Float = 4

    // The ordinance whose levels are open to pick from.
    private var choosing: String?

    /// Closes the levels, and says whether they were open.
    func closeLevels() -> Bool {
        defer { choosing = nil }
        return choosing != nil
    }

    // Opens an ordinance's levels, picks one, or, by the shade beside them, closes them.
    private func pressLevel(_ name: String) {
        if let row = Self.ordinanceControls.firstIndex(where: { $0 + "Level" == name }) {
            choosing = ordinance(inRow: row)?.id
        } else if let id = choosing {
            choosing = nil
            guard let row = Self.levelControls.firstIndex(of: name) else { return }
            let choices = city.ordinances.choices(for: id)
            guard choices.indices.contains(row), !choices[row].isPicked else { return }
            orders.give(.setOrdinanceLevel(id, choices[row].id))
        }
    }

    /// Where a list of levels goes in the window: under its row, or over it when there's no room
    /// there, or as near as it fits.
    nonisolated static func levelsTop(under row: Rectangle, height: Float, in room: Float) -> Float {
        let (below, above) = (row.y + row.height + 1, row.y - height - 1)
        if below + height <= room { return below }
        return above >= 0 ? above : max(0, room - height)
    }

    private func showLevels() {
        let index = choosing.flatMap { id in city.ordinances.all.firstIndex { $0.id == id } }
        let button = index.map { "ordinance\($0 - firstOrdinance)Level" }
        let choices = choosing.map(city.ordinances.choices) ?? []
        let isOpen = !choices.isEmpty
        if !isOpen { choosing = nil }
        for name in ["levelShade", "levelList"] { view.setHidden(!isOpen, named: name) }
        for (row, name) in Self.levelControls.enumerated() {
            let choice = choices.indices.contains(row) ? choices[row] : nil
            for part in ["", "Name", "Effects"] { view.setHidden(choice == nil, named: name + part) }
            view.show(choice.map { Figures.change($0.money) } ?? "", named: name + "Money", warning: (choice?.money ?? 0) < 0)
            guard let choice else {
                for part in ["Money", "MoneyWarning"] { view.setHidden(true, named: name + part) }
                continue
            }
            view.setText(choice.name, named: name)
            view.setSelected(choice.isPicked, named: name)
            view.setText(choice.name, named: name + "Name")
            let effects = Self.list(choice.effects).map { $0.prefix(1).uppercased() + $0.dropFirst() }
            view.setText(effects ?? gameText.string(CityPanelText.moneyOnly), named: name + "Effects")
        }
        guard isOpen, let button, let row = view.bounds(named: button, at: .zero), let list = view.bounds(named: "levelList", at: .zero),
            let shade = view.bounds(named: "levelShade", at: .zero) else { return }
        let height = Float(choices.count) * Self.levelRow + 2 * Self.levelPadding
        let top = Self.levelsTop(under: row, height: height, in: shade.height)
        view.setBounds(Rectangle(x: list.x, y: top, width: list.width, height: height), named: "levelList")
        for (row, name) in Self.levelControls.enumerated() {
            let y = top + Self.levelPadding + Float(row) * Self.levelRow
            for (part, offset) in [("", 0), ("Name", 5), ("Money", 5), ("MoneyWarning", 5), ("Effects", 21)] as [(String, Float)] {
                guard let place = view.bounds(named: name + part, at: .zero) else { continue }
                view.setBounds(Rectangle(x: place.x, y: y + offset, width: place.width, height: place.height), named: name + part)
            }
        }
    }

    // A level's button in a row, with its name at the left and an arrow, and the rows of the list,
    // with a check beside the one picked. The shade isn't seen.
    private func drawLevelButton(_ name: String, _ bounds: Rectangle, _ state: UIScript.ButtonState) -> Bool {
        let theme = Interface.theme
        if name == "levelShade" { return true }
        if Self.levelControls.contains(name) {
            let isPicked = view.isSelected(named: name)
            if CheckCollisionPointRec(GetMousePosition(), bounds) { theme.fillRectangle(bounds, theme.selectedItem) }
            if isPicked {
                let y = bounds.y + 12
                DrawLineEx(Vector2(x: bounds.x + 6, y: y), Vector2(x: bounds.x + 10, y: y + 4), 2, theme.accent)
                DrawLineEx(Vector2(x: bounds.x + 10, y: y + 4), Vector2(x: bounds.x + 17, y: y - 4), 2, theme.accent)
            }
            return true
        }
        guard name.hasPrefix("ordinance"), name.hasSuffix("Level") else { return false }
        let color = state == .disabled ? theme.secondaryText : state == .normal ? theme.text : theme.accent
        theme.fillRectangle(bounds, theme.inputBackground)
        theme.outlineRectangle(bounds, state == .normal || state == .disabled ? theme.border : theme.accent)
        let size = theme.textSizes.body
        let arrow: Float = 24
        theme.drawText(
            theme.fitted(view.text(named: name) ?? "", size: size, in: bounds.width - arrow - 8),
            x: Int(bounds.x + 8), y: Int(bounds.y + (bounds.height - Float(size)) / 2), size: size, color: color)
        if state != .disabled {
            let tip = Vector2(x: bounds.x + bounds.width - 13, y: bounds.y + bounds.height / 2 + 2)
            DrawLineEx(Vector2(x: tip.x - 4, y: tip.y - 4), tip, 2, theme.accent)
            DrawLineEx(tip, Vector2(x: tip.x + 4, y: tip.y - 4), 2, theme.accent)
        }
        return true
    }

    // Wrapped when it changes, not each frame.
    private var shownAbout: String?

    private func showAbout(_ text: String?) {
        guard text != shownAbout else { return }
        shownAbout = text
        let width = Int(view.bounds(named: Self.aboutControls[0], at: .zero)?.width ?? 0)
        let lines = text.map { Interface.theme.wrappedLines(for: $0, size: Interface.theme.textSizes.tooltip, maximumWidth: width) } ?? []
        for (index, name) in Self.aboutControls.enumerated() { view.setText(index < lines.count ? lines[index] : "", named: name) }
    }

    /// What an ordinance does, in the units its definition uses.
    static func effects(of ordinance: OrdinanceSpec) -> String {
        list(ordinance.effects).map { gameText.string(CityPanelText.effects, ordinance.name, $0) } ?? gameText.string(CityPanelText.noEffects, ordinance.name)
    }

    /// Effects in a line, or nil for none.
    static func list(_ effects: [OrdinanceEffect: Int]) -> String? {
        guard !effects.isEmpty else { return nil }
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
        return parts.joined(separator: ", ")
    }

    /// Draws the window, with the zones' colours beside their names, and a bar beside ordinances that scroll.
    func draw(in bounds: Rectangle) {
        frameBounds = bounds
        frame.draw(in: bounds)
        switch tab {
        case .city:
            for (mark, color) in Self.zoneMarks { view.fill(mark, with: color, in: bounds) }
            drawRating()
        case .ordinances: drawScrollBar()
        case .goals: break
        }
    }

    // The rating as blocks lit from the middle, and each topic's points as a bar from where nothing is,
    // to the right for what residents like and the left for what they don't, all to one scale.
    private func drawRating() {
        guard let opinion, let meter = place(of: "ratingMeter") else { return }
        let rating = city.rating.value
        // To the nearest block, and one at least for a rating that isn't nothing.
        let lit = max(min(abs(rating), 1), (abs(rating) + Self.meterBlocks / 2) / Self.meterBlocks)
        let middle = meter.x + meter.width / 2
        let (gap, edge): (Float, Float) = (2, 4)
        let block = (meter.width / 2 - edge + gap) / Float(Self.meterBlocks) - gap
        for index in 0..<Self.meterBlocks {
            let offset = edge + Float(index) * (block + gap)
            let isLit = index < lit
            DrawRectangleRec(Rectangle(x: middle + offset, y: meter.y, width: block, height: meter.height), isLit && rating > 0 ? Palette.liked : Palette.meterUnlit)
            DrawRectangleRec(Rectangle(x: middle - offset - block, y: meter.y, width: block, height: meter.height), isLit && rating < 0 ? Palette.disliked : Palette.meterUnlit)
        }
        DrawRectangleRec(Rectangle(x: middle - 1, y: meter.y - 3, width: 2, height: meter.height + 6), Interface.theme.secondaryText)

        for (row, (_, points)) in zip(Self.topicRows, opinion.topics) {
            guard let place = place(of: row + "Bar") else { continue }
            let point = place.width / Float(MayorRating.mostLiked + MayorRating.mostDisliked)
            let nothing = place.x + Float(MayorRating.mostDisliked) * point
            let length = Float(abs(points)) * point
            let bar = Rectangle(x: points < 0 ? nothing - length : nothing, y: place.y, width: length, height: place.height)
            DrawRectangleRec(bar, points < 0 ? Palette.disliked : Palette.liked)
            DrawRectangleRec(Rectangle(x: nothing, y: place.y - 3, width: 1, height: place.height + 6), Interface.theme.border)
        }
    }

    private func drawScrollBar() {
        let count = city.ordinances.all.count
        guard count > Self.ordinanceRows, let list = place(of: "ordinanceList") else { return }
        let theme = Interface.theme
        let track = Rectangle(x: list.x + list.width - Self.scrollBar - 3, y: list.y + 4, width: Self.scrollBar, height: list.height - 8)
        let thumbHeight = track.height * Float(Self.ordinanceRows) / Float(count)
        let thumbY = track.y + (track.height - thumbHeight) * Float(firstOrdinance) / Float(lastFirstOrdinance)
        theme.fillRectangle(track, theme.panel)
        theme.fillRectangle(Rectangle(x: track.x, y: thumbY, width: track.width, height: thumbHeight), theme.secondaryText)
    }
}
