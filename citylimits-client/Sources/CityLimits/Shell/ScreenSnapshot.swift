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
        case mainMenu, play, editor, region, solo, host
    }

    /// Controls the game draws around the map rather than in a window, such as the tools.
    struct Panel: Equatable {
        let name: String
        let controls: [ControlSnapshot]
    }

    var session: Session
    var width: Int
    var height: Int
    /// Back to front, as Hudini's manager has them.
    var windows: [WindowSnapshot] = []
    var panels: [Panel] = []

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
        .object([
            ("version", .int(Self.version)),
            ("frame", .int(frame)),
            ("session", .string(session.rawValue)),
            ("width", .int(width)),
            ("height", .int(height)),
            ("windows", .array(windows.map(Self.json))),
            ("panels", .array(panels.map { .object([("name", .string($0.name)), ("controls", .array($0.controls.map(Self.json)))]) })),
        ])
    }

    private static func json(_ window: WindowSnapshot) -> JSON {
        .object(
            [("title", .string(window.title))] + json(window.bounds) + [
                ("front", .bool(window.isFront)),
                ("minimized", .bool(window.isMinimized)),
                ("modal", .bool(window.isModal)),
                ("controls", .array(window.controls.map(json))),
            ])
    }

    // What a control doesn't have is left out, and its four flags are always there.
    private static func json(_ control: ControlSnapshot) -> JSON {
        var fields: [(key: String, value: JSON)] = [("name", .string(control.name)), ("kind", .string(control.kind.rawValue))]
        fields += json(control.bounds)
        if let text = control.text { fields.append(("text", .string(text))) }
        if let value = control.value, value.isFinite { fields.append(("value", .number(String(value)))) }
        if let count = control.rowCount {
            fields.append(("rows", .array(control.rows.map(JSON.string))))
            fields.append(("rowCount", .int(count)))
        }
        if let row = control.selectedRow { fields.append(("selectedRow", .int(row))) }
        fields += [
            ("shown", .bool(control.isShown)),
            ("disabled", .bool(control.isDisabled)),
            ("selected", .bool(control.isSelected)),
            ("focused", .bool(control.isFocused)),
        ]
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
