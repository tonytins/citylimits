import CityLimitsCore
import Hudini
import Raylib

/// What a mod's script has to show (`Interface/modsheet.uix`): a question, or the mod's own window. It stays
/// open beside the map while the city runs.
@MainActor
final class ModSheetWindow {
    let frame: WindowFrame
    private let view = Interface.view("modsheet", fallbackSize: Vector2(x: 440, y: 200))
    // How much wider the window is with a portrait in it.
    private static let width: Float = 440
    private static let portraitWidth: Float = 112

    /// Who's speaking in it.
    struct Speaker: Equatable {
        var name: String
        var role: String?
        var portrait: Texture2D

        static func == (left: Speaker, right: Speaker) -> Bool { left.name == right.name && left.role == right.role && left.portrait.id == right.portrait.id }
    }

    // What it says, so nothing is laid out again until some of it changes.
    private var shown: ModSheet?
    private var speaker: Speaker?
    /// Told the id of a button that's pressed.
    var onPress: ((String) -> Void)?

    init() {
        frame = Interface.frame(view)
        frame.showsMinimizeButton = true
    }

    func open(in windows: WindowManager) {
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event, let button = shown?.buttons.enumerated().first(where: { name == "button\($0.offset + 1)" })?.element {
                onPress?(button.id)
            }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    /// Shows a mod's sheet, whose blanks are filled in already.
    func show(_ sheet: ModSheet, from speaker: Speaker?) {
        guard sheet != shown || speaker != self.speaker else { return }
        (shown, self.speaker) = (sheet, speaker)
        for name in ["portrait", "who"] { view.setHidden(speaker == nil, named: name) }
        if let speaker {
            view.setImage(speaker.portrait, named: "portrait")
            view.setText(speaker.name, named: "name")
            view.setText(speaker.role ?? "", named: "role")
            view.setHidden(speaker.role == nil, named: "role")
        }
        frame.title = sheet.title
        view.setText(sheet.text, named: "words")
        view.setHidden(sheet.text.isEmpty, named: "words")
        view.setHidden(sheet.figures.isEmpty, named: "figuresPart")
        for index in 0..<ModSheet.mostFigures {
            let figure = sheet.figures.indices.contains(index) ? sheet.figures[index] : nil
            view.setHidden(figure == nil, named: "figure\(index + 1)")
            view.setText(figure?.label ?? "", named: "label\(index + 1)")
            view.setText(figure?.value ?? "", named: "value\(index + 1)")
        }
        view.setHidden(sheet.buttons.isEmpty, named: "buttons")
        for row in 0..<ModSheet.mostButtons / 2 { view.setHidden(sheet.buttons.count <= row * 2, named: "buttons\(row + 1)") }
        for index in 0..<ModSheet.mostButtons {
            let button = sheet.buttons.indices.contains(index) ? sheet.buttons[index] : nil
            view.setHidden(button == nil, named: "button\(index + 1)")
            view.setText(button?.text ?? "", named: "button\(index + 1)")
            view.setDisabled(button?.isEnabled != true, named: "button\(index + 1)")
        }
        view.fitPage(width: Self.width + (speaker == nil ? 0 : Self.portraitWidth))
    }

    /// Draws the window, with an edge around the portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        if speaker != nil { view.outline("portrait", in: window) }
    }
}

extension UIView {
    // As `fitHeight`, with the empty stack that ends the figures' panel counted, which that leaves out.
    fileprivate func fitPage(width: Float) {
        let bottom = bounds(named: "page", at: .zero).map { $0.y + $0.height } ?? 0
        setWindowSize(Vector2(x: width, y: bottom + 12))
        Interface.whenResized(self, "fit") { $0.fitPage(width: width) }
    }
}
