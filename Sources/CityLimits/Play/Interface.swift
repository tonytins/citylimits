import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Logging
import Raylib

/// The game's UIScript documents, in `Resources/Interface`.
@MainActor
enum Interface {
    /// Hudini's standard colours, which the game's own match, with opaque panels so windows that
    /// overlap don't show through each other or the map.
    static let theme = InterfaceTheme(panel: Palette.rgb(26, 30, 38))

    /// The view of a document. A document that's missing or can't be read is reported, and an
    /// empty one of the given size stands in, so the game goes on without that part of the screen.
    static func view(_ name: String, fallbackSize: Vector2) -> UIView {
        do {
            guard let url = Bundle.module.url(forResource: name, withExtension: "uix", subdirectory: "Interface") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let view = UIView(
                script: try UIScript(contentsOf: url), theme: theme,
                resolveString: { gameText.string(table: $0.table, index: $0.index) })
            for missing in view.missingImages + view.missingStrings {
                warn("Interface/\(name).uix refers to \(missing), which it doesn't have")
            }
            return view
        } catch {
            warn("Interface/\(name).uix couldn't be read, so it's left out: \(error)")
            return UIView(script: empty(fallbackSize), theme: theme)
        }
    }

    private static func empty(_ size: Vector2) -> UIScript {
        let text = #"<UIScript version="1"><Window width="\#(Int(size.x))" height="\#(Int(size.y))"/></UIScript>"#
        // A document this plain always reads; if it somehow didn't, there'd be nothing to show.
        guard let script = try? UIScript(data: Data(text.utf8)) else { preconditionFailure("an empty UIScript document didn't read") }
        return script
    }
}

/// The game's text, in `Resources/Text`. English is the only language so far.
let gameText = GameText(folder: Bundle.module.url(forResource: "english", withExtension: "dir", subdirectory: "Text"))

/// Logs a warning in the game's log.
func warn(_ line: String) {
    gameLog.warning("\(line)")
}

/// The game's log, through swift-log; `DebugSwitches` sends it to stderr at its level.
let gameLog = Logger(label: "citylimits.game")

/// How the bar and the windows write money and counts.
enum Figures {
    /// An amount of money, such as $20,000 or -$1,500.
    static func money(_ amount: Int) -> String {
        amount < 0 ? "-$\(NewsDesk.grouped(-amount))" : "$\(NewsDesk.grouped(amount))"
    }

    static func count(_ value: Int) -> String { NewsDesk.grouped(value) }
}

extension Disaster {
    /// How a window names it: `planeCrash` is "Plane crash".
    var title: String {
        let words = "\(self)".reduce(into: "") { text, letter in
            text += letter.isUppercase ? " " + letter.lowercased() : String(letter)
        }
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}
