import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The city among its neighbours, in a window that stays open beside the city and minimizes
/// (`Interface/neighbours.uix`). A press on a neighbour chooses it, and what's between it and the
/// city is below. What that leads to, such as a deal's own window, it asks the session for.
@MainActor
final class NeighboursWindow {
    private static let nameSize = 14
    private static let lineSize = 12
    private static let nameWidth: Float = 264
    private static let besideSend: Float = 286
    private static let atEnd: Float = 350
    private static let buttonTop: Float = 349

    let frame: WindowFrame
    private let view = Interface.view("neighbours", fallbackSize: Vector2(x: 420, y: 432))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private let picture: CityPicture
    private let land = MapPreview()
    // The land is grown the first time it's shown.
    private var hasLand = false
    private var chosen = Side.north
    private var hovered: Side?

    /// Asked to break the deal with a side, which the session confirms first.
    var onBreakDeal: ((Side) -> Void)?
    /// Asked to send money to the real city on a side.
    var onSendMoney: ((Side) -> Void)?
    /// Asked for power: to answer a neighbour's offer, or to offer a real city a contract.
    var onPower: ((Side) -> Void)?
    /// The mayor of a region's city on a side, if it has one.
    var mayorNextDoor: ((Side) -> String?)?
    /// Told when a neighbour is shown, to find out who their mayors are.
    var onNeighbours: (() -> Void)?

    /// The neighbours of a city. Call after `InitWindow`.
    init(orders: CityOrders) {
        self.orders = orders
        picture = CityPicture(city: orders.city, pixelsPerTile: 2)
        frame = WindowFrame(view: view, title: gameText.string(NeighbourText.title))
        frame.showsMinimizeButton = true
        view.setDisabled(true, named: "city")
    }

    /// Releases its pictures. Call before `CloseWindow`.
    func unload() {
        picture.unload()
        land.unload()
    }

    /// Opens it, or closes it when it's on the screen. A neighbour with an offer to answer is the
    /// one shown.
    func toggle(in windows: WindowManager) {
        if isShown(in: windows) {
            windows.close(frame)
        } else {
            open(on: Side.allCases.first { isAsking($0) }, in: windows)
        }
    }

    /// Opens it on a neighbour, or the one last chosen.
    func open(on side: Side? = nil, in windows: WindowManager) {
        choose(side ?? chosen)
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event { press(name) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    private func press(_ name: String) {
        switch name {
        case "break": onBreakDeal?(chosen)
        case "power": onPower?(chosen)
        case "send": onSendMoney?(chosen)
        default: if let side = Side(name: name) { choose(side) }
        }
    }

    private func choose(_ side: Side) {
        chosen = side
        for each in Side.allCases { view.setSelected(each == side, named: each.name) }
        onNeighbours?()
        showChosen()
    }

    // MARK: What a neighbour is

    /// The real city on a side, or the made-up one.
    private func neighbour(_ side: Side) -> (name: String, people: Int) {
        if let real = city.neighbours.nextDoor[side] { return (real.name, real.people) }
        let made = city.neighbours.neighbour(side)
        return (made.name, made.population(beside: city.census.cityPopulation))
    }

    private func dealings(_ side: Side) -> PowerDealings? { city.neighbours.nextDoor[side] == nil ? nil : city.neighbours.power[side] }

    /// Whether a neighbour has made an offer that waits for the player.
    private func isAsking(_ side: Side) -> Bool {
        orders.canBeGiven && (city.neighbours.offer?.side == side || dealings(side)?.asked != nil)
    }

    private func isDealing(_ side: Side) -> Bool { city.neighbours.deal(with: side) != nil || dealings(side)?.contract != nil }

    // MARK: The one chosen

    /// Shows the neighbours as they stand. Call each frame while it's on the screen.
    func refresh(in windows: WindowManager) {
        let pointer = GetMousePosition()
        hovered = nil
        if windows.window(at: pointer) === frame, !windows.hasModal, let window = windows.bounds(of: frame) {
            hovered = Side.allCases.first { CheckCollisionPointRec(pointer, place($0.name, window: window)) }
        }
        for side in Side.allCases { view.setText(shortName(of: side), named: side.name) }
        view.setText(Interface.shortened(city.name, size: Self.nameSize, to: 100), named: "city")
        showChosen()
    }

    private func shortName(of side: Side) -> String { Interface.shortened(neighbour(side).name, size: Self.nameSize, to: 108) }

    private func showChosen() {
        let (name, people) = neighbour(chosen)
        let isReal = city.neighbours.nextDoor[chosen] != nil
        view.setText(
            Interface.shortened(gameText.string(NeighbourText.place, name, chosen.title), size: Self.nameSize, to: Self.nameWidth), named: "name")
        let mayor = isReal ? mayorNextDoor?(chosen) : nil
        view.setText(
            mayor.map { gameText.string(NeighbourText.peopleAndMayor, Figures.count(people), $0) } ?? gameText.string(NeighbourText.people, Figures.count(people)),
            named: "people")
        view.setText(Self.links(city.neighbours.connections(to: chosen), joined: city.neighbours.nextDoor[chosen]?.joined), named: "links")

        let deal = dealWords()
        let crossed = isReal ? city.neighbours.money[chosen] : nil
        view.setText(deal ?? "", named: "deal")
        view.setText(
            crossed.map { gameText.string(NeighbourText.moneyCrossed, Figures.money($0.sent), Figures.money($0.received)) } ?? gameText.string(NeighbourText.noDeal),
            named: "money")
        view.setHidden(deal == nil, named: "deal")
        view.setHidden(deal != nil, named: "money")

        let (isDealing, isAsking) = (isDealing(chosen), isAsking(chosen))
        view.setHidden(!isDealing || !orders.canBeGiven, named: "break")
        view.setHidden(isDealing || !orders.canBeGiven || !isReal && !isAsking, named: "power")
        view.setText(gameText.string(isAsking ? NeighbourText.answer : .power), named: "power")
        view.setHidden(!isReal || !orders.canBeGiven, named: "send")
        // With no Send beside it, a button goes at the end.
        for name in ["break", "power"] {
            view.setBounds(Rectangle(x: isReal ? Self.besideSend : Self.atEnd, y: Self.buttonTop, width: 58, height: 24), named: name)
        }
    }

    // What runs off the map, and for a real city next door, which of it stops at the border.
    private static func links(_ connections: Connections, joined: Connections?) -> String {
        func list(_ connections: Connections) -> String {
            [(Connections.road, NeighbourText.roadLink), (.rail, .railLink), (.power, .powerLink)]
                .filter { connections.contains($0.0) }.map { gameText.string($0.1) }.joined(separator: ", ")
        }
        let across = connections.intersection(joined ?? connections)
        let short = connections.subtracting(across)
        var parts: [String] = []
        if !across.isEmpty { parts.append(list(across)) }
        if !short.isEmpty { parts.append(gameText.string(NeighbourText.stopsShort, list(short))) }
        let text = parts.isEmpty ? gameText.string(NeighbourText.notConnected) : parts.joined(separator: "; ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    // The deal with the neighbour chosen, or the offer of one, theirs before ours as it waits for an answer.
    private func dealWords() -> String? {
        let neighbours = city.neighbours
        if let deal = neighbours.deal(with: chosen) {
            let terms = Self.words(deal.kind, power: Figures.count(deal.power), money: deal.money, endStep: deal.endStep)
            // A deal from before a real city came is still with the one that made it.
            return neighbours.nextDoor[chosen] == nil ? terms : gameText.string(NeighbourText.dealWith, neighbours.neighbour(chosen).name, terms)
        }
        func offer(_ kind: DealKind, _ power: Int, _ money: Int, _ years: Int, buying: NeighbourText, selling: NeighbourText) -> String {
            gameText.string(kind == .cityBuys ? buying : selling, Figures.count(power), Figures.money(money), years)
        }
        if let made = neighbours.offer, made.side == chosen, orders.canBeGiven {
            return offer(made.kind, made.power, made.money, made.years, buying: .asksToSell, selling: .asksToBuy)
        }
        guard let dealings = dealings(chosen) else { return nil }
        if let contract = dealings.contract {
            let terms = contract.terms
            let all = Figures.count(terms.power)
            let isShort = city.tickCount >= contract.startStep && contract.delivered < terms.power
            let power = isShort ? gameText.string(NeighbourText.partly, Figures.count(contract.delivered), all) : all
            return Self.words(terms.kind, power: power, money: terms.money, endStep: contract.endStep)
        }
        return dealings.asked.map { offer($0.kind, $0.power, $0.money, $0.years, buying: .asksToSell, selling: .asksToBuy) }
            ?? dealings.offered.map { offer($0.kind, $0.power, $0.money, $0.years, buying: .offeredToBuy, selling: .offeredToSell) }
    }

    private static func words(_ kind: DealKind, power: String, money: Int, endStep: Int) -> String {
        let ends = CityCalendar.date(at: endStep / CityCalendar.stepsPerCount)
        return gameText.string(kind == .cityBuys ? NeighbourText.sellsPower : .buysPower, power, Figures.money(money), ends)
    }

    // MARK: Drawing

    /// Redraws its pictures when they've changed. Call before `BeginDrawing`.
    func redraw(in windows: WindowManager) {
        guard isShown(in: windows) else { return }
        if !hasLand {
            land.show(LandBeyond.map(around: city.map, seed: city.seed))
            hasLand = true
        }
        land.refresh()
        picture.refresh()
    }

    private func place(_ name: String, window: Rectangle) -> Rectangle {
        let content = WindowFrame.content(in: window)
        return view.bounds(named: name, at: Vector2(x: content.x, y: content.y)) ?? Rectangle()
    }

    /// Draws the window, and over the buttons on its map, the land and who is where.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let map = place("map", window: window)
        land.draw(in: map)
        let middle = place("city", window: window)
        picture.draw(in: middle)
        DrawRectangleLinesEx(middle, 1, Fade(Interface.theme.inputBackground, 0.7))
        for side in Side.allCases {
            let place = place(side.name, window: window)
            if side == chosen {
                DrawRectangleLinesEx(place, 3, Palette.hover)
            } else if side == hovered {
                DrawRectangleLinesEx(place, 2, Interface.theme.inputBackground)
            }
            drawLabel(of: side, in: place)
        }
        drawLabel([(view.text(named: "city") ?? "", Self.nameSize, Interface.theme.accent)], in: middle, isAtTop: true)
        Interface.theme.outlineRectangle(map, Interface.theme.border)
    }

    private func drawLabel(of side: Side, in place: Rectangle) {
        let theme = Interface.theme
        var lines = [
            (view.text(named: side.name) ?? "", Self.nameSize, theme.text),
            (gameText.string(NeighbourText.people, Figures.count(neighbour(side).people)), Self.lineSize, theme.secondaryText),
        ]
        if isAsking(side) || isDealing(side) {
            lines.append((gameText.string(isAsking(side) ? NeighbourText.offerMark : .dealMark), Self.lineSize, theme.accent))
        }
        drawLabel(lines, in: place, isAtTop: false)
    }

    // The city's label is at the top, so what's built shows under it.
    private func drawLabel(_ lines: [(text: String, size: Int, color: Color)], in place: Rectangle, isAtTop: Bool) {
        let theme = Interface.theme
        let width = Float(lines.map { theme.textWidth(of: $0.text, size: $0.size) }.max() ?? 0) + 16
        let height = Float(lines.reduce(0) { $0 + $1.size + 3 }) + 7
        let top = isAtTop ? place.y + 6 : place.y + (place.height - height) / 2
        let label = Rectangle(x: (place.x + (place.width - width) / 2).rounded(), y: top.rounded(), width: width, height: height)
        theme.fillRectangle(label, theme.inputBackground)
        var y = Int(label.y) + 5
        for (text, size, color) in lines {
            theme.drawText(text, x: Int(place.x + (place.width - Float(theme.textWidth(of: text, size: size))) / 2), y: y, size: size, color: color)
            y += size + 3
        }
    }
}
