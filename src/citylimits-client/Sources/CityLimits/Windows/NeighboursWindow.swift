import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// The city among its neighbours, in a window that stays open beside the city and minimizes
/// (`Interface/neighbours.uix`). A press on a neighbour chooses it, and what's between it and the
/// city is below. What that leads to, such as a deal's own window, it asks the session for. In a
/// region the other cities are on it too, as they stand.
@MainActor
final class NeighboursWindow {
    /// Where on the map a neighbour is: across a side, or in a region, past a corner, the way the
    /// quarter lies.
    private enum Place: Hashable {
        case side(Side)
        case corner(RegionLand.Quarter)

        var name: String {
            switch self {
            case .side(let side): side.name
            case .corner(let quarter): quarter.rawValue
            }
        }

        static let all = Side.allCases.map(Place.side) + RegionLand.Size.four.quarters.map(Place.corner)
    }

    private static let nameWidth: Float = 250
    private static let besideSend: Float = 278
    private static let atEnd: Float = 342
    private static let buttonTop: Float = 349
    private static let labelWidth: Float = 108
    private static let size = Vector2(x: 420, y: 438)
    private static let regionSize = Vector2(x: 420, y: 472)

    let frame: WindowFrame
    private let view = Interface.view("neighbours", fallbackSize: size)
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private let picture: CityPicture
    private let land = MapPreview()
    // The land is grown the first time it's shown, and in a region it's drawn again as its cities change.
    private var ground: TileMap?
    private var drawnCities: [RegionLand.Quarter: CitySight]?
    private var chosen = Place.side(.north)
    private var hovered: Place?
    // The region as it was this frame, if the city is in one.
    private var around: RegionAround?

    /// Asked to break the deal with a side, which the session confirms first.
    var onBreakDeal: ((Side) -> Void)?
    /// Asked to send money to the real city on a side.
    var onSendMoney: ((Side) -> Void)?
    /// Asked for power: to answer a neighbour's offer, or to offer a real city a contract.
    var onPower: ((Side) -> Void)?
    /// The quarter the city has, in a region.
    var home: RegionLand.Quarter?
    /// The region the city is in, if it's in one that's known by now.
    var region: () -> RegionAround? = { nil }
    /// Asked to go to another of the region's cities.
    var onGo: ((RegionLand.Quarter) -> Void)?
    /// Asked to found a city in an empty quarter.
    var onFound: ((RegionLand.Quarter) -> Void)?
    /// Asked for the region's chat. Its button is there only when this is set.
    var onChat: (() -> Void)?

    /// The neighbours of a city. Call after `InitWindow`.
    init(orders: CityOrders) {
        self.orders = orders
        picture = CityPicture(city: orders.city, pixelsPerTile: 2)
        frame = Interface.frame(view, title: gameText.string(NeighbourText.title))
        frame.showsMinimizeButton = true
        view.setDisabled(true, named: "city")
    }

    /// Releases its pictures. Call before `CloseWindow`.
    func unload() {
        picture.unload()
        land.unload()
    }

    /// Opens it, or closes it when it's on the screen. A neighbour with an offer to answer is the
    /// one shown. `bottom` is where the map ends.
    func toggle(above bottom: Float, in windows: WindowManager) {
        if isShown(in: windows) {
            windows.close(frame)
        } else {
            open(on: Side.allCases.first { isAsking($0) }, above: bottom, in: windows)
        }
    }

    /// Opens it on a neighbour, or the one last chosen, in the middle of the space above `bottom`.
    func open(on side: Side? = nil, above bottom: Float, in windows: WindowManager) {
        around = region()
        view.setWindowSize(around == nil ? Self.size : Self.regionSize)
        choose(side.map(Place.side) ?? chosen)
        let size = Vector2(x: view.windowSize.x, y: view.windowSize.y + Float(WindowFrame.titleHeight))
        let start = Vector2(x: ((Interface.screen.x - size.x) / 2).rounded(), y: max(0, (bottom - size.y) / 2).rounded())
        windows.open(frame, at: start) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event { press(name) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    private func press(_ name: String) {
        switch name {
        case "break": if case .side(let side) = chosen { onBreakDeal?(side) }
        case "power": if case .side(let side) = chosen { onPower?(side) }
        case "send": if case .side(let side) = chosen { onSendMoney?(side) }
        case "chat": onChat?()
        case "go": go()
        default: if let place = Place.all.first(where: { $0.name == name }) { choose(place) }
        }
    }

    private func go() {
        guard let quarter = quarter(at: chosen), let way = around?.ways[quarter] else { return }
        if way == .found { onFound?(quarter) } else { onGo?(quarter) }
    }

    private func choose(_ place: Place) {
        chosen = place
        for each in Place.all { view.setSelected(each == place, named: each.name) }
        showChosen()
    }

    // MARK: What a neighbour is

    // The region's quarter at a place, or nil for one past the region's edge.
    private func quarter(at place: Place) -> RegionLand.Quarter? {
        guard let size = around?.land.size, let home else { return nil }
        switch place {
        case .side(let side): return size.quarter(beside: home, on: side)
        case .corner(let way): return size.quarter(beside: home, toward: way)
        }
    }

    private func regionCity(at place: Place) -> RegionAround.City? { quarter(at: place).flatMap { around?.cities[$0] } }

    // A place there's something at: every side, and each corner with a quarter of the region past it.
    private var places: [Place] { Place.all.filter { if case .side = $0 { true } else { quarter(at: $0) != nil } } }

    /// The real city at a place, or on a side with none, the made-up one. Nil for an empty corner. A
    /// real one's people aren't known until the host has told of them.
    private func neighbour(_ place: Place) -> (name: String, people: Int?)? {
        let real: CityNextDoor? = if case .side(let side) = place { city.neighbours.nextDoor[side] } else { nil }
        if let found = regionCity(at: place) { return (found.name, found.sight?.people ?? real?.people) }
        if let real { return (real.name, real.people) }
        guard case .side(let side) = place else { return nil }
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
        around = region()
        let pointer = Interface.pointer
        hovered = nil
        if windows.window(at: pointer) === frame, !windows.hasModal, let window = windows.bounds(of: frame) {
            hovered = places.first { CheckCollisionPointRec(pointer, bounds(of: $0.name, window: window)) }
        }
        for place in Place.all { view.setText(shortName(of: place), named: place.name) }
        view.setText(Interface.shortened(city.name, size: MapLabel.nameSize, to: 100, theme: Interface.boldTheme), named: "city")
        showChosen()
    }

    private func shortName(of place: Place) -> String {
        Interface.shortened(neighbour(place)?.name ?? gameText.string(RegionText.emptyQuarter), size: MapLabel.nameSize, to: Self.labelWidth, theme: Interface.boldTheme)
    }

    private func showChosen() {
        let places = places
        for case .corner(let quarter) in Place.all { view.setHidden(!places.contains(.corner(quarter)), named: quarter.rawValue) }
        // The corner that was chosen may have been in another region's map.
        if !places.contains(chosen) { chosen = .side(.north) }
        let neighbour = neighbour(chosen)
        let people = neighbour?.people.map { Figures.count($0) }
        let mayor = regionCity(at: chosen)?.mayor
        view.setText(
            people.map { people in
                mayor.map { gameText.string(NeighbourText.peopleAndMayor, people, $0) } ?? gameText.string(NeighbourText.people, people)
            } ?? mayor ?? "", named: "people")
        switch chosen {
        case .side(let side):
            showName(gameText.string(NeighbourText.place, neighbour?.name ?? "", side.title))
            showDealings(with: side)
        case .corner:
            showName(neighbour?.name ?? gameText.string(RegionText.emptyQuarter))
            for name in ["links", "deal", "money", "break", "power", "send"] { view.setHidden(true, named: name) }
        }
        showRegion()
    }

    private func showName(_ text: String) { view.setText(Interface.shortened(text, size: MapLabel.nameSize, to: Self.nameWidth, theme: Interface.boldTheme), named: "name") }

    // The row for the region: what the player can do about the quarter chosen, and the way to its chat.
    private func showRegion() {
        let way = quarter(at: chosen).flatMap { around?.ways[$0] }
        view.setHidden(way == nil, named: "go")
        view.setText(way.map { gameText.string($0.text) } ?? "", named: "go")
        view.setHidden(around == nil || onChat == nil, named: "chat")
        view.setHidden(around == nil, named: "region")
        view.setText(around.map { gameText.string(NeighbourText.region, $0.name, Figures.count($0.people)) } ?? "", named: "region")
    }

    private func showDealings(with side: Side) {
        let isReal = city.neighbours.nextDoor[side] != nil
        view.setHidden(false, named: "links")
        view.setText(Self.links(city.neighbours.connections(to: side), joined: city.neighbours.nextDoor[side]?.joined), named: "links")

        let deal = dealWords(side)
        let crossed = isReal ? city.neighbours.money[side] : nil
        view.setText(deal ?? "", named: "deal")
        view.setText(
            crossed.map { gameText.string(NeighbourText.moneyCrossed, Figures.money($0.sent), Figures.money($0.received)) } ?? gameText.string(NeighbourText.noDeal),
            named: "money")
        view.setHidden(deal == nil, named: "deal")
        view.setHidden(deal != nil, named: "money")

        let (isDealing, isAsking) = (isDealing(side), isAsking(side))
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

    // The deal with a neighbour, or the offer of one, theirs before ours as it waits for an answer.
    private func dealWords(_ side: Side) -> String? {
        let neighbours = city.neighbours
        if let deal = neighbours.deal(with: side) {
            let terms = Self.words(deal.kind, power: Figures.count(deal.power), money: deal.money, endStep: deal.endStep)
            // A deal from before a real city came is still with the one that made it.
            return regionCity(at: .side(side)) == nil ? terms : gameText.string(NeighbourText.dealWith, neighbours.neighbour(side).name, terms)
        }
        func offer(_ kind: DealKind, _ power: Int, _ money: Int, _ years: Int, buying: NeighbourText, selling: NeighbourText) -> String {
            gameText.string(kind == .cityBuys ? buying : selling, Figures.count(power), Figures.money(money), years)
        }
        if let made = neighbours.offer, made.side == side, orders.canBeGiven {
            return offer(made.kind, made.power, made.money, made.years, buying: .asksToSell, selling: .asksToBuy)
        }
        guard let dealings = dealings(side) else { return nil }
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
        showLand()
        land.refresh()
        picture.refresh()
    }

    private func showLand() {
        let ground = ground ?? around.flatMap { region in home.map { LandBeyond.map(around: $0, of: region.land) } } ?? LandBeyond.map(around: city.map, seed: city.seed)
        self.ground = ground
        // What the host sends is kept as it came, so comparing it with itself takes no time.
        let sights = around?.sights ?? [:]
        guard sights != drawnCities else { return }
        drawnCities = sights
        let (width, height) = (city.map.width, city.map.height)
        let map = ground.ground()
        if let home, let size = around?.land.size {
            for (other, sight) in sights where other != home {
                map.lay(sight, atX: (1 + size.column(of: other) - size.column(of: home)) * width, y: (1 + size.row(of: other) - size.row(of: home)) * height)
            }
        }
        land.show(map)
    }

    private func bounds(of name: String, window: Rectangle) -> Rectangle {
        let content = WindowFrame.content(in: window)
        return view.bounds(named: name, at: Vector2(x: content.x, y: content.y)) ?? Rectangle()
    }

    /// Draws the window, and over the buttons on its map, the land and who is where.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let map = bounds(of: "map", window: window)
        land.draw(in: map)
        let middle = bounds(of: "city", window: window)
        picture.draw(in: middle)
        DrawRectangleLinesEx(middle, 1, Fade(Interface.theme.inputBackground, 0.7))
        if view.focusedControl == "city" { MapLabel.drawKeyboardRing(in: middle) }
        if let land = around?.land.size, let home {
            // The region's own land, whose cities are real.
            let size = Vector2(x: middle.width * Float(land.across), y: middle.height * Float(land.across))
            let corner = Vector2(x: middle.x - Float(land.column(of: home)) * middle.width, y: middle.y - Float(land.row(of: home)) * middle.height)
            // From a corner of nine, the region goes on past the map.
            let clip = Interface.scale.pixels(under: map)
            BeginScissorMode(Int(clip.x), Int(clip.y), Int(clip.width), Int(clip.height))
            DrawRectangleLinesEx(Rectangle(x: corner.x, y: corner.y, width: size.x, height: size.y), 2, Fade(Interface.theme.inputBackground, 0.7))
            EndScissorMode()
        }
        for place in places {
            let bounds = bounds(of: place.name, window: window)
            MapLabel.outline(bounds, isChosen: place == chosen, isHovered: place == hovered)
            if view.focusedControl == place.name { MapLabel.drawKeyboardRing(in: bounds) }
            drawLabel(of: place, in: bounds)
        }
        MapLabel.draw([(view.text(named: "city") ?? "", MapLabel.nameSize, Interface.theme.accent)], in: middle, isAtTop: true)
        Interface.theme.outlineRectangle(map, Interface.theme.border)
    }

    private func drawLabel(of place: Place, in bounds: Rectangle) {
        let name = view.text(named: place.name) ?? ""
        guard let neighbour = neighbour(place) else {
            return MapLabel.draw([(name, MapLabel.lineSize, Interface.theme.secondaryText)], in: bounds, isAtTop: false)
        }
        let found = regionCity(at: place)
        var lines = MapLabel.lines(name: name, mayor: found?.mayor, people: neighbour.people, width: Self.labelWidth)
        if case .side(let side) = place, isAsking(side) || isDealing(side) {
            lines.append((gameText.string(isAsking(side) ? NeighbourText.offerMark : .dealMark), MapLabel.lineSize, Interface.theme.accent))
        }
        // A made-up one has nothing built to leave in sight.
        MapLabel.draw(lines, in: bounds, isAtTop: found != nil, isHere: found?.sight?.mayor?.isHere == true)
    }
}
