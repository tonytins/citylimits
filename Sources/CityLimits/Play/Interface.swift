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

extension Figures {
    /// A month as the bar shows it, such as 03/1922.
    static func month(_ date: GameDate) -> String { gameText.string(SharedText.month, date.month, date.year) }

    /// The city's month and its age, such as 03/1922, 12 years old.
    static func monthAndAge(_ city: CitySimulation) -> String {
        let age = city.date.year - city.foundedYear
        let words = switch age {
        case 0: gameText.string(SharedText.foundedThisYear)
        case 1: gameText.string(SharedText.oneYearOld)
        default: gameText.string(SharedText.yearsOld, age)
        }
        return "\(month(city.date)), \(words)"
    }

    /// Who the population is, by the kind of zone they fill.
    static func breakdown(_ census: CityCensus) -> String {
        gameText.string(
            SharedText.breakdown, count(census.residentPopulation), count(census.commercialPopulation), count(census.industrialPopulation))
    }
}

extension Disaster {
    /// How a window names it.
    var title: String {
        switch self {
        case .fire: gameText.string(SharedText.fire)
        case .flood: gameText.string(SharedText.flood)
        case .earthquake: gameText.string(SharedText.earthquake)
        case .meltdown: gameText.string(SharedText.meltdown)
        case .planeCrash: gameText.string(SharedText.planeCrash)
        case .shipwreck: gameText.string(SharedText.shipwreck)
        case .tornado: gameText.string(SharedText.tornado)
        case .monster: gameText.string(SharedText.monster)
        }
    }
}

extension Side {
    /// How a window names it. Its `name` is for saves and specs.
    var title: String {
        switch self {
        case .north: gameText.string(SharedText.north)
        case .east: gameText.string(SharedText.east)
        case .south: gameText.string(SharedText.south)
        case .west: gameText.string(SharedText.west)
        }
    }
}
