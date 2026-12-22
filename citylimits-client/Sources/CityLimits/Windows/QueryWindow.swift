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
    private static let rows = 5

    let frame: WindowFrame
    private let view = Interface.view("query", fallbackSize: Vector2(x: 340, y: 136))
    private let city: CitySimulation
    private var query: CityQuery?

    /// The window about places in `city`. Call after `InitWindow`.
    init(city: CitySimulation) {
        self.city = city
        frame = WindowFrame(view: view, title: gameText.string(QueryText.title))
    }

    /// Opens it on what's built at a tile, or turns it to that when it's open. Bare land leaves it
    /// as it is.
    func open(_ x: Int, _ y: Int, in windows: WindowManager) {
        guard let found = CityQuery(city, x, y) else { return }
        show(found)
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in closeOrMinimize(event, frame, in: windows) }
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
        let room = view.bounds(named: "name", at: .zero)?.width ?? 0
        // A mod's name can be longer than the window.
        view.setText(Interface.shortened(words.name, size: Interface.theme.textSizes.body, to: room), named: "name")
        view.setText(words.condition ?? "", named: "condition")
        for index in 0..<Self.rows {
            let row = words.rows.indices.contains(index) ? words.rows[index] : nil
            view.setText(row?.label ?? "", named: "label\(index + 1)")
            view.setText(row?.value ?? "", named: "value\(index + 1)")
        }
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
