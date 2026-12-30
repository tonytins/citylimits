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

/// The bar along the bottom of the screen (`Interface/status.uix`): the news ticker over what
/// residents think of the mayor, the city's name, the population, the funds and the year's balance,
/// and the month, with pause, play, the speeds, the demand meter, and the help button beside them.
/// It's a panel in the middle of the screen, with the map on either side when there's room.
@MainActor
final class StatusBar {
    static let height: Float = 82

    /// What a click on the bar asks for.
    enum Action: Equatable {
        case pause
        case play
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
    private static let meterLetterSize = 12
    // The smallest window's width, which the document is laid out for.
    private static let laidOutWidth: Float = 800
    private static let corner: Float = 12

    private let words: TickerText
    /// Whether the population opens Milestones, as it does where there's something to unlock.
    var opensMilestones: () -> Bool = { false }
    /// What's said over the population, a line or more.
    var nextMilestone: () -> [String] = { [] }
    let ticker: NewsTicker
    private let view: UIView

    init(words: TickerText) {
        self.words = words
        ticker = NewsTicker()
        let view = Interface.view("status", fallbackSize: Vector2(x: Self.laidOutWidth, y: Self.height))
        self.view = view
    }

    // The document's panel, in the middle of the bar, or at its left on a screen too small for it.
    // Without the document, the bar is left empty along the bottom.
    var origin: Vector2 {
        let screen = Interface.screen
        let left = max(0, ((screen.x - Self.laidOutWidth) / 2).rounded())
        return view.panelOrigin(onScreen: screen, x: left) ?? Vector2(x: left, y: screen.y - Self.height)
    }

    private var panel: Rectangle { Rectangle(x: origin.x, y: origin.y, width: Self.laidOutWidth, height: Self.height) }

    func contains(_ point: Vector2) -> Bool { CheckCollisionPointRec(point, panel) }

    /// Shows the city, under `name` in place of its own when one is given, moves the ticker on, and
    /// answers a click.
    func update(city: CitySimulation, name: String? = nil, speed: GameSpeed, elapsed: Float, takesInput: Bool) -> Action? {
        view.setDisabled(!opensMilestones(), named: "population")
        let date = city.date
        view.setText(Figures.month(date), named: "date")
        view.setText(name ?? city.name, named: "cityName")
        let funds = city.treasury.funds
        view.setText(Figures.money(funds), named: funds < 0 ? "debt" : "funds")
        view.setHidden(funds < 0, named: "funds")
        view.setHidden(funds >= 0, named: "debt")
        view.showChange(city.budgetOutlook().yearEnd.cashFlow, named: "balance", as: Figures.change)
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
        if hits("pause", pointer) { return .pause }
        if hits("play", pointer) { return .play }
        if let speeds = bounds("speeds"), CheckCollisionPointRec(pointer, speeds) {
            let index = Int((pointer.x - speeds.x) / (speeds.width / Float(Self.speeds.count)))
            return .speed(Self.speeds[min(max(index, 0), Self.speeds.count - 1)])
        }
        if hits("demand", pointer) { return .demand }
        if hits("rating", pointer) { return .rating }
        if hits("balance", pointer) { return .funds }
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
        drawBackground()
        view.draw(at: origin) { name, bounds in
            switch name {
            case "pause": Self.drawButton(bounds, isOn: speed == .paused, Self.drawPause)
            case "play": Self.drawButton(bounds, isOn: speed != .paused) { Self.drawArrows(1, in: $0, height: 12, $1) }
            case "speeds": Self.drawSpeeds(bounds, speed: speed, resumeSpeed: resumeSpeed)
            case "rating": Self.draw(Mood(rating: city.rating.value), in: bounds)
            case "demand": Self.drawDemand(bounds, city.demand)
            case "help": Self.drawHelp(bounds)
            case "ticker": ticker.draw(in: bounds)
            default: break
            }
        }
    }

    // The panel, shaded as a title bar is, with its top corners rounded, and the news strip and the figures inset in it.
    private func drawBackground() {
        let theme = Interface.theme, panel = panel, corner = Self.corner
        // Only the top of these shows: the rest is under the shading, or past the screen's bottom.
        func round(_ inset: Float, _ color: Color) {
            let bounds = Rectangle(x: panel.x + inset, y: panel.y + inset, width: panel.width - inset * 2, height: panel.height + corner)
            DrawRectangleRounded(bounds, corner * 2 / bounds.height, 12, color)
        }
        round(0, theme.border)
        round(1, theme.titleBar)
        DrawRectangleGradientV(
            Int(panel.x) + 1, Int(panel.y + corner), Int(panel.width) - 2, Int(panel.height - corner), theme.titleBar, theme.titleBarBottom ?? theme.titleBar)
        if let strip = bounds("ticker") { DrawRectangleRec(strip, Palette.newsStrip) }
        if let panel = bounds("infoPanel") { theme.fillRectangle(panel, theme.inputBackground) }
        for name in ["populationDivider", "fundsDivider", "dateDivider"] {
            if let divider = bounds(name) { DrawRectangleRec(divider, theme.titleBar) }
        }
    }

    /// Draws what the face or the balance under the pointer is, or what's next to unlock,
    /// over the tools, whose top is at `top`. Call after them.
    func drawHover(_ pointer: Vector2?, city: CitySimulation, top: Float) {
        guard let pointer else { return }
        if let face = bounds("rating"), CheckCollisionPointRec(pointer, face) {
            HoverText.draw([gameText.string(StatusText.mayorRating, DemandWindow.signed(city.rating.value))], over: face, top: top)
        } else if let balance = bounds("balance"), CheckCollisionPointRec(pointer, balance) {
            HoverText.draw([gameText.string(StatusText.yearly, Figures.change(city.budgetOutlook().yearEnd.cashFlow))], over: balance, top: top)
        } else if opensMilestones(), let population = bounds("population"), CheckCollisionPointRec(pointer, population) {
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

    // A pale button, or the accent when it's what the city is doing, and its picture in the colour that shows on it.
    private static func drawButton(_ bounds: Rectangle, isOn: Bool, dimmed: Bool = false, _ picture: (Rectangle, Color) -> Void) {
        let theme = Interface.theme
        theme.fillRectangle(bounds, isOn ? (dimmed ? Palette.speedResume : theme.accent) : theme.inputBackground)
        picture(bounds, isOn ? Palette.onAccent : theme.secondaryText)
    }

    private static func drawPause(_ bounds: Rectangle, _ color: Color) {
        let (x, y) = (bounds.x + bounds.width / 2, bounds.y + bounds.height / 2)
        for left in [x - 5, x + 1] { DrawRectangleRec(Rectangle(x: left, y: y - 6, width: 4, height: 12), color) }
    }

    private static func drawArrows(_ count: Int, in bounds: Rectangle, height: Float, _ color: Color) {
        let width = height * 0.75, y = bounds.y + bounds.height / 2
        var left = bounds.x + (bounds.width - width * Float(count)) / 2
        for _ in 0..<count {
            // raylib wants a triangle's corners anticlockwise.
            DrawTriangle(Vector2(x: left, y: y - height / 2), Vector2(x: left, y: y + height / 2), Vector2(x: left + width, y: y), color)
            left += width
        }
    }

    // A button for each speed, with an arrow more each time. While paused, the speed play brings back is dimmed.
    private static func drawSpeeds(_ bounds: Rectangle, speed: GameSpeed, resumeSpeed: GameSpeed) {
        let isPaused = speed == .paused, width = bounds.width / Float(speeds.count)
        for (index, each) in speeds.enumerated() {
            let button = Rectangle(x: bounds.x + Float(index) * width + 1, y: bounds.y, width: width - 2, height: bounds.height)
            drawButton(button, isOn: each == (isPaused ? resumeSpeed : speed), dimmed: isPaused) { drawArrows(index + 1, in: $0, height: 9, $1) }
        }
    }

    // Micropolis' demand meter on its side: each bar goes right from the middle when the city wants more
    // of the kind and left when it wants less, as far as its limit allows. A letter beside each says which
    // it is, so that isn't left to its colour.
    private static func drawDemand(_ bounds: Rectangle, _ demand: CityDemand) {
        let theme = Interface.theme, bold = Interface.boldTheme
        theme.fillRectangle(bounds, theme.inputBackground)
        theme.outlineRectangle(bounds, theme.border)
        let bars: [(value: Int, limit: Int, color: Color, letter: ToolText)] = [
            (demand.residential, CityDemand.residentialLimit, Palette.residentialDemand, .residentialShort),
            (demand.commercial, CityDemand.businessLimit, Palette.commercialDemand, .commercialShort),
            (demand.industrial, CityDemand.businessLimit, Palette.industrialDemand, .industrialShort),
        ]
        let track = Rectangle(x: bounds.x + 20, y: bounds.y + 5, width: bounds.width - 26, height: 10), step: Float = 16
        let middle = track.x + track.width / 2
        for (index, bar) in bars.enumerated() {
            let y = track.y + Float(index) * step
            DrawRectangleRec(Rectangle(x: track.x, y: y, width: track.width, height: track.height), Palette.meterUnlit)
            let length = (Float(min(max(bar.value, -bar.limit), bar.limit)) / Float(bar.limit) * track.width / 2).rounded()
            DrawRectangleRec(Rectangle(x: length >= 0 ? middle : middle + length, y: y, width: abs(length), height: track.height), bar.color)
            let letter = gameText.string(bar.letter)
            bold.drawText(
                letter, x: Int(bounds.x + 11) - bold.textWidth(of: letter, size: meterLetterSize) / 2, y: Int(y + (track.height - Float(meterLetterSize)) / 2),
                size: meterLetterSize, color: bar.color)
        }
        DrawRectangleRec(Rectangle(x: middle, y: bounds.y + 3, width: 1, height: bounds.height - 6), theme.secondaryText)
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
