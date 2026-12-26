import CityLimitsText
import Hudini
import Raylib

/// What a tip is about, which is written over it and drawn beside it.
enum TipTopic: Equatable {
    case map, time, query, zones, power, bulldozer, budget, ordinances, news, maps, land, stations, ports, windows, help

    /// What each of the game's tips is about, in the order `_21_headlines.cst` has them.
    static let ofTips: [TipTopic] = [
        .map, .time, .time, .query, .zones, .zones, .power, .bulldozer, .zones, .budget,
        .ordinances, .news, .maps, .land, .stations, .budget, .power, .ports, .windows, .help,
    ]

    /// What a tip is about, or nil for a mod's, which says nothing of it.
    init?(of tip: String, among tips: [String] = gameText.lines(HeadlineText.tip)) {
        guard let index = tips.firstIndex(of: tip), Self.ofTips.indices.contains(index) else { return nil }
        self = Self.ofTips[index]
    }

    var title: HelpText {
        switch self {
        case .map: .aboutMap
        case .time: .aboutTime
        case .query: .aboutQuery
        case .zones: .aboutZones
        case .power: .aboutPower
        case .bulldozer: .aboutBulldozer
        case .budget: .aboutBudget
        case .ordinances: .aboutOrdinances
        case .news: .aboutNews
        case .maps: .aboutMaps
        case .land: .aboutLand
        case .stations: .aboutStations
        case .ports: .aboutPorts
        case .windows: .aboutWindows
        case .help: .aboutHelp
        }
    }

    /// The button on the strip it's drawn as, or nil when there's none for it.
    var icon: String? {
        switch self {
        case .query: "query"
        case .zones: "zones"
        case .power: "power"
        case .bulldozer: "bulldozer"
        case .budget: "budget"
        case .ordinances: "meet"
        case .map, .maps: "data"
        case .land: "leisure"
        case .stations: "safety"
        case .ports: "ports"
        case .time, .news, .windows, .help: nil
        }
    }
}

/// A tip (`Interface/tip.uix`), in a modal window the city waits behind, with the way to the others.
@MainActor
final class TipWindow {
    private static let iconSize: Float = 32

    let frame: WindowFrame
    private let view = Interface.view("tip", fallbackSize: Vector2(x: 440, y: 186))
    private let assets: GameAssets
    private var tips: [String] = []
    private var shown = 0
    private var topic: TipTopic?
    /// Told the number of each tip as it's shown.
    var onShow: ((Int) -> Void)?
    /// Told when the player chooses whether to be shown tips.
    var onChoice: ((Bool) -> Void)?

    init(assets: GameAssets) {
        self.assets = assets
        frame = Interface.frame(view, title: gameText.string(HelpText.tipTitle))
        frame.drawRegion = { [unowned self] name, bounds in if name == "drawing" { draw(in: bounds) } }
    }

    /// Opens on one of `tips`, by its number, going round when there are fewer.
    func open(_ tips: [String], at number: Int, in windows: WindowManager) {
        guard !tips.isEmpty else { return }
        self.tips = tips
        view.setSelected(true, named: "show")
        for button in ["previous", "next"] { view.setDisabled(tips.count == 1, named: button) }
        show(number)
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "ok")): windows.close(frame)
            case .view(.pressed(control: "previous")): show(shown + tips.count - 1)
            case .view(.pressed(control: "next")): show(shown + 1)
            case .view(.toggled(control: "show", let isOn)): onChoice?(isOn)
            default: break
            }
        }
    }

    private func show(_ number: Int) {
        shown = number % tips.count
        topic = TipTopic(of: tips[shown])
        view.setText(topic.map { gameText.string($0.title) } ?? "", named: "about")
        view.setHidden(topic == nil, named: "about")
        view.setText(tips[shown], named: "tip")
        onShow?(shown)
    }

    // A disc like the strip's buttons, with the button's own drawing where the tip is about one.
    private func draw(in bounds: Rectangle) {
        let theme = Interface.theme
        let center = Vector2(x: bounds.x + bounds.width / 2, y: bounds.y + bounds.height / 2)
        DrawCircleV(center, bounds.width / 2, theme.border)
        DrawCircleV(center, bounds.width / 2 - 1, theme.inputBackground)
        if topic == .time {
            DrawTriangle(Vector2(x: center.x - 8, y: center.y - 12), Vector2(x: center.x - 8, y: center.y + 12), Vector2(x: center.x + 13, y: center.y), theme.text)
        } else if let icon = topic?.icon.flatMap(assets.stripIcon) {
            let place = Rectangle(x: center.x - Self.iconSize / 2, y: center.y - Self.iconSize / 2, width: Self.iconSize, height: Self.iconSize)
            DrawTexturePro(icon, Rectangle(x: 0, y: 0, width: Float(icon.width), height: Float(icon.height)), place, .zero, 0, theme.text)
        } else {
            let bold = Interface.boldTheme
            let size = 28
            bold.drawText("?", x: Int(center.x) - bold.textWidth(of: "?", size: size) / 2, y: Int(center.y) - size / 2, size: size, color: theme.text)
        }
    }
}
