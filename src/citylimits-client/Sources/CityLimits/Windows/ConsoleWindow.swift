import CityLimitsText
import Hudini
import Raylib

/// The developer console: what was typed and what came of it, over a line to type in. The city goes on
/// behind it.
@MainActor
final class ConsoleWindow {
    let console: CityConsole
    private let view = Interface.view("console", fallbackSize: Vector2(x: 480, y: 300))
    private let frame: WindowFrame
    // What was typed, and which of it the up and down keys have come to.
    private var typed: [String] = []
    private var recalled = 0

    init(_ console: CityConsole) {
        self.console = console
        frame = Interface.frame(view, title: gameText.string(ConsoleText.title))
    }

    /// Whether the player is typing in it, so the keys aren't the city's.
    func isTyping(in windows: WindowManager) -> Bool {
        windows.isOpen(frame) && !windows.isMinimized(frame) && view.textField(named: "text")?.isFocused == true
    }

    func toggle(in windows: WindowManager) {
        guard !windows.isOpen(frame) || windows.isMinimized(frame) else { return close(in: windows) }
        windows.open(frame) { [unowned self, unowned windows] event in
            switch event {
            case .view(.submitted(control: "text", let text)):
                typed.append(text)
                recalled = typed.count
                console.take(text)
            case .closeRequested: close(in: windows)
            default: closeOrMinimize(event, frame, in: windows)
            }
        }
        // What was left half typed would run into the next command.
        view.setText("", named: "text")
        recalled = typed.count
        view.textField(named: "text")?.setFocused(true)
    }

    private func close(in windows: WindowManager) {
        view.clearFocus()
        windows.close(frame)
    }

    /// Shows what's been said since, and brings back what was typed before with the up and down keys.
    func refresh(in windows: WindowManager) {
        guard windows.isOpen(frame) else { return }
        if let list = view.list(named: "lines"), list.items != console.lines { list.items = console.lines }
        guard isTyping(in: windows), !typed.isEmpty else { return }
        let step = IsKeyPressed(.up) ? -1 : IsKeyPressed(.down) ? 1 : 0
        guard step != 0 else { return }
        recalled = max(0, min(typed.count, recalled + step))
        view.setText(recalled < typed.count ? typed[recalled] : "", named: "text")
    }
}
