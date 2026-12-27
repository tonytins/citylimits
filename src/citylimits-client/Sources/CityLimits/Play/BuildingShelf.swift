import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// A kind of building, with a tab of its own on the shelf. The tabs are in the order they're listed here, with the
/// public services mods add after the game's own.
enum ShelfTab: Hashable {
    case all, power, safety
    /// The buildings of a public service, by its id.
    case service(String)
    case leisure, ports
    /// Rewards that are part of no service.
    case landmarks
    /// Everything else for sale.
    case other

    /// The tabs a city has something for, each with its tools, and All, which has every one.
    static func all(in definitions: CityDefinitions) -> [(tab: ShelfTab, tools: [PaletteTool])] {
        let tools = ToolGroup.buildings.tools(definitions)
        let kinds: [ShelfTab] = [.power, .safety] + definitions.publicServices.map { .service($0.id) } + [.leisure, .ports, .landmarks, .other]
        let sorted = kinds.map { kind in (tab: kind, tools: tools.filter { $0.shelfTab(definitions) == kind }) }.filter { !$0.tools.isEmpty }
        return [(.all, sorted.flatMap(\.tools))] + sorted
    }

    /// Its name in the screen's snapshot.
    var snapshotName: String {
        switch self {
        case .service(let id): "tab.service.\(id)"
        default: "tab.\(self)"
        }
    }

    func title(_ definitions: CityDefinitions) -> String {
        switch self {
        case .all: gameText.string(ToolText.allBuildings)
        case .power: gameText.string(ToolText.powerGroup)
        case .safety: gameText.string(ToolText.safetyGroup)
        case .service(let id): GameText.headlineCase(definitions.publicService(id)?.name ?? id)
        case .leisure: gameText.string(ToolText.leisureGroup)
        case .ports: gameText.string(ToolText.portsGroup)
        case .landmarks: gameText.string(ToolText.landmarks)
        case .other: gameText.string(ToolText.otherBuildings)
        }
    }
}

/// How a city stands with what can be placed in it, which the shelf asks about as it's drawn.
struct ToolStanding {
    /// Whether something has yet to be unlocked, by its name.
    var isLocked: (_ name: String) -> Bool = { _ in false }
    /// Whether something is a reward the city has placed, by the same name. There's one to a city.
    var isPlaced: (_ name: String) -> Bool = { _ in false }
    /// What it takes to unlock something, and how the city stands, in a line or more.
    var needs: (_ name: String) -> [String] = { _ in [] }
    /// The share of the city's residents a public service reaches, in percent.
    var cover: (_ service: String) -> Int = { _ in 0 }

    func isLocked(_ tool: PaletteTool) -> Bool { tool.unlockName.map(isLocked) == true }

    /// Whether there's none of it to place, now or any more.
    func isOut(_ tool: PaletteTool) -> Bool { isLocked(tool) || tool.unlockName.map(isPlaced) == true }
}

/// Every building there is to place, on a shelf over the bar and beside the mini map: a tab for each kind, and a
/// card for each building with its picture and price. It stays open until it's closed, and opens again at the tab
/// it was left at.
@MainActor
final class BuildingShelf {
    /// What a press on it asks for.
    enum Press { case tool(PaletteTool), close }

    private static let fontSize = 13
    private static let tabPadding: Float = 9
    private static let widestTab: Float = 140
    private static let pictureSize: Float = 48
    // From the edge of the screen.
    private static let margin: Float = 8

    private let pictures: ToolPictures
    private let definitions: CityDefinitions
    private let tabs: [(tab: ShelfTab, tools: [PaletteTool])]
    private var chosen = 0
    private var firstTab = 0
    // The row in view, and what's left of the wheel's turn towards the next, which a trackpad gives in small parts.
    private var row = 0
    private var turned: Float = 0
    private var isPulling = false

    var standing = ToolStanding()
    /// Where it has to end, short of the mini map.
    var end: () -> Float = { Interface.screen.x }

    init(pictures: ToolPictures, definitions: CityDefinitions) {
        (self.pictures, self.definitions) = (pictures, definitions)
        tabs = ShelfTab.all(in: definitions)
    }

    /// The tab that's open.
    var tab: ShelfTab { tabs[chosen].tab }

    /// Opens a tab, or the first when there's no such one.
    func show(_ tab: ShelfTab) {
        chosen = tabs.firstIndex { $0.tab == tab } ?? 0
        (firstTab, row, turned) = (chosen, 0, 0)
    }

    private func title(_ index: Int) -> String {
        Interface.shortened(tabs[index].tab.title(definitions), size: Self.fontSize, to: Self.widestTab, theme: Interface.boldTheme)
    }

    // Its bottom is at `bottom`, over the bar's buttons.
    private func layout(bottom: Float) -> ShelfLayout {
        let widths = tabs.indices.map { Float(Interface.boldTheme.textWidth(of: title($0), size: Self.fontSize)).rounded(.up) + Self.tabPadding * 2 }
        return ShelfLayout(
            tabs: widths, from: firstTab, cards: tabs[chosen].tools.count, most: tabs[0].tools.count, row: row,
            left: Self.margin, right: end(), middle: Interface.screen.x / 2, bottom: bottom)
    }

    func bounds(bottom: Float) -> Rectangle { layout(bottom: bottom).bounds }

    // MARK: Input

    func press(at point: Vector2, bottom: Float) -> Press? {
        let layout = layout(bottom: bottom)
        func isOn(_ bounds: Rectangle) -> Bool { CheckCollisionPointRec(point, bounds) }
        if isOn(layout.close) { return .close }
        if let grip = layout.grip, isOn(grip) {
            isPulling = true
            pull(to: point.y, layout)
        } else if let arrows = layout.arrows, isOn(arrows.back) || isOn(arrows.forward) {
            firstTab = max(0, layout.firstTab + (isOn(arrows.back) ? -1 : layout.hasMoreTabs ? 1 : 0))
        } else if let tab = layout.tabs.first(where: { isOn($0.bounds) }) {
            (chosen, firstTab, row, turned) = (tab.index, layout.firstTab, 0, 0)
        } else if let card = layout.cards.first(where: { isOn($0.bounds) }) {
            return .tool(tabs[chosen].tools[card.index])
        }
        return nil
    }

    /// Goes on with a pull of the scroll bar, until the button is let go.
    func update(pointer: Vector2, bottom: Float) {
        guard isPulling else { return }
        isPulling = IsMouseButtonDown(.left)
        if isPulling { pull(to: pointer.y, layout(bottom: bottom)) }
    }

    private func pull(to y: Float, _ layout: ShelfLayout) { (row, turned) = (layout.row(at: y), 0) }

    /// Moves a row for each notch of the wheel.
    func scroll(by wheel: Float, bottom: Float) {
        let layout = layout(bottom: bottom)
        turned -= wheel
        let rows = Int(turned)
        guard rows != 0 else { return }
        turned -= Float(rows)
        row = min(max(layout.row + rows, 0), layout.rows - 1)
    }

    // MARK: Snapshot

    func snapshot(bottom: Float, held: PaletteTool?) -> [ControlSnapshot] {
        let layout = layout(bottom: bottom), scale = Interface.scale
        func button(_ name: String, _ bounds: Rectangle, _ text: String? = nil, isDisabled: Bool = false, isSelected: Bool = false) -> ControlSnapshot {
            ControlSnapshot(name: name, kind: .button, bounds: scale.pixels(under: bounds), text: text, isDisabled: isDisabled, isSelected: isSelected)
        }
        var controls = layout.tabs.map { index, bounds in
            button(tabs[index].tab.snapshotName, bounds, tabs[index].tab.title(definitions), isSelected: index == chosen)
        }
        if let arrows = layout.arrows {
            controls.append(button("tabsBack", arrows.back, isDisabled: layout.firstTab == 0))
            controls.append(button("tabsForward", arrows.forward, isDisabled: !layout.hasMoreTabs))
        }
        controls.append(button("closeShelf", layout.close))
        // A card in another row has no place, and is scrolled away.
        let places = Dictionary(uniqueKeysWithValues: layout.cards)
        controls += tabs[chosen].tools.enumerated().map { index, tool in
            guard let place = places[index] else {
                let away = Rectangle(x: layout.bounds.x, y: layout.bounds.y, width: 0, height: 0)
                return ControlSnapshot(
                    name: tool.snapshotName, kind: .button, bounds: scale.pixels(under: Rectangle(x: away.x, y: away.y, width: ShelfLayout.card.x, height: ShelfLayout.card.y)),
                    visibleBounds: scale.pixels(under: away), text: tool.heading(definitions), isDisabled: standing.isOut(tool), isSelected: tool == held)
            }
            return button(tool.snapshotName, place, tool.heading(definitions), isDisabled: standing.isOut(tool), isSelected: tool == held)
        }
        return controls
    }

    // MARK: Drawing

    /// Draws it, with the pointer where it is, or nil while something is over it.
    func draw(pointer: Vector2?, bottom: Float, held: PaletteTool?) {
        let layout = layout(bottom: bottom), theme = Interface.theme
        func isOn(_ bounds: Rectangle) -> Bool { pointer.map { CheckCollisionPointRec($0, bounds) } == true }
        theme.fillRectangle(layout.bounds, theme.panel)
        theme.outlineRectangle(layout.bounds, theme.border)
        for (index, bounds) in layout.tabs { drawTab(index, in: bounds, isHovered: isOn(bounds)) }
        if let arrows = layout.arrows {
            drawMark([(2, -4), (-2, 0), (2, 4)], in: arrows.back, isHovered: isOn(arrows.back), isDisabled: layout.firstTab == 0)
            drawMark([(-2, -4), (2, 0), (-2, 4)], in: arrows.forward, isHovered: isOn(arrows.forward), isDisabled: !layout.hasMoreTabs)
        }
        for cross: [(Float, Float)] in [[(-4, -4), (4, 4)], [(-4, 4), (4, -4)]] { drawMark(cross, in: layout.close, isHovered: isOn(layout.close)) }
        for (index, bounds) in layout.cards {
            let tool = tabs[chosen].tools[index]
            draw(tool, in: bounds, isHovered: isOn(bounds), isHeld: tool == held)
        }
        if let track = layout.track, let thumb = layout.thumb {
            theme.fillRectangle(track, theme.border)
            theme.fillRectangle(thumb, theme.accent)
        }

        if let card = layout.cards.first(where: { isOn($0.bounds) }) {
            HoverText.draw(words(for: tabs[chosen].tools[card.index]), over: card.bounds, top: layout.bounds.y)
        } else if let tab = layout.tabs.first(where: { isOn($0.bounds) }), let reach = reach(of: tabs[tab.index].tab) {
            HoverText.draw([reach], over: tab.bounds, top: layout.bounds.y)
        }
    }

    // What a building is, what its service reaches, and why there's none to place.
    private func words(for tool: PaletteTool) -> [String] {
        let needs = standing.isOut(tool) ? tool.unlockName.map(standing.needs) ?? [] : []
        // What a locked one needs starts with its name.
        if standing.isLocked(tool), !needs.isEmpty { return needs }
        return [tool.heading(definitions), reach(of: tool.shelfTab(definitions)) ?? ""] + needs
    }

    private func reach(of tab: ShelfTab?) -> String? {
        guard case .service(let id)? = tab, let service = definitions.publicService(id) else { return nil }
        return gameText.string(ToolText.serviceReaches, service.name, standing.cover(id))
    }

    private func drawTab(_ index: Int, in bounds: Rectangle, isHovered: Bool) {
        let theme = Interface.theme, isChosen = index == chosen
        if isChosen || isHovered { theme.fillRectangle(bounds, isChosen ? theme.accent : theme.selectedItem) }
        drawText(title(index), in: bounds, color: isChosen ? Palette.onAccent : theme.text)
    }

    // A line through points around the middle of a button. The font has no arrows.
    private func drawMark(_ points: [(x: Float, y: Float)], in bounds: Rectangle, isHovered: Bool, isDisabled: Bool = false) {
        let theme = Interface.theme, color = isDisabled ? theme.border : isHovered ? theme.accent : theme.text
        let middle = Vector2(x: bounds.x + bounds.width / 2, y: bounds.y + bounds.height / 2)
        let places = points.map { Vector2(x: middle.x + $0.x, y: middle.y + $0.y) }
        for (start, end) in zip(places, places.dropFirst()) { DrawLineEx(start, end, 2, color) }
        for place in places { DrawCircleV(place, 1, color) }
    }

    private func drawText(_ text: String, in bounds: Rectangle, color: Color) {
        let bold = Interface.boldTheme, x = bounds.x + (bounds.width - Float(bold.textWidth(of: text, size: Self.fontSize))) / 2
        bold.drawText(text, x: Int(x.rounded()), y: Int(bounds.y + (bounds.height - Float(Self.fontSize)) / 2), size: Self.fontSize, color: color)
    }

    private func draw(_ tool: PaletteTool, in card: Rectangle, isHovered: Bool, isHeld: Bool) {
        let theme = Interface.theme, isOut = standing.isOut(tool), ground = isHeld || isHovered && !isOut ? theme.selectedItem : theme.inputBackground
        theme.fillRectangle(card, ground)
        theme.outlineRectangle(card, isHeld ? theme.accent : theme.border, thickness: isHeld ? 2 : 1)
        let area = Rectangle(x: card.x + (card.width - Self.pictureSize) / 2, y: card.y + 4, width: Self.pictureSize, height: Self.pictureSize)
        let picture = pictures.place(tool, in: area)
        pictures.draw(tool, in: picture, isHeld: isHeld)
        if isOut { DrawRectangleRec(picture, Fade(ground, 0.65)) }
        if standing.isLocked(tool) { Padlock.draw(onCornerOf: area) }
        let price = Rectangle(x: card.x, y: area.y + area.height + 1, width: card.width, height: card.height - area.height - 7)
        drawText(GameText.headlineCase(tool.price(definitions)), in: price, color: isOut ? theme.secondaryText : theme.text)
    }
}
