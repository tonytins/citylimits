import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

extension UIView {
    /// Where its window starts to sit in the middle of the screen.
    var middleOfScreen: Vector2 {
        Vector2(x: (Float(GetScreenWidth()) - windowSize.x) / 2, y: (Float(GetScreenHeight()) - windowSize.y) / 2)
    }

    /// Shows `text` in the control called `name`, or in its red twin, `name` + "Warning", hiding
    /// the other, since a document's colours are fixed by its styles.
    func show(_ text: String, named name: String, warning: Bool) {
        let shown = warning ? name + "Warning" : name
        setText(text, named: shown)
        setHidden(warning, named: name)
        setHidden(!warning, named: name + "Warning")
    }

    /// Shows money gained in the control called `name` + "Good", which is green, and money lost in
    /// `name` + "Warning", which is red. Neither, or `otherwise` for no amount, goes in `name`. An
    /// amount of something else is put in other `words`.
    func showChange(_ amount: Int?, named name: String, otherwise: String = "", as words: (Int) -> String = Figures.change) {
        let text = amount.map(words) ?? otherwise
        let change = amount ?? 0
        for (twin, isShown) in [(name, change == 0), (name + "Good", change > 0), (name + "Warning", change < 0)] {
            setText(text, named: twin)
            setHidden(!isShown, named: twin)
        }
    }

    /// What's in a field, without the spaces around it.
    func trimmed(_ name: String) -> String { (text(named: name) ?? "").trimmingCharacters(in: .whitespaces) }

    /// Wraps `text` to the width of the control called `name`, at the size its style gives,
    /// keeping its own line breaks.
    func setWrapped(_ text: String, named name: String, fontSize: Int? = nil) {
        let width = Int(bounds(named: name, at: .zero)?.width ?? 300)
        let size = fontSize ?? theme.textSizes.body
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).flatMap { line in
            line.isEmpty ? [""] : theme.wrappedLines(for: String(line), size: size, maximumWidth: width)
        }
        setText(lines.joined(separator: "\n"), named: name)
    }
}

/// Closes or minimizes a window that asks, as most of the game's windows want.
@MainActor
func closeOrMinimize(_ event: WindowFrame.Event, _ frame: WindowFrame, in windows: WindowManager) {
    switch event {
    case .closeRequested: windows.close(frame)
    case .minimizeRequested: windows.minimize(frame)
    default: break
    }
}

extension UIView {
    /// Makes the window as high as what it shows, over the margin every window has, and never lower
    /// than its document's least height.
    func fitHeight() { setWindowSize(Vector2(x: windowSize.x, y: fittingHeight(margin: 12))) }

    /// Makes a window someone speaks in as high as what it shows, over its answers, which keep to its
    /// bottom, 24 high in a margin of their own. `panel`, the pale one behind what's `said`, takes the
    /// room that's left, and `figuresPanel` goes behind the `figures` between it and the answers.
    func fitSpeech(showsFigures: Bool = false) {
        let (margin, padding, answers): (Float, Float, Float) = (12, 10, 48)
        for panel in ["panel", "figuresPanel"] { setBounds(Rectangle(x: 0, y: 0, width: 0, height: 0), named: panel) }
        setHidden(!showsFigures, named: "figures")
        let figures = showsFigures ? (bounds(named: "figures", at: .zero)?.height ?? 0) + padding * 2 + margin : 0
        setWindowSize(Vector2(x: windowSize.x, y: fittingHeight(margin: figures + answers)))
        if let said = bounds(named: "said", at: .zero) {
            let behind = Rectangle(x: said.x - padding, y: said.y, width: said.width + padding * 2, height: windowSize.y - answers - figures - said.y)
            setBounds(behind, named: "panel")
        }
        if showsFigures, let place = bounds(named: "figures", at: .zero) {
            let behind = Rectangle(x: place.x - padding, y: place.y - padding, width: place.width + padding * 2, height: place.height + padding * 2)
            setBounds(behind, named: "figuresPanel")
        }
    }

    /// Fills a place the document leaves for it with a colour, in a window drawn at `window`.
    func fill(_ place: String, with color: Color, in window: Rectangle) {
        let content = WindowFrame.content(in: window)
        guard let bounds = bounds(named: place, at: Vector2(x: content.x, y: content.y)) else { return }
        DrawRectangleRec(bounds, color)
    }

    /// Draws an edge around a picture, in a window drawn at `window`.
    func outline(_ picture: String, in window: Rectangle) {
        let content = WindowFrame.content(in: window)
        guard let place = bounds(named: picture, at: Vector2(x: content.x, y: content.y)) else { return }
        DrawRectangleLinesEx(place, 1, Interface.theme.border)
    }
}

/// A yes-or-no question in a modal window that dims what's behind it. One window serves every
/// question: whoever asks passes the answers' labels and what to do with the answer.
@MainActor
final class ConfirmWindow {
    let frame: WindowFrame
    private let view = Interface.view("confirm", fallbackSize: Vector2(x: 380, y: 132))
    private var answer: ((Bool) -> Void)?

    init() {
        frame = Interface.frame(view)
        // A question needs an answer, so the window closes only through one of its buttons.
        frame.showsCloseButton = false
    }

    func ask(
        _ title: String, _ question: String, yes: String, no: String,
        in windows: WindowManager, then answer: @escaping (Bool) -> Void
    ) {
        frame.title = title
        view.setWrapped(question, named: "message")
        view.setText(yes, named: "yes")
        view.setText(no, named: "no")
        self.answer = answer
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "yes")): finish(true, in: windows)
            case .view(.pressed(control: "no")): finish(false, in: windows)
            default: break
            }
        }
    }

    private func finish(_ isYes: Bool, in windows: WindowManager) {
        windows.close(frame)
        let answer = self.answer
        self.answer = nil
        answer?(isYes)
    }
}

/// Something the player reads before going on, in a modal window that dims what's behind it.
@MainActor
final class NoticeWindow {
    let frame: WindowFrame
    private let view = Interface.view("notice", fallbackSize: Vector2(x: 380, y: 200))

    init() {
        frame = Interface.frame(view)
    }

    func show(_ title: String, _ message: String, in windows: WindowManager) {
        frame.title = title
        view.setWrapped(message, named: "message")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "ok")), .closeRequested: windows.close(frame)
            default: break
            }
        }
    }
}

/// Demand over time, in a window that stays open beside the map and minimizes.
@MainActor
final class DemandWindow {
    let frame: WindowFrame
    private let view = Interface.view("demand", fallbackSize: Vector2(x: 420, y: 300))
    private let city: CitySimulation

    init(city: CitySimulation) {
        self.city = city
        frame = Interface.frame(view, title: gameText.string(DemandText.title))
        frame.showsMinimizeButton = true
    }

    func open(in windows: WindowManager) {
        windows.open(frame) { [unowned self, unowned windows] event in closeOrMinimize(event, frame, in: windows) }
    }

    /// Shows the demand as it stands, and draws the chart into the document's region.
    func show() {
        let demand = city.demand, census = city.census
        view.setText(Self.span(demand.historyCount), named: "span")
        view.setText(gameText.string(SharedText.residentialDemand, Self.signed(demand.residential)), named: "residential")
        view.setText(gameText.string(SharedText.commercialDemand, Self.signed(demand.commercial)), named: "commercial")
        view.setText(gameText.string(SharedText.industrialDemand, Self.signed(demand.industrial)), named: "industrial")
        view.setText(
            gameText.string(
                DemandText.pulls, Self.signed(demand.residentialPull), Self.signed(demand.commercialPull),
                Self.signed(demand.industrialPull)),
            named: "pulls")
        view.setText(gameText.string(DemandText.taxes, city.budget.taxRate, Self.signed(demand.taxPushApplied)), named: "taxes")
        view.setText(
            gameText.string(DemandText.ratios, Self.twoPlaces(demand.jobsPerResident), Self.twoPlaces(demand.workersPerJob)),
            named: "ratios")
        let caps = city.facilities.caps
        view.show(Self.heldBack(caps), named: "heldBack", warning: !caps.isEmpty)
        view.setText(gameText.string(SharedText.population, Figures.count(census.cityPopulation)), named: "population")
        view.setText(Figures.breakdown(census), named: "breakdown")
    }

    /// Draws the chart into its region, over the window drawn in `window`. Hudini's frames draw
    /// their views with no way into a region, so the session calls this right after the frame.
    func drawChart(window: Rectangle) {
        let content = WindowFrame.content(in: window)
        guard let chart = view.bounds(named: "chart", at: Vector2(x: content.x, y: content.y)) else { return }
        let demand = city.demand
        Interface.theme.fillRectangle(chart, Interface.theme.inputBackground)
        let middle = chart.y + chart.height / 2
        DrawLineV(Vector2(x: chart.x, y: middle), Vector2(x: chart.x + chart.width, y: middle), Interface.theme.border)
        let count = demand.historyCount
        guard count >= 2 else {
            let waiting = gameText.string(DemandText.chartWaiting)
            Interface.theme.drawText(waiting, x: Int(chart.x + (chart.width - Float(Interface.theme.textWidth(of: waiting, size: 12))) / 2), y: Int(middle) - 14, size: 12, color: Interface.theme.secondaryText)
            return
        }
        // Three plain lines, oldest on the left, each against its own limit, so the middle is no
        // demand either way.
        let lines: [([Int], Int, Color)] = [
            (demand.residentialHistory, CityDemand.residentialLimit, Palette.residentialDemand),
            (demand.commercialHistory, CityDemand.businessLimit, Palette.commercialDemand),
            (demand.industrialHistory, CityDemand.businessLimit, Palette.industrialDemand),
        ]
        let step = chart.width / Float(count - 1)
        for (history, limit, color) in lines {
            func point(_ ago: Int) -> Vector2 {
                let share = Float(min(max(history[ago], -limit), limit)) / Float(limit)
                return Vector2(x: chart.x + Float(count - 1 - ago) * step, y: middle - share * (chart.height / 2 - 2))
            }
            var previous = point(count - 1)
            for ago in stride(from: count - 2, through: 0, by: -1) {
                let next = point(ago)
                DrawLineEx(previous, next, 2, color)
                previous = next
            }
        }
        Interface.theme.outlineRectangle(chart, Interface.theme.border)
    }

    private static func span(_ updates: Int) -> String {
        let months = max(updates - 1, 0) / 2
        switch months {
        case ..<1: return gameText.string(DemandText.underAMonth)
        case 1: return gameText.string(DemandText.lastMonth)
        case ..<24: return gameText.string(DemandText.lastMonths, months)
        default: return gameText.string(DemandText.lastYears, months / 12)
        }
    }

    private static func heldBack(_ caps: DemandCaps) -> String {
        guard !caps.isEmpty else { return gameText.string(DemandText.nothingHeld) }
        var wants: [String] = []
        if caps.contains(.residential) { wants.append(gameText.string(DemandText.wantsStadium)) }
        if caps.contains(.commercial) { wants.append(gameText.string(DemandText.wantsAirport)) }
        if caps.contains(.industrial) { wants.append(gameText.string(DemandText.wantsSeaport)) }
        return gameText.string(DemandText.heldAtZero, wants.joined(separator: ", "))
    }

    static func signed(_ value: Int) -> String { value > 0 ? "+\(Figures.count(value))" : Figures.count(value) }

    private static func twoPlaces(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        let fraction = abs(hundredths % 100)
        return "\(hundredths / 100).\(fraction < 10 ? "0" : "")\(fraction)"
    }
}

/// What each key and press does, and how a scenario is made, in a window that stays open beside
/// the map and minimizes.
@MainActor
final class HelpWindow {
    let frame: WindowFrame
    private let view = Interface.view("help", fallbackSize: Vector2(x: 520, y: 520))

    init() {
        frame = Interface.frame(view, title: gameText.string(HelpText.title))
        frame.showsMinimizeButton = true
        #if os(macOS)
        view.setText(gameText.string(HelpText.saveControlMac), named: "key6")
        view.setText(gameText.string(HelpText.loadControlMac), named: "key7")
        view.setText(gameText.string(HelpText.undoControlMac), named: "keyUndo")
        #endif
    }

    /// Opens help, or closes it when it's already open.
    func toggle(in windows: WindowManager) {
        if windows.isOpen(frame), !windows.isMinimized(frame) {
            windows.close(frame)
            return
        }
        windows.open(frame) { [unowned self, unowned windows] event in
            closeOrMinimize(event, frame, in: windows)
        }
    }
}
