import CityLimitsCore
import Foundation
import Hudini
import Raylib
import Testing

@testable import CityLimits

/// The screen's snapshot as `CITYLIMITS_UI_SNAPSHOT` writes it, and when it's written.
@MainActor
struct ScreenSnapshotTests {
    private static let ok = ControlSnapshot(
        name: "ok", kind: .button, bounds: Rectangle(x: 310.4, y: 220.6, width: 60, height: 20), text: "OK", isSelected: true)
    private static let budget = WindowSnapshot(
        title: "Budget", bounds: Rectangle(x: 300, y: 180, width: 200, height: 130), isFront: true, controls: [ok])

    private static func screen(_ windows: [WindowSnapshot] = [budget]) -> ScreenSnapshot {
        ScreenSnapshot(
            session: .play, width: 1280, height: 720, windows: windows,
            panels: [ScreenSnapshot.Panel(name: "tools", controls: [ControlSnapshot(name: "road", kind: .button, bounds: Rectangle(x: 0, y: 690, width: 30, height: 30))])])
    }

    private static func flags(shown: Bool = true, selected: Bool = false) -> [(key: String, value: JSON)] {
        [("shown", .bool(shown)), ("disabled", .bool(false)), ("selected", .bool(selected)), ("focused", .bool(false))]
    }

    @Test func itSaysTheSessionItsWindowsAndItsPanelsInWholePixels() {
        let json = Self.screen().json(frame: 42)

        let ok: JSON = .object(
            [("name", .string("ok")), ("kind", .string("button")), ("x", .int(310)), ("y", .int(221)), ("width", .int(60)), ("height", .int(20)),
             ("text", .string("OK"))] + Self.flags(selected: true))
        let road: JSON = .object(
            [("name", .string("road")), ("kind", .string("button")), ("x", .int(0)), ("y", .int(690)), ("width", .int(30)), ("height", .int(30))]
                + Self.flags())
        #expect(json == .object([
            ("version", .int(1)),
            ("frame", .int(42)),
            ("session", .string("play")),
            ("width", .int(1280)),
            ("height", .int(720)),
            ("windows", .array([.object([
                ("title", .string("Budget")), ("x", .int(300)), ("y", .int(180)), ("width", .int(200)), ("height", .int(130)),
                ("front", .bool(true)), ("minimized", .bool(false)), ("modal", .bool(false)), ("controls", .array([ok])),
            ])])),
            ("panels", .array([.object([("name", .string("tools")), ("controls", .array([road]))])])),
        ]))
    }

    @Test func aListHasItsRowsAndASliderItsValue() throws {
        let list = ControlSnapshot(
            name: "saves", kind: .list, bounds: Rectangle(), rows: ["Joffburg", "Harbour"],
            visibleRows: [ControlSnapshot.Row(index: 1, text: "Harbour", bounds: Rectangle(x: 12, y: 34.6, width: 90, height: 16))],
            rowCount: 2, selectedRow: 1)
        let slider = ControlSnapshot(name: "taxes", kind: .slider, bounds: Rectangle(), value: 7, isShown: false)
        let window = WindowSnapshot(title: "Load", bounds: Rectangle(), controls: [list, slider])

        let text = Self.screen([window]).json(frame: 1).line()

        #expect(text.contains(#"{"name":"saves","kind":"list","x":0,"y":0,"width":0,"height":0,"rows":["Joffburg","Harbour"],"rowCount":2,"visibleRows":[{"index":1,"text":"Harbour","x":12,"y":35,"width":90,"height":16}],"selectedRow":1,"shown":true"#))
        #expect(text.contains(#"{"name":"taxes","kind":"slider","x":0,"y":0,"width":0,"height":0,"value":7.0,"shown":false"#))
    }

    @Test func aControlOnAScrollingPageIsWhereItsPartInViewIs() {
        let cut = ControlSnapshot(
            name: "cut", kind: .button, bounds: Rectangle(x: 10, y: 90, width: 60, height: 20), visibleBounds: Rectangle(x: 10, y: 90, width: 60, height: 8))
        let gone = ControlSnapshot(
            name: "gone", kind: .button, bounds: Rectangle(x: 10, y: 400, width: 60, height: 20), visibleBounds: Rectangle(x: 10, y: 400, width: 60, height: 0))
        let window = WindowSnapshot(title: "Settings", bounds: Rectangle(), controls: [cut, gone])

        let text = Self.screen([window]).json(frame: 1).line()

        #expect(text.contains(#"{"name":"cut","kind":"button","x":10,"y":90,"width":60,"height":8,"shown":true"#))
        #expect(text.components(separatedBy: #""scrolledAway":true"#).count == 2)
    }

    @Test func aWindowOverAnotherSaysWhich() {
        let opinion = WindowSnapshot(title: "Opinion", bounds: Rectangle(), parentIndex: 0, controls: [])

        let text = Self.screen([Self.budget, opinion]).json(frame: 1).line()

        #expect(text.contains(#""title":"Opinion","x":0,"y":0,"width":0,"height":0,"front":false,"minimized":false,"modal":false,"over":0,"#))
        #expect(text.components(separatedBy: #""over":"#).count == 2)
    }

    @Test func itsJSONReadsBack() throws {
        let text = Self.screen().json(frame: 3).text()
        #expect(try JSON.parse(text) == Self.screen().json(frame: 3))
    }

    @Test func theMapSaysWhereItsTilesAreAndWhichAreInView() {
        // Zoomed to 32 pixels a tile, with tile 0, 0 off the screen's top left.
        var screen = Self.screen()
        screen.map = ScreenSnapshot.MapView(
            columns: 120, rows: 100, tileSize: 32, originX: -100.5, originY: -40, area: Rectangle(x: 0, y: 0, width: 1280, height: 640))
        screen.ticker = [ScreenSnapshot.TickerLine(text: "Local Badger Wins Pie Contest", kind: "headline", isLink: false)]

        let text = screen.json(frame: 1).line()

        // Columns 3 to 43, part of each at either end, and rows 1 to 21.
        #expect(text.contains(#""map":{"columns":120,"rows":100,"tileSize":32.0,"originX":-100.5,"originY":-40.0,"x":0,"y":0,"width":1280,"height":640,"visible":{"x":3,"y":1,"width":41,"height":21}}"#))
        #expect(text.contains(#""ticker":[{"text":"Local Badger Wins Pie Contest","kind":"headline","link":false}]"#))
    }

    @Test func aMapMovedOffTheScreenHasNoTilesInView() {
        let gone = ScreenSnapshot.MapView(columns: 120, rows: 100, tileSize: 16, originX: 2000, originY: 0, area: Rectangle(x: 0, y: 0, width: 1280, height: 640))
        let flat = ScreenSnapshot.MapView(columns: 120, rows: 100, tileSize: 0, originX: 0, originY: 0, area: Rectangle(x: 0, y: 0, width: 1280, height: 640))

        #expect(gone.visible.width == 0)
        #expect(flat.visible == (0, 0, 0, 0))
    }

    @Test func withoutACityThereIsNoMapOrTicker() {
        let text = ScreenSnapshot(session: .mainMenu, width: 1280, height: 720).json(frame: 1).line()

        #expect(!text.contains(#""map""#))
        #expect(!text.contains(#""ticker""#))
    }

    @Test func theRecorderWritesOnlyWhenTheScreenChanges() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-snapshot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("screen.json")
        let recorder = ScreenRecorder(file: file)

        func frame() throws -> JSON? {
            var fields = try JSONFields(JSON.parse(String(contentsOf: file, encoding: .utf8)), at: "")
            return fields.value("frame")
        }

        recorder.record { Self.screen() }
        #expect(try frame() == .int(1))
        recorder.record { Self.screen() }
        #expect(try frame() == .int(1))
        recorder.record { Self.screen([]) }
        #expect(try frame() == .int(3))
    }

    @Test func aFileThatCantBeWrittenLeavesTheGameGoing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-snapshot-\(UUID().uuidString)")
        let file = folder.appendingPathComponent("screen.json")
        let recorder = ScreenRecorder(file: file)

        recorder.record { Self.screen() }
        #expect(!FileManager.default.fileExists(atPath: file.path))

        // Once it can be written, it is, though the screen hasn't changed.
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        recorder.record { Self.screen() }
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
