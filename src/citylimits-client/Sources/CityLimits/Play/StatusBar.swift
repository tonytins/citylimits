import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// How residents feel about the mayor, for the face on the bar.
enum Mood: CaseIterable {
    case delighted, pleased, indifferent, displeased, angry

    init(rating: Int) {
        self = switch rating {
        case 50...: .delighted
        case 10..<50: .pleased
        case -9..<10: .indifferent
        case -49 ..< -9: .displeased
        default: .angry
        }
    }
}

/// The bar along the bottom of the screen (`Interface/status.uix`), with the news ticker under it:
/// the pause or play button, the month, the speed, what residents think of the mayor, the city's
/// name, the funds and the year's balance, the demand meter, the population, and the help button.
@MainActor
final class StatusBar {
    static let height: Float = 82

    /// What a click on the bar asks for.
    enum Action: Equatable {
        case pausePlay
        case speed(GameSpeed)
        case cityName
        case rating
        case demand
        case funds
        case population
        case help
        case link(NewsItem)
    }

    private static let speeds: [GameSpeed] = [.normal, .fast, .superFast]
    private static let meterBarWidth: Float = 12
    private static let meterLetterSize = 12
    // The smallest window's width, which the document is laid out for.
    private static let laidOutWidth: Float = 800
    private static let tickerTop: Float = 58
    // How much of what a window has over that goes to the name and to the funds, and the most each
    // figure is widened to.
    private static let nameShare: Float = 0.58
    private static let mostWidth: (name: Float, funds: Float, population: Float) = (300, 290, 200)
    // The funds' width from which the balance says it's a year's.
    private static let yearlyWidth: Float = 260

    private let words: TickerText
    /// Whether the population opens the Milestones window, as it does where there's something to unlock.
    var opensMilestones: () -> Bool = { false }
    /// What's said over the population, a line or more.
    var nextMilestone: () -> [String] = { [] }
    let ticker: NewsTicker
    private let view: UIView
    // Where the document has each control.
    private let places: [String: Rectangle]

    init(words: TickerText) {
        self.words = words
        ticker = NewsTicker()
        let view = Interface.view("status", fallbackSize: Vector2(x: Self.laidOutWidth, y: Self.height))
        self.view = view
        var places: [String: Rectangle] = [:]
        // A snapshot is in the screen's pixels, which are the document's own units at 100%.
        for control in InterfaceScale.normal.apply({ view.snapshot(at: .zero) }) { places[control.name] = control.bounds }
        self.places = places
    }

    // The document's panel, in the middle of the bar, or at its left on a screen too small for it.
    // Without the document, the bar is left empty along the bottom.
    var origin: Vector2 {
        let screen = Interface.screen
        let left = max(0, ((screen.x - Self.laidOutWidth) / 2).rounded())
        return view.panelOrigin(onScreen: screen, x: left) ?? Vector2(x: left, y: screen.y - Self.height)
    }

    func contains(_ point: Vector2) -> Bool { point.y >= origin.y || hits("demand", point) }

    // Widens the figures into what room the window has over the smallest, on either side of the
    // demand meter, which stays beside the tools.
    private func layOut() {
        let spare = max(0, origin.x)
        func widened(_ name: String, by width: Float, to most: Float) -> Float {
            places[name].map { min($0.width + width, max(most, $0.width)) - $0.width } ?? 0
        }
        func move(_ names: [String], left: Float, wider: Float = 0) {
            for name in names {
                guard let place = places[name] else { continue }
                view.setBounds(Rectangle(x: place.x - left, y: place.y, width: place.width + wider, height: place.height), named: name)
            }
        }
        let name = widened("namePanel", by: (spare * Self.nameShare).rounded(), to: Self.mostWidth.name)
        let funds = widened("fundsPanel", by: (spare * (1 - Self.nameShare)).rounded(), to: Self.mostWidth.funds)
        move(["timePanel", "pausePlay", "date", "speeds"], left: name + funds)
        move(["rating"], left: name + funds)
        move(["namePanel", "cityName"], left: name + funds, wider: name)
        move(["fundsPanel"], left: funds, wider: funds)
        move(["funds", "debt"], left: funds)
        move(["balance", "balanceGood", "balanceWarning"], left: funds, wider: funds)
        move(["populationPanel", "population"], left: 0, wider: widened("populationPanel", by: spare, to: Self.mostWidth.population))
        move(["help"], left: -spare)
        view.setBounds(
            Rectangle(x: -origin.x, y: Self.tickerTop, width: Interface.screen.x, height: Self.height - Self.tickerTop), named: "ticker")
    }

    /// Fits the bar to the screen, shows the city, under `name` in place of its own when one is
    /// given, moves the ticker on, and answers a click.
    func update(city: CitySimulation, name: String? = nil, speed: GameSpeed, elapsed: Float, takesInput: Bool) -> Action? {
        layOut()
        view.setDisabled(!opensMilestones(), named: "population")
        let date = city.date
        view.setText(Figures.month(date), named: "date")
        view.setText(name ?? city.name, named: "cityName")
        let funds = city.treasury.funds
        view.setText(Figures.money(funds), named: funds < 0 ? "debt" : "funds")
        view.setHidden(funds < 0, named: "funds")
        view.setHidden(funds >= 0, named: "debt")
        let saysYearly = saysYearly
        view.showChange(city.budgetOutlook().yearEnd.cashFlow, named: "balance") { change in
            saysYearly ? gameText.string(StatusText.yearly, Figures.change(change)) : Figures.change(change)
        }
        view.setText(gameText.string(StatusText.population, Figures.count(city.census.cityPopulation)), named: "population")

        if let tickerBounds = bounds("ticker") {
            // A line that can be clicked holds still under the pointer.
            let isAimedAt = takesInput && ticker.link(at: Interface.pointer, in: tickerBounds) != nil
            ticker.update(
                isAimedAt ? 0 : elapsed, width: tickerBounds.width, startShare: 1.0 / 3, isPaused: speed == .paused,
                disasters: city.disastersUnderWay.map { CityNews.disaster($0, words, hasPlace: true) })
        }
        guard takesInput else { return nil }

        var action: Action?
        for case .pressed(let name) in view.update(at: origin) {
            switch name {
            case "cityName": action = .cityName
            case "funds", "debt": action = .funds
            case "population": action = .population
            default: break
            }
        }
        guard action == nil, IsMouseButtonPressed(.left) else { return action }
        let pointer = Interface.pointer
        if hits("pausePlay", pointer) { return .pausePlay }
        if let speeds = bounds("speeds"), CheckCollisionPointRec(pointer, speeds) {
            let index = Int((pointer.x - speeds.x) / (speeds.width / Float(Self.speeds.count)))
            return .speed(Self.speeds[min(max(index, 0), Self.speeds.count - 1)])
        }
        if hits("demand", pointer) { return .demand }
        if hits("rating", pointer) { return .rating }
        if hits("namePanel", pointer) { return .cityName }
        if hits("fundsPanel", pointer) { return .funds }
        if hits("help", pointer) { return .help }
        if let tickerBounds = bounds("ticker"), let item = ticker.link(at: pointer, in: tickerBounds) { return .link(item) }
        return nil
    }

    /// The bar's controls, for the screen's snapshot, with a button for each of the speeds its
    /// `speeds` region is split into, named `speed.normal` and so on, the one at `speed` selected.
    func snapshot(speed: GameSpeed) -> [ControlSnapshot] {
        let controls = view.snapshot(at: origin)
        guard let speeds = bounds("speeds") else { return controls }
        let width = speeds.width / Float(Self.speeds.count)
        return controls + Self.speeds.enumerated().map { index, each in
            ControlSnapshot(
                name: "speed.\(each)", kind: .button,
                bounds: Interface.scale.pixels(under: Rectangle(x: speeds.x + Float(index) * width, y: speeds.y, width: width, height: speeds.height)),
                isSelected: each == speed)
        }
    }

    private func bounds(_ name: String) -> Rectangle? { view.bounds(named: name, at: origin) }

    private func hits(_ name: String, _ point: Vector2) -> Bool {
        bounds(name).map { CheckCollisionPointRec(point, $0) } ?? false
    }

    // MARK: Drawing

    func draw(city: CitySimulation, speed: GameSpeed, resumeSpeed: GameSpeed) {
        let origin = origin
        drawBackground(top: origin.y)
        view.draw(at: origin) { name, bounds in
            switch name {
            case "pausePlay": Self.drawPausePlay(bounds, paused: speed == .paused)
            case "speeds": Self.drawSpeeds(bounds, speed: speed, resumeSpeed: resumeSpeed)
            case "rating": Self.draw(Mood(rating: city.rating.value), in: bounds)
            case "demand": Self.drawDemand(bounds, city.demand)
            case "help": Self.drawHelp(bounds)
            case "ticker": ticker.draw(in: bounds)
            default: break
            }
        }
    }

    // The bar shaded as a title bar is, its figures on pale insets, and the black news strip under it.
    private func drawBackground(top: Float) {
        let theme = Interface.theme
        let stripTop = bounds("ticker")?.y ?? top + Self.height
        DrawRectangleGradientV(0, Int(top), Int(Interface.screen.x), Int(stripTop - top), theme.titleBar, theme.titleBarBottom ?? theme.titleBar)
        DrawRectangle(0, Int(top), Int(Interface.screen.x), 1, theme.border)
        DrawRectangleRec(Rectangle(x: 0, y: stripTop, width: Interface.screen.x, height: top + Self.height - stripTop), Palette.newsStrip)
        for name in ["timePanel", "namePanel", "fundsPanel", "populationPanel"] {
            if let panel = bounds(name) { theme.fillRectangle(panel, theme.inputBackground) }
        }
    }

    // Whether there's room to say on the bar that the balance is a year's.
    private var saysYearly: Bool { (bounds("fundsPanel")?.width ?? 0) >= Self.yearlyWidth }

    /// Draws what the face under the pointer is, or the balance where the bar has no room to say,
    /// over the tools, whose top is at `top`. Call after them.
    func drawHover(_ pointer: Vector2?, city: CitySimulation, top: Float) {
        guard let pointer else { return }
        if let face = bounds("rating"), CheckCollisionPointRec(pointer, face) {
            HoverText.draw([gameText.string(StatusText.mayorRating, DemandWindow.signed(city.rating.value))], over: face, top: top)
        } else if !saysYearly, let balance = bounds("balance"), CheckCollisionPointRec(pointer, balance) {
            HoverText.draw([gameText.string(StatusText.yearly, Figures.change(city.budgetOutlook().yearEnd.cashFlow))], over: balance, top: top)
        } else if opensMilestones(), let population = bounds("populationPanel"), CheckCollisionPointRec(pointer, population) {
            HoverText.draw([gameText.string(MilestoneText.title)] + nextMilestone(), over: population, top: top)
        }
    }

    // A face whose mouth says how residents feel, as well as its colour.
    private static func draw(_ mood: Mood, in bounds: Rectangle) {
        let (x, y) = (bounds.x + bounds.width / 2, bounds.y + bounds.height / 2)
        let color = switch mood {
        case .delighted, .pleased: Palette.liked
        case .indifferent: Interface.theme.secondaryText
        case .displeased, .angry: Palette.disliked
        }
        let ink = Palette.onAccent
        DrawCircleSector(Vector2(x: x, y: y), bounds.width / 2, 0, 360, 48, color)
        for side: Float in [-1, 1] {
            DrawCircleSector(Vector2(x: x + side * 3.5, y: y - 2), 1.5, 0, 360, 16, ink)
            // Brows, down towards the middle.
            if mood == .angry { DrawLineEx(Vector2(x: x + side * 1.5, y: y - 4), Vector2(x: x + side * 6, y: y - 6.5), 1.5, ink) }
        }
        switch mood {
        case .delighted: DrawCircleSector(Vector2(x: x, y: y + 1.5), 5, 0, 180, 24, ink)
        case .pleased: DrawRing(Vector2(x: x, y: y), 4.5, 6, 25, 155, 24, ink)
        case .indifferent: DrawRectangleRec(Rectangle(x: x - 4, y: y + 3.5, width: 8, height: 1.5), ink)
        case .displeased, .angry: DrawRing(Vector2(x: x, y: y + 8.5), 4.5, 6, 215, 325, 24, ink)
        }
    }

    // The accent, as a lit speed is, so the button doubles as a sign the city is running.
    private static func drawPausePlay(_ bounds: Rectangle, paused: Bool) {
        let (cx, cy) = (bounds.x + bounds.width / 2, bounds.y + bounds.height / 2)
        if paused {
            DrawTriangle(Vector2(x: cx - 5, y: cy - 7), Vector2(x: cx - 5, y: cy + 7), Vector2(x: cx + 7, y: cy), Interface.theme.accent)
        } else {
            DrawRectangleRec(Rectangle(x: cx - 6, y: cy - 7, width: 4, height: 14), Interface.theme.accent)
            DrawRectangleRec(Rectangle(x: cx + 2, y: cy - 7, width: 4, height: 14), Interface.theme.accent)
        }
    }

    // The arrows light up to the speed, so two lit is Fast. While paused they show, dimmed, the
    // speed play brings back.
    private static func drawSpeeds(_ bounds: Rectangle, speed: GameSpeed, resumeSpeed: GameSpeed) {
        let shown = speed == .paused ? resumeSpeed : speed
        let width = bounds.width / Float(speeds.count)
        let cy = bounds.y + bounds.height / 2
        for (index, each) in speeds.enumerated() {
            let left = bounds.x + Float(index) * width
            let color = each.rawValue <= shown.rawValue ? (speed == .paused ? Palette.speedResume : Interface.theme.accent) : Palette.speedUnlit
            // raylib wants a triangle's corners anticlockwise.
            DrawTriangle(Vector2(x: left + 2, y: cy - 6), Vector2(x: left + 2, y: cy + 6), Vector2(x: left + width - 3, y: cy), color)
        }
    }

    // As Micropolis shows demand: each bar rises from the middle when the city wants more of the
    // kind and falls below it when it wants less, as far as its limit allows. A letter under each
    // says which it is, so that isn't left to its colour.
    private static func drawDemand(_ bounds: Rectangle, _ demand: CityDemand) {
        let theme = Interface.theme, bold = Interface.boldTheme
        theme.fillRectangle(bounds, theme.inputBackground)
        theme.outlineRectangle(bounds, theme.border)
        let track = Rectangle(x: bounds.x, y: bounds.y + 5, width: meterBarWidth, height: bounds.height - 25)
        let middle = track.y + track.height / 2
        let bars: [(value: Int, limit: Int, color: Color, letter: ToolText)] = [
            (demand.residential, CityDemand.residentialLimit, Palette.residentialDemand, .residentialShort),
            (demand.commercial, CityDemand.businessLimit, Palette.commercialDemand, .commercialShort),
            (demand.industrial, CityDemand.businessLimit, Palette.industrialDemand, .industrialShort),
        ]
        let step = (bounds.width - 8) / Float(bars.count)
        for (index, bar) in bars.enumerated() {
            let center = bounds.x + 4 + step * (Float(index) + 0.5)
            let left = (center - meterBarWidth / 2).rounded()
            DrawRectangleRec(Rectangle(x: left, y: track.y, width: meterBarWidth, height: track.height), Palette.meterUnlit)
            let length = (Float(min(max(bar.value, -bar.limit), bar.limit)) / Float(bar.limit) * track.height / 2).rounded()
            DrawRectangleRec(Rectangle(x: left, y: length >= 0 ? middle - length : middle, width: meterBarWidth, height: abs(length)), bar.color)
            let letter = gameText.string(bar.letter)
            bold.drawText(
                letter, x: Int(center.rounded()) - bold.textWidth(of: letter, size: meterLetterSize) / 2, y: Int(track.y + track.height) + 4,
                size: meterLetterSize, color: bar.color)
        }
        DrawRectangleRec(Rectangle(x: bounds.x + 5, y: middle.rounded(), width: bounds.width - 10, height: 1), theme.secondaryText)
    }

    // A green circle with a white question mark.
    private static func drawHelp(_ bounds: Rectangle) {
        let radius = bounds.width / 2
        DrawCircleV(Vector2(x: bounds.x + radius, y: bounds.y + radius), radius, Palette.helpButton)
        let size = 14
        let x = Int(bounds.x + radius) - Interface.theme.textWidth(of: "?", size: size) / 2
        let y = Int(bounds.y + (bounds.height - Float(size)) / 2) + 1
        Interface.theme.drawText("?", x: x, y: y, size: size, color: Palette.onAccent)
    }
}
