import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// The city among its neighbours, in a drawer on the left that stays open beside the city
/// (`Interface/neighbours.uix`). A press on a neighbour chooses it, and what's between it and the
/// city is below. What that leads to, such as a deal's own window, it asks the session for. In a
/// region the other cities are on it too, as they stand, and past the region each side has its town.
@MainActor
final class NeighboursDrawer {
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

    /// What's drawn past the city's edges, as far as it changes: the region's cities, and the towns of the
    /// neighbours made up, by how many lots they have and what runs to them.
    private struct Around: Equatable {
        var cities: [RegionLand.Quarter: CitySight] = [:]
        var lots: [Side: Int] = [:]
        var crossings: [Side: [Int: Connections]] = [:]
    }

    private static let labelWidth: Float = 84
    // The buttons at the foot, side by side.
    private static let buttons = ["break", "power", "send", "go", "chat"]
    private static let left: Float = 12
    private static let gap: Float = 6

    let frame: WindowFrame
    private let view = Interface.view("neighbours", fallbackSize: Vector2(x: 300, y: 500))
    private let orders: CityOrders
    private var city: CitySimulation { orders.city }
    private let picture: CityPicture
    // As fine as it's drawn at the interface's own size, so a road a tile wide isn't dropped.
    private let land = MapPreview(pixelsPerTile: 1)
    // The land is grown the first time it's shown, and drawn again as the cities and towns on it change.
    private var ground: TileMap?
    private var drawn: Around?
    private var watcher: Int?
    // What runs off the map is only looked for again once something on it has changed.
    private var isMapChanged = true
    private var crossings: [Side: [Int: Connections]] = [:]
    private var chosen = Place.side(.north)
    // Whether the pointer is on the drawer, with no window over it.
    private var hasPointer = false
    // The region as it was this frame, if the city is in one.
    private var around: RegionAround?

    /// Asked to break the deal with a side, which the session confirms first.
    var onBreakDeal: ((Side) -> Void)?
    /// Asked to send money to the real city on a side.
    var onSendMoney: ((Side) -> Void)?
    /// Asked for power: to answer a neighbour's offer, to discuss a deal with one, or to offer a real city a contract.
    var onPower: ((Side) -> Void)?
    /// The quarter the city has, in a region.
    var home: RegionLand.Quarter?
    /// The region the city is in, if it's in one that's known by now.
    var region: () -> RegionAround? = { nil }
    /// Asked to go to another of the region's cities.
    var onGo: ((RegionLand.Quarter) -> Void)?
    /// Asked to found a city in an empty quarter.
    var onFound: ((RegionLand.Quarter) -> Void)?
    /// Told when the player asks to put it away.
    var onClose: (() -> Void)?
    /// Asked for the region's chat. Its button is there only when this is set.
    var onChat: (() -> Void)?

    /// The neighbours of a city. Call after `InitWindow`.
    init(orders: CityOrders) {
        self.orders = orders
        picture = CityPicture(city: orders.city, pixelsPerTile: 2)
        frame = Interface.frame(view)
        view.setDisabled(true, named: "city")
        frame.drawRegion = { [unowned self] name, bounds in if name == "map" { drawMap(in: bounds) } }
        watcher = orders.city.map.watch { [weak self] _, _ in self?.isMapChanged = true }
    }

    /// Stops watching the city and releases its pictures. Call before `CloseWindow`.
    func unload() {
        if let watcher { city.map.stopWatching(watcher) }
        watcher = nil
        picture.unload()
        land.unload()
    }

    /// Whether it's open, and not on its way out.
    func isOpen(in windows: WindowManager) -> Bool { windows.drawer === frame }

    /// Opens it on a neighbour, or else one with an offer to answer, or the one last chosen.
    func open(on side: Side? = nil, in windows: WindowManager) {
        around = region()
        choose((side ?? Side.allCases.first { isAsking($0) }).map(Place.side) ?? chosen)
        refresh(in: windows)
        view.scrollToTop(named: "page")
        windows.openDrawer(frame) { [unowned self] event in
            switch event {
            case .closeRequested: onClose?()
            case .view(.pressed(control: let name)): press(name)
            default: break
            }
        }
    }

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
        hasPointer = !windows.hasModal && windows.drawerProgress == 1 && windows.window(at: pointer) == nil
        for place in Place.all { view.setText(shortName(of: place), named: place.name) }
        view.setText(Interface.shortened(city.name, size: MapLabel.nameSize, to: Self.labelWidth, theme: Interface.boldTheme), named: "city")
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
            for name in ["links", "details", "deals", "yearly", "deal", "amount", "until", "money", "break", "power", "send"] { view.setHidden(true, named: name) }
        }
        showRegion()
        layOutButtons()
    }

    private func showName(_ text: String) { view.setText(Interface.shortened(text, size: MapLabel.nameSize, to: 276, theme: Interface.boldTheme), named: "name") }

    // What the player can do about the quarter chosen, the way to the region's chat, and everyone on the map.
    private func showRegion() {
        let way = quarter(at: chosen).flatMap { around?.ways[$0] }
        view.setHidden(way == nil, named: "go")
        view.setText(way.map { gameText.string($0.text) } ?? "", named: "go")
        view.setHidden(around == nil || onChat == nil, named: "chat")
        let people = around?.people ?? Side.allCases.reduce(city.census.cityPopulation) { $0 + (neighbour(.side($1))?.people ?? 0) }
        view.setText(gameText.string(NeighbourText.total, Figures.count(people)), named: "total")
        view.setText(Interface.shortened(around?.name ?? gameText.string(NeighbourText.title), size: MapLabel.nameSize, to: 150, theme: Interface.boldTheme), named: "title")
    }

    private func showDealings(with side: Side) {
        let isReal = city.neighbours.nextDoor[side] != nil
        for name in ["links", "details", "deals", "deal"] { view.setHidden(false, named: name) }
        view.setText(Self.links(city.neighbours.connections(to: side), joined: city.neighbours.nextDoor[side]?.joined), named: "links")

        let line = dealLine(side)
        view.setText(line?.text ?? gameText.string(NeighbourText.noDeal), named: "deal")
        view.setStyle(line == nil ? "dim" : "value", named: "deal")
        view.setText(line.map { Figures.change($0.money) } ?? "", named: "amount")
        view.setStyle((line?.money ?? 0) < 0 ? "warning" : "good", named: "amount")
        // With nothing agreed, a made-up neighbour's prices, to compare them by.
        let made = city.neighbours.neighbour(side)
        let rates = isReal ? nil : gameText.string(NeighbourText.rates, Figures.money(made.pays), Figures.money(made.charges))
        view.setText(line?.lasts ?? rates ?? "", named: "until")
        view.setHidden(line == nil && rates == nil, named: "until")
        for name in ["yearly", "amount"] { view.setHidden(line == nil, named: name) }
        let crossed = isReal ? city.neighbours.money[side] : nil
        view.setHidden(crossed == nil, named: "money")
        view.setText(crossed.map { gameText.string(NeighbourText.moneyCrossed, Figures.money($0.sent), Figures.money($0.received)) } ?? "", named: "money")

        let (isDealing, isAsking) = (isDealing(side), isAsking(side))
        view.setHidden(!isDealing || !orders.canBeGiven, named: "break")
        view.setHidden(isDealing && !isAsking || !orders.canBeGiven, named: "power")
        view.setText(gameText.string(isAsking ? NeighbourText.answer : isReal ? .power : .discuss), named: "power")
        view.setHidden(!isReal || !orders.canBeGiven, named: "send")
    }

    private func layOutButtons() {
        let titleTop: Float = 10
        var x = Self.left
        for name in Self.buttons where !view.isHidden(named: name) {
            guard let bounds = view.bounds(named: name, at: .zero), let page = view.bounds(named: "title", at: .zero) else { continue }
            let width = max(58, Float(Interface.theme.textWidth(of: view.text(named: name) ?? "", size: 14)) + 22)
            // Its place is on the page, wherever that has scrolled to.
            // One that's moved lets go of a press, so it's only moved when it has to be.
            if bounds.x != x || bounds.width != width {
                view.setBounds(Rectangle(x: x, y: bounds.y - page.y + titleTop, width: width, height: bounds.height), named: name)
            }
            x += width + Self.gap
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

    // A deal, or the offer of one: what it's for, what it comes to in a year, below zero when the city pays, and
    // how long it lasts.
    private typealias DealLine = (text: String, money: Int, lasts: String)

    // The deal with a neighbour, or the offer of one, theirs before ours as it waits for an answer.
    private func dealLine(_ side: Side) -> DealLine? {
        let neighbours = city.neighbours
        func line(_ kind: DealKind, _ power: String, _ money: Int, buying: NeighbourText, selling: NeighbourText, lasts: String) -> DealLine {
            (gameText.string(kind == .cityBuys ? buying : selling, power), kind == .cityBuys ? -money : money, lasts)
        }
        func standing(_ kind: DealKind, _ power: String, _ money: Int, endStep: Int) -> DealLine {
            let ends = Figures.month(CityCalendar.date(at: endStep / CityCalendar.stepsPerCount))
            return line(kind, power, money, buying: .sellsPower, selling: .buysPower, lasts: gameText.string(NeighbourText.until, ends))
        }
        func offer(_ kind: DealKind, _ power: Int, _ money: Int, _ years: Int, buying: NeighbourText, selling: NeighbourText) -> DealLine {
            line(kind, Figures.count(power), money, buying: buying, selling: selling, lasts: gameText.string(NeighbourText.forYears, years))
        }
        if let deal = neighbours.deal(with: side) {
            var terms = standing(deal.kind, Figures.count(deal.power), deal.money, endStep: deal.endStep)
            if isAsking(side) { terms.lasts = gameText.string(NeighbourText.asksToRenew, terms.lasts) }
            // A deal from before a real city came is still with the one that made it.
            guard regionCity(at: .side(side)) != nil else { return terms }
            return (gameText.string(NeighbourText.dealWith, neighbours.neighbour(side).name, terms.text), terms.money, terms.lasts)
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
            return standing(terms.kind, power, terms.money, endStep: contract.endStep)
        }
        return dealings.asked.map { offer($0.kind, $0.power, $0.money, $0.years, buying: .asksToSell, selling: .asksToBuy) }
            ?? dealings.offered.map { offer($0.kind, $0.power, $0.money, $0.years, buying: .offeredToBuy, selling: .offeredToSell) }
    }

    // MARK: Drawing

    /// Redraws its pictures when they've changed. Call before `BeginDrawing`.
    func redraw(in windows: WindowManager) {
        guard isOpen(in: windows) else { return }
        showLand()
        land.refresh()
        picture.refresh()
    }

    private func showLand() {
        let ground = ground ?? around.flatMap { region in home.map { LandBeyond.map(around: $0, of: region.land) } } ?? LandBeyond.map(around: city.map, seed: city.seed)
        self.ground = ground
        if isMapChanged {
            isMapChanged = false
            crossings = [:]
            for side in Side.allCases {
                city.neighbours.crossings(on: side) { x, y, what in crossings[side, default: [:]][side == .north || side == .south ? x : y] = what }
            }
        }
        // What the host sends is kept as it came, so comparing it with itself takes no time.
        var now = Around(cities: around?.sights ?? [:])
        // A side with a real city, or a place for one, has no town made up.
        for side in Side.allCases where city.neighbours.nextDoor[side] == nil && quarter(at: .side(side)) == nil {
            now.lots[side] = LandBeyond.lots(people: city.neighbours.neighbour(side).population(beside: city.census.cityPopulation))
            now.crossings[side] = crossings[side] ?? [:]
        }
        guard now != drawn else { return }
        drawn = now
        let (width, height) = (city.map.width, city.map.height)
        let map = ground.ground()
        for (side, lots) in now.lots { LandBeyond.settle(side, lots: lots, seed: city.seed, crossings: now.crossings[side] ?? [:], on: map) }
        if let home, let size = around?.land.size {
            for (other, sight) in now.cities where other != home {
                map.lay(sight, atX: (1 + size.column(of: other) - size.column(of: home)) * width, y: (1 + size.row(of: other) - size.row(of: home)) * height)
            }
        }
        land.show(map)
    }

    // The land, and who is where, over the buttons.
    private func drawMap(in map: Rectangle) {
        // The view's own places are from its corner, and the map's is known on the screen.
        guard let corner = view.bounds(named: "map", at: .zero) else { return }
        func bounds(of name: String) -> Rectangle {
            guard let place = view.bounds(named: name, at: .zero) else { return Rectangle() }
            return Rectangle(x: map.x + place.x - corner.x, y: map.y + place.y - corner.y, width: place.width, height: place.height)
        }
        land.draw(in: map)
        let middle = bounds(of: "city")
        picture.draw(in: middle)
        DrawRectangleLinesEx(middle, 1, Fade(Interface.theme.inputBackground, 0.7))
        if let land = around?.land.size, let home {
            // The region's own land, whose cities are real. From a corner of nine, it goes on past the map.
            let (left, top) = (middle.x - Float(land.column(of: home)) * middle.width, middle.y - Float(land.row(of: home)) * middle.height)
            let (right, bottom) = (left + middle.width * Float(land.across), top + middle.height * Float(land.across))
            let line = Fade(Interface.theme.inputBackground, 0.7)
            let (from, to) = (Vector2(x: max(left, map.x), y: max(top, map.y)), Vector2(x: min(right, map.x + map.width), y: min(bottom, map.y + map.height)))
            if left >= map.x { DrawLineEx(Vector2(x: left, y: from.y), Vector2(x: left, y: to.y), 2, line) }
            if right <= map.x + map.width + 1 { DrawLineEx(Vector2(x: to.x, y: from.y), to, 2, line) }
            if top >= map.y { DrawLineEx(Vector2(x: from.x, y: top), Vector2(x: to.x, y: top), 2, line) }
            if bottom <= map.y + map.height + 1 { DrawLineEx(Vector2(x: from.x, y: to.y), to, 2, line) }
        }
        let pointer = Interface.pointer
        for place in places {
            let bounds = bounds(of: place.name)
            MapLabel.outline(bounds, isChosen: place == chosen, isHovered: hasPointer && CheckCollisionPointRec(pointer, bounds))
            // The view's own ring goes around this, and is hard to see on the land without a light edge inside it.
            if view.focusedControl == place.name {
                let inset: Float = place == chosen ? 3 : 0
                DrawRectangleLinesEx(Rectangle(x: bounds.x + inset, y: bounds.y + inset, width: bounds.width - inset * 2, height: bounds.height - inset * 2), 3, Interface.theme.inputBackground)
            }
            drawLabel(of: place, in: bounds)
        }
        MapLabel.draw([(view.text(named: "city") ?? "", MapLabel.nameSize, Interface.theme.accent)], in: middle, isAtTop: true)
    }

    private func drawLabel(of place: Place, in bounds: Rectangle) {
        let name = view.text(named: place.name) ?? ""
        guard let neighbour = neighbour(place) else {
            return MapLabel.draw([(name, MapLabel.lineSize, Interface.theme.secondaryText)], in: bounds, isAtTop: false)
        }
        let found = regionCity(at: place)
        var (lines, hasDeal) = (MapLabel.lines(name: name, mayor: found?.mayor, people: neighbour.people, width: Self.labelWidth, isNarrow: true), false)
        if case .side(let side) = place {
            hasDeal = isDealing(side)
            // An offer takes the place of its people, who are below, so more of the town shows.
            if isAsking(side), let last = lines.indices.last, neighbour.people != nil { lines[last] = (gameText.string(NeighbourText.offerMark), MapLabel.lineSize, Interface.theme.accent) }
        }
        MapLabel.draw(lines, in: bounds, isAtTop: true, isHere: found?.sight?.mayor?.isHere == true, hasBolt: hasDeal)
    }
}
