import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// What the city has built at a place and how it's doing (`Interface/query.uix`). It stays open
/// beside the map, up to date with the city, until what it's about is gone.
@MainActor
final class QueryWindow {
    // Out of the middle, where what was clicked usually is.
    private static let start = Vector2(x: 16, y: 16)
    private static let mostRows = 15
    // The readings are 18 pixels apart, with a line between the building's own and what's around it.
    private static let rowHeight: Float = 18
    private static let ruleHeight: Float = 9
    private static let panelPadding: Float = 8
    private static let gap: Float = 10
    private static let margin: Float = 12

    let frame: WindowFrame
    private let view = Interface.view("query", fallbackSize: Vector2(x: 340, y: 254))
    private let city: CitySimulation
    private var query: CityQuery?
    /// Told when the player asks for the budget, and whether the place earns rather than costs.
    var onBudget: ((_ earns: Bool) -> Void)?
    /// Told when the player backs out of the deal the building at a tile stands by. The button is there
    /// only when this is set.
    var onBackOut: ((_ x: Int, _ y: Int) -> Void)?

    /// The window about places in `city`. Call after `InitWindow`.
    init(city: CitySimulation) {
        self.city = city
        frame = Interface.frame(view, title: gameText.string(QueryText.title))
        view.setText(gameText.string(QueryText.backOut), named: "backOut")
    }

    /// Opens it on what's built at a tile, or turns it to that when it's open. Bare land leaves it
    /// as it is.
    func open(_ x: Int, _ y: Int, in windows: WindowManager) {
        guard let found = CityQuery(city, x, y) else { return }
        show(found)
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: "budget")) = event { onBudget?(earns) }
            if case .view(.pressed(control: "backOut")) = event, let query { onBackOut?(query.x, query.y) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    private var earns: Bool {
        if case .building(let money?, _, _, _)? = query?.details { money > 0 } else { false }
    }

    /// Reads the place again, and closes once there's nothing there, or something else.
    func refresh(in windows: WindowManager) {
        guard let query else { return }
        guard let now = CityQuery(city, query.x, query.y), now.isSameBuilding(as: query) else {
            windows.close(frame)
            return
        }
        if now != query { show(now) }
    }

    private func show(_ query: CityQuery) {
        // What it says is cut and wrapped to fit, so it's all done again.
        Interface.whenResized(view, "query") { [weak self] _ in if let query = self?.query { self?.show(query) } }
        self.query = query
        let words = gameText.words(for: query, in: city)
        view.setText(fitted(words.name, to: "name", size: Interface.theme.textSizes.largeTitle, theme: Interface.boldTheme), named: "name")
        view.setText(words.condition ?? "", named: "condition")
        view.setHidden(!words.isInBudget, named: "budget")
        let hasDeal = if case .building(_, .some, _, _) = query.details { true } else { false }
        // The editor makes no deals.
        let canBackOut = hasDeal && onBackOut != nil && !city.builder.buildsForFree
        view.setHidden(!canBackOut, named: "backOut")
        let underPicture = (view.bounds(named: canBackOut ? "backOut" : words.isInBudget ? "budget" : "condition", at: .zero)).map { $0.y + $0.height } ?? 0
        let lines = words.description.map {
            Interface.theme.wrappedLines(for: $0, size: Interface.theme.textSizes.body, maximumWidth: Int(view.windowSize.x - Self.margin * 2))
        } ?? []
        layOut(underReadings: place(words.rows, over: words.surroundings), underPicture: underPicture, description: lines)
    }

    // Fills the readings from the top down, and returns where the last of them ends.
    private func place(_ own: [GameText.QueryWords.Row], over surroundings: [GameText.QueryWords.Row]) -> Float {
        var y = (view.bounds(named: "panel", at: .zero)?.y ?? 0) + Self.panelPadding
        for index in 0..<Self.mostRows {
            let isOwn = own.indices.contains(index)
            let row = isOwn ? own[index] : surroundings.indices.contains(index - own.count) ? surroundings[index - own.count] : nil
            if index == own.count, var rule = view.bounds(named: "rule", at: .zero) {
                rule.y = y + 1
                view.setBounds(rule, named: "rule")
                view.setHidden(own.isEmpty, named: "rule")
                if !own.isEmpty { y += Self.ruleHeight }
            }
            let (label, value) = ("label\(index + 1)", "value\(index + 1)")
            for name in [label, value, value + "Warning"] {
                guard var place = view.bounds(named: name, at: .zero) else { continue }
                place.y = y
                view.setBounds(place, named: name)
            }
            // A mod's words can be wider than the game's.
            view.setText(fitted(row?.label ?? "", to: label, theme: Interface.theme), named: label)
            view.show(fitted(row?.value ?? "", to: value, theme: Interface.boldTheme), named: value, warning: row?.isProblem ?? false)
            if row != nil { y += Self.rowHeight }
        }
        return y - Self.rowHeight + Float(Interface.theme.textSizes.body)
    }

    // The panel reaches down to the window's margin, or to the description when there's one.
    private func layOut(underReadings: Float, underPicture: Float, description lines: [String]) {
        guard var panel = view.bounds(named: "panel", at: .zero), var words = view.bounds(named: "description", at: .zero) else { return }
        words.height = Float(lines.count) * Self.rowHeight
        let described = lines.isEmpty ? 0 : words.height + Self.gap
        let bottom = max(underReadings + Self.panelPadding, underPicture)
        view.setWindowSize(Vector2(x: view.windowSize.x, y: bottom + described + Self.margin))
        panel.height = view.windowSize.y - Self.margin - described - panel.y
        words.y = panel.y + panel.height + Self.gap
        view.setBounds(panel, named: "panel")
        view.setBounds(words, named: "description")
        view.setText(lines.joined(separator: "\n"), named: "description")
    }

    // Shortened to its place, as a mod's words can be too long for it.
    private func fitted(_ text: String, to name: String, size: Int = Interface.theme.textSizes.body, theme: InterfaceTheme) -> String {
        Interface.shortened(text, size: size, to: view.bounds(named: name, at: .zero)?.width ?? 0, theme: theme)
    }

    /// Draws the window, with the place as `map` draws it.
    func draw(in window: Rectangle, map: MapRenderer, fireFrame: Int) {
        frame.draw(in: window)
        if !view.isHidden(named: "rule") { view.fill("rule", with: Interface.theme.border, in: window) }
        let content = WindowFrame.content(in: window)
        guard let query, let picture = view.bounds(named: "picture", at: Vector2(x: content.x, y: content.y)) else { return }
        map.drawBuilding(query, in: picture, fireFrame: fireFrame)
        DrawRectangleLinesEx(picture, 1, Interface.theme.border)
    }
}
