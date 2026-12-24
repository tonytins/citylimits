import CityLimitsText
import Hudini
import Raylib

/// Help (`Interface/help.uix`): how to start a city, what each key and press does, how the city
/// works, how a scenario is made, and every tip, a topic at a time. It stays open beside the map and
/// minimizes.
@MainActor
final class HelpWindow {
    let frame: WindowFrame
    private let view = Interface.view("help", fallbackSize: Vector2(x: 460, y: 400))
    /// Every tip there is, for its page.
    var tips: () -> [String] = { [] }

    // The headings of every topic, whose words each have a panel behind them.
    private static let sections = [
        "startZones", "startPower", "startDemand", "startMoney",
        "tools", "changes",
        "map", "time", "saving",
        "onBar", "besideTools", "windowKeys",
        "ground", "parks", "hospitals",
        "fire", "flood", "repairs",
        "connections", "region", "chatKeys",
        "editorOpening", "editorBuilding", "editorDetails", "editorTesting",
    ]

    init() {
        frame = Interface.frame(view, title: gameText.string(HelpText.title))
        frame.showsMinimizeButton = true
        #if os(macOS)
        view.setText(gameText.string(HelpText.saveControlMac), named: "saveControl")
        view.setText(gameText.string(HelpText.loadControlMac), named: "loadControl")
        view.setText(gameText.string(HelpText.undoControlMac), named: "undoControl")
        #endif
        for section in Self.sections {
            if let box = view.bounds(named: section + "Box", at: .zero) { view.setBounds(box, named: section + "Panel") }
        }
    }

    /// Opens help, or closes it when it's already open.
    func toggle(in windows: WindowManager) {
        if windows.isOpen(frame), !windows.isMinimized(frame) {
            windows.close(frame)
            return
        }
        let tips = tips()
        view.setText(tips.isEmpty ? gameText.string(HelpText.noTips) : tips.joined(separator: "\n\n"), named: "everyTip")
        windows.open(frame) { [unowned self, unowned windows] event in
            closeOrMinimize(event, frame, in: windows)
        }
    }
}
