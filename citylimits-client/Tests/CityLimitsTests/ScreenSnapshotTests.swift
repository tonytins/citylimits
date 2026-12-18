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
            name: "saves", kind: .list, bounds: Rectangle(), rows: ["Joffburg", "Harbour"], rowCount: 2, selectedRow: 1)
        let slider = ControlSnapshot(name: "taxes", kind: .slider, bounds: Rectangle(), value: 7, isShown: false)
        let window = WindowSnapshot(title: "Load", bounds: Rectangle(), controls: [list, slider])

        let text = Self.screen([window]).json(frame: 1).line()

        #expect(text.contains(#"{"name":"saves","kind":"list","x":0,"y":0,"width":0,"height":0,"rows":["Joffburg","Harbour"],"rowCount":2,"selectedRow":1,"shown":true"#))
        #expect(text.contains(#"{"name":"taxes","kind":"slider","x":0,"y":0,"width":0,"height":0,"value":7.0,"shown":false"#))
    }

    @Test func itsJSONReadsBack() throws {
        let text = Self.screen().json(frame: 3).text()
        #expect(try JSON.parse(text) == Self.screen().json(frame: 3))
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
