import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// What a petitioner says once they've an answer (`Interface/reply.uix`). It says it once, and the
/// city runs on beside it.
@MainActor
final class ReplyWindow {
    let frame: WindowFrame
    private let view = Interface.view("reply", fallbackSize: Vector2(x: 400, y: 180))
    private let portraits: AdvisorPortraits

    init(portraits: AdvisorPortraits) {
        self.portraits = portraits
        frame = Interface.frame(view)
    }

    /// Opens it on the answer to a petition, in place of the last one's.
    func open(to petition: Petition, agreed: Bool, in city: CitySimulation, mayor: String, on windows: WindowManager) {
        let asked = gameText.words(for: petition, in: city, mayor: mayor)
        frame.title = asked.wanted
        view.setText(asked.petitioner, named: "name")
        view.setHidden(asked.group == nil, named: "group")
        view.setText(asked.group ?? "", named: "group")
        view.setText(gameText.reply(to: petition, agreed: agreed, in: city, mayor: mayor), named: "words")
        view.setImage(portraits.portrait(of: city.definitions.petitioner(for: petition)), named: "petitioner")
        view.fitHeightOverAnswers()
        windows.open(frame) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "ok")): windows.close(frame)
            default: break
            }
        }
    }

    /// Draws the window, with an edge around the portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        view.outline("petitioner", in: window)
    }
}
