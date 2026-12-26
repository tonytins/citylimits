import CityLimitsText
import Hudini
import Raylib

/// Asks before the player quits, or leaves something they've changed, whether to save it first.
/// It's told what to do with the answer, and Escape is Cancel.
@MainActor
final class LeaveWindow {
    /// Where the player is going, which is what the buttons say.
    enum Destination {
        case quit
        /// Quitting what's never saved, as land isn't, so the button doesn't say it could be.
        case quitUnsavable
        case elsewhere
    }

    let frame: WindowFrame
    private let view = Interface.view("leave", fallbackSize: Vector2(x: 440, y: 132))
    private var onLeave: (() -> Void)?
    private var onSave: (() -> Void)?

    init() {
        frame = Interface.frame(view)
        frame.showsCloseButton = false
    }

    /// Asks whether to quit, when nothing would be lost.
    func askToQuit(in windows: WindowManager, then leave: @escaping () -> Void) {
        open(
            gameText.string(AlertText.quitTitle), gameText.string(AlertText.quit),
            leave: nil, in: windows, save: nil, then: leave)
    }

    /// Asks about changes that aren't saved. Without a `save`, they can't be, and the `message` says why.
    func ask(
        _ title: String, _ message: String, to destination: Destination, in windows: WindowManager,
        save: (() -> Void)?, then leave: @escaping () -> Void
    ) {
        view.setText(gameText.string(destination == .quit ? AlertText.saveAndQuit : .saveAndLeave), named: "save")
        let leaveLabel = switch destination {
        case .quit: gameText.string(AlertText.quitWithoutSaving)
        case .quitUnsavable: gameText.string(MenuText.quit)
        case .elsewhere: gameText.string(AlertText.leaveWithoutSaving)
        }
        open(
            title, message, leave: leaveLabel,
            in: windows, save: save, then: leave)
    }

    private func open(
        _ title: String, _ message: String, leave: String?, in windows: WindowManager, save: (() -> Void)?,
        then onLeave: @escaping () -> Void
    ) {
        // With its document unreadable there's nothing to press, and the player couldn't get out.
        guard view.bounds(named: "leave", at: .zero) != nil else { return onLeave() }
        // The close button can be pressed again while this waits for an answer.
        windows.close(frame)
        frame.title = title
        view.setWrapped(message, named: "message")
        view.setText(gameText.string(leave == nil ? ButtonText.no : .cancel), named: "cancel")
        view.setText(leave ?? "", named: "leave")
        view.setHidden(leave == nil, named: "leave")
        view.setHidden(leave != nil, named: "yes")
        view.setHidden(save == nil, named: "save")
        (self.onLeave, onSave) = (onLeave, save)
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            guard case .view(.pressed(control: let name)) = event else { return }
            let answer = name == "save" ? onSave : name == "leave" || name == "yes" ? self.onLeave : nil
            windows.close(frame)
            (self.onLeave, onSave) = (nil, nil)
            answer?()
        }
    }
}
