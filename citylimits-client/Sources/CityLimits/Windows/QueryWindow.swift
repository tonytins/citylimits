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
    private static let mostRows = 13
    // The document's rows are 18 pixels apart from the first, and the window ends below the last,
    // or below what's under the picture.
    private static let firstRow: Float = 34
    private static let rowHeight: Float = 18
    private static let margin: Float = 10

    let frame: WindowFrame
    private let view = Interface.view("query", fallbackSize: Vector2(x: 340, y: 320))
    private let city: CitySimulation
    private var query: CityQuery?
    /// Told when the player asks for the budget.
    var onBudget: (() -> Void)?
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
            if case .view(.pressed(control: "budget")) = event { onBudget?() }
            if case .view(.pressed(control: "backOut")) = event, let query { onBackOut?(query.x, query.y) }
            closeOrMinimize(event, frame, in: windows)
        }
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
        self.query = query
        let words = gameText.words(for: query, in: city)
        set(words.name, on: "name")
        view.setText(words.condition ?? "", named: "condition")
        for index in 0..<Self.mostRows {
            let row = words.rows.indices.contains(index) ? words.rows[index] : nil
            // A mod's words can be wider than the game's.
            set(row?.label ?? "", on: "label\(index + 1)")
            set(row?.value ?? "", on: "value\(index + 1)")
        }
        view.setHidden(!words.isInBudget, named: "budget")
        let hasDeal = if case .building(_, .some) = query.details { true } else { false }
        // The editor makes no deals.
        let canBackOut = hasDeal && onBackOut != nil && !city.builder.buildsForFree
        view.setHidden(!canBackOut, named: "backOut")
        let underPicture = (view.bounds(named: canBackOut ? "backOut" : words.isInBudget ? "budget" : "condition", at: .zero)).map { $0.y + $0.height } ?? 0
        let underRows = Self.firstRow + Float(words.rows.count) * Self.rowHeight
        var bottom = max(underPicture, underRows)
        if var place = view.bounds(named: "description", at: .zero) {
            let lines = words.description.map {
                Interface.theme.wrappedLines(for: $0, size: Interface.theme.textSizes.body, maximumWidth: Int(place.width))
            } ?? []
            place.y = bottom + Self.margin
            place.height = Float(lines.count) * Self.rowHeight
            view.setBounds(place, named: "description")
            view.setText(lines.joined(separator: "\n"), named: "description")
            if !lines.isEmpty { bottom = place.y + place.height }
        }
        view.setWindowSize(Vector2(x: view.windowSize.x, y: bottom + Self.margin))
    }

    // Shortened to its place, as a mod's words can be too long for it.
    private func set(_ text: String, on name: String) {
        let room = view.bounds(named: name, at: .zero)?.width ?? 0
        let theme = name.hasPrefix("label") ? Interface.theme : Interface.boldTheme
        view.setText(Interface.shortened(text, size: theme.textSizes.body, to: room, theme: theme), named: name)
    }

    /// Draws the window, with the place as `map` draws it.
    func draw(in window: Rectangle, map: MapRenderer, fireFrame: Int) {
        frame.draw(in: window)
        let content = WindowFrame.content(in: window)
        guard let query, let picture = view.bounds(named: "picture", at: Vector2(x: content.x, y: content.y)) else { return }
        map.drawBuilding(query, in: picture, fireFrame: fireFrame)
        DrawRectangleLinesEx(picture, 1, Interface.theme.border)
    }
}
