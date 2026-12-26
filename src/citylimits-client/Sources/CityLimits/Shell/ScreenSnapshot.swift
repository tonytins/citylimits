import CityLimitsCore
import Foundation
import Hudini
import Raylib

/// What the screen shows at one moment: the session, its windows, and the panels around the map,
/// each control with its name, kind, place on the screen, and state. The `CITYLIMITS_UI_SNAPSHOT`
/// switch writes it as JSON, for a script or an agent checking the game under a virtual display,
/// which reads where things are here and clicks them as a person would. The game never reads it.
struct ScreenSnapshot: Equatable {
    /// The JSON's version, which moves only for a change older readers can't safely skip. A reader
    /// skips keys it doesn't know.
    static let version = 1

    /// Which session is on the screen.
    enum Session: String {
        case mainMenu, land, play, editor, region, host
    }

    /// Controls the game draws around the map rather than in a window, such as the tools.
    struct Panel: Equatable {
        let name: String
        let controls: [ControlSnapshot]
    }

    /// The city's map as the camera shows it. A tile's corner on the screen is `origin` plus its
    /// column and row times `tileSize`, so a check can click any tile it knows the place of.
    struct MapView: Equatable {
        /// How many tiles the map has across and down.
        var columns: Int
        var rows: Int
        /// How many pixels across a tile takes on the screen, at the camera's zoom.
        var tileSize: Float
        /// Where the corner of tile 0, 0 is on the screen, which may be off it.
        var originX: Float
        var originY: Float
        /// The part of the screen the map has, above the tools and the bar. Windows and the mini
        /// map may still cover some of it.
        var area: Rectangle

        /// The tiles in `area`, whole or in part.
        var visible: (x: Int, y: Int, width: Int, height: Int) {
            guard tileSize > 0, tileSize.isFinite else { return (0, 0, 0, 0) }
            func range(_ start: Float, _ length: Float, _ origin: Float, _ count: Int) -> (Int, Int) {
                let first = min(max(Int(((start - origin) / tileSize).rounded(.down)), 0), count)
                let end = min(max(Int(((start + length - origin) / tileSize).rounded(.up)), 0), count)
                return (first, max(0, end - first))
            }
            let (x, width) = range(area.x, area.width, originX, columns)
            let (y, height) = range(area.y, area.height, originY, rows)
            return (x, y, width, height)
        }
    }

    /// A line on the news ticker. Lines scroll on all the time, so where one is isn't kept: a
    /// snapshot that moved with them would change every frame.
    struct TickerLine: Equatable {
        let text: String
        let kind: String
        /// Whether a click on it opens something, as an ordinance's or a neighbour's does.
        let isLink: Bool
    }

    var session: Session
    var width: Int
    var height: Int
    /// Back to front, as Hudini's manager has them.
    var windows: [WindowSnapshot] = []
    var panels: [Panel] = []
    /// The city's map, when one is on the screen.
    var map: MapView?
    /// The lines on the ticker now, from left to right, when it's on the screen.
    var ticker: [TickerLine]?

    /// A snapshot of the screen as it is now, at the window's size.
    @MainActor
    init(session: Session, windows: [WindowSnapshot] = [], panels: [Panel] = []) {
        self.init(session: session, width: Int(GetScreenWidth()), height: Int(GetScreenHeight()), windows: windows, panels: panels)
    }

    init(session: Session, width: Int, height: Int, windows: [WindowSnapshot] = [], panels: [Panel] = []) {
        (self.session, self.width, self.height, self.windows, self.panels) = (session, width, height, windows, panels)
    }

    /// The snapshot as JSON, as the switch writes it, numbered with the frame it was taken in.
    func json(frame: Int) -> JSON {
        var fields: [(key: String, value: JSON)] = [
            ("version", .int(Self.version)),
            ("frame", .int(frame)),
            ("session", .string(session.rawValue)),
            ("width", .int(width)),
            ("height", .int(height)),
            ("windows", .array(windows.map(Self.json))),
            ("panels", .array(panels.map { .object([("name", .string($0.name)), ("controls", .array($0.controls.map(Self.json)))]) })),
        ]
        if let map { fields.append(("map", Self.json(map))) }
        if let ticker {
            fields.append(("ticker", .array(ticker.map { .object([("text", .string($0.text)), ("kind", .string($0.kind)), ("link", .bool($0.isLink))]) })))
        }
        return .object(fields)
    }

    private static func json(_ map: MapView) -> JSON {
        let visible = map.visible
        return .object(
            [
                ("columns", .int(map.columns)), ("rows", .int(map.rows)),
                ("tileSize", number(map.tileSize)), ("originX", number(map.originX)), ("originY", number(map.originY)),
            ] + json(map.area) + [
                ("visible", .object([("x", .int(visible.x)), ("y", .int(visible.y)), ("width", .int(visible.width)), ("height", .int(visible.height))])),
            ])
    }

    // A tile is a few pixels across at the furthest zoom, so the map keeps its fractions.
    private static func number(_ value: Float) -> JSON { value.isFinite ? .number(String(value)) : .int(0) }

    private static func json(_ window: WindowSnapshot) -> JSON {
        var fields: [(key: String, value: JSON)] = [("title", .string(window.title))]
        fields += json(window.bounds)
        fields += [
            ("front", .bool(window.isFront)),
            ("minimized", .bool(window.isMinimized)),
            ("modal", .bool(window.isModal)),
        ]
        if let parent = window.parentIndex { fields.append(("over", .int(parent))) }
        fields.append(("controls", .array(window.controls.map(json))))
        return .object(fields)
    }

    // What a control doesn't have is left out, and its four flags are always there.
    private static func json(_ control: ControlSnapshot) -> JSON {
        var fields: [(key: String, value: JSON)] = [("name", .string(control.name)), ("kind", .string(control.kind.rawValue))]
        // What's cut off by a scrolling page can't be clicked, so its place is the part in view.
        let isAway = control.visibleBounds.height <= 0 && control.bounds.height > 0
        fields += json(isAway ? control.bounds : control.visibleBounds)
        if let text = control.text { fields.append(("text", .string(text))) }
        if let value = control.value, value.isFinite { fields.append(("value", number(value))) }
        if let count = control.rowCount {
            fields.append(("rows", .array(control.rows.map(JSON.string))))
            fields.append(("rowCount", .int(count)))
            fields.append(("visibleRows", .array(control.visibleRows.map { .object([("index", .int($0.index)), ("text", .string($0.text))] + json($0.bounds)) })))
        }
        if let row = control.selectedRow { fields.append(("selectedRow", .int(row))) }
        fields += [
            ("shown", .bool(control.isShown)),
            ("disabled", .bool(control.isDisabled)),
            ("selected", .bool(control.isSelected)),
            ("focused", .bool(control.isFocused)),
        ]
        if isAway { fields.append(("scrolledAway", .bool(true))) }
        return .object(fields)
    }

    // In whole pixels, which is all a click needs.
    private static func json(_ bounds: Rectangle) -> [(key: String, value: JSON)] {
        func pixels(_ value: Float) -> JSON { value.isFinite ? .int(Int(value.rounded())) : .int(0) }
        return [("x", pixels(bounds.x)), ("y", pixels(bounds.y)), ("width", pixels(bounds.width)), ("height", pixels(bounds.height))]
    }
}

/// Writes the screen's snapshot to a file each frame it has changed, for `CITYLIMITS_UI_SNAPSHOT`.
/// The file is replaced whole, so a reader never sees half of one. A file that can't be written is
/// said once, until one can, and the game goes on.
@MainActor
final class ScreenRecorder {
    private let file: URL
    private var frame = 0
    private var last: ScreenSnapshot?
    private var isFailing = false

    init(file: URL) { self.file = file }

    /// Counts a frame, and writes the snapshot `take` makes when it differs from the last written.
    /// Call once a frame, after the session has handled its input.
    func record(_ take: () -> ScreenSnapshot) {
        frame += 1
        let snapshot = take()
        guard snapshot != last else { return }
        do {
            try Data(snapshot.json(frame: frame).text().utf8).write(to: file, options: .atomic)
            last = snapshot
            isFailing = false
        } catch {
            if !isFailing { warn("The screen's snapshot couldn't be written to \(file.path): \(error.localizedDescription)") }
            isFailing = true
        }
    }
}
