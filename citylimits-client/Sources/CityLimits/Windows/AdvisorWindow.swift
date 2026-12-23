import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// One of the city's advisors (`Interface/advisor.uix`), and what they have to say. Their headlines
/// open into advice, with the way to what it's about; with none open, they introduce themselves. It
/// stays open beside the map while the city runs, and minimizes.
@MainActor
final class AdvisorWindow {
    /// What an advisor's advice leads to.
    enum Help: Hashable {
        case budget
        case demand
        /// The spot on the map where a condition is at its worst.
        case place(CityCondition)
    }

    // Everything the window says, so nothing is laid out again until some of it changes.
    private struct Shown: Hashable {
        var advisor: String
        var role: String
        var introduction: String
        var headlines: [String]
        var advice: [String]
        var open: Int?
        var help: Help?
    }

    // How many headlines the document has buttons for.
    private static let mostHeadlines = 8

    let frame: WindowFrame
    private let view = Interface.view("advisor", fallbackSize: Vector2(x: 440, y: 240))
    private let orders: CityOrders
    private let portraits: AdvisorPortraits
    private var advisor: AdvisorSpec?
    // The headline that's open, by its topic's id.
    private var openTopic: String?
    // What the advisor has to say, as far as there are buttons.
    private var listed: [AdvisorTopic] = []
    private var shown: Shown?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }
    /// What all the advisors have to say of the city now.
    var topics: () -> [AdvisorTopic] = { [] }
    /// Told when the player follows a piece of advice.
    var onHelp: ((Help) -> Void)?

    private var city: CitySimulation { orders.city }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        (self.orders, self.portraits) = (orders, portraits)
        frame = WindowFrame(view: view)
        frame.showsMinimizeButton = true
    }

    /// Opens it on an advisor, in place of the one it had.
    func open(_ advisor: AdvisorSpec, in windows: WindowManager) { open(advisor, topic: nil, in: windows) }

    /// Opens it on what an advisor has to say of a topic. When that's no longer so, they're there
    /// with whatever else they have.
    func open(on topic: AdvisorTopic, in windows: WindowManager) {
        guard let advisor = city.definitions.advisors.first(where: { $0.id == topic.advisor }) else { return }
        open(advisor, topic: topic.id, in: windows)
    }

    private func open(_ advisor: AdvisorSpec, topic: String?, in windows: WindowManager) {
        (self.advisor, openTopic) = (advisor, topic)
        refresh()
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event { press(name) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    private static func headline(_ index: Int) -> String { "topic\(index + 1)" }

    private func press(_ name: String) {
        if let index = listed.indices.first(where: { name == Self.headline($0) }) {
            // A second press on the open one folds it away.
            openTopic = openTopic == listed[index].id ? nil : listed[index].id
            refresh()
        } else if name == "help", let topic = listed.first(where: { $0.id == openTopic }), let help = Self.help(with: topic) {
            onHelp?(help)
        }
    }

    // Good news needs no help, so it leads nowhere on the map.
    private static func help(with topic: AdvisorTopic) -> Help? {
        switch topic.condition {
        case .budgetTrouble, .taxRate, .roadFunding, .fireFunding, .policeFunding, .funds: return .budget
        case .residentialDemand, .commercialDemand, .industrialDemand: return .demand
        case .brownout, .unpowered, .crime, .pollution, .fires, .traffic:
            if case .below = topic.limit { return nil }
            return .place(topic.condition)
        case .population, .month, .powerPlants, .nuclearPlants, .fireStations, .policeStations: return nil
        }
    }

    /// Puts what they say in step with the city. Call each frame while it's open.
    func refresh() {
        guard let advisor else { return }
        let mayor = mayorTitle()
        listed = Array(topics().filter { $0.advisor == advisor.id }.prefix(Self.mostHeadlines))
        let said = listed.compactMap { gameText.advice(on: $0, in: city, mayor: mayor) }
        // Every topic has words: the game's, or its mod's.
        guard said.count == listed.count else { return }
        let words = gameText.words(for: advisor, mayor: mayor, city: city.name)
        let open = listed.firstIndex { $0.id == openTopic }
        let now = Shown(
            advisor: advisor.id, role: words.role, introduction: words.introduction, headlines: said.map(\.headline), advice: said.map(\.advice),
            open: open, help: open.flatMap { Self.help(with: listed[$0]) })
        guard now != shown else { return }
        shown = now
        show(now, of: advisor)
    }

    private func show(_ now: Shown, of advisor: AdvisorSpec) {
        frame.title = advisor.name
        view.setImage(portraits.portrait(of: advisor), named: "portrait")
        view.setText(now.role, named: "role")
        view.setText(roomy(now.open.map { now.advice[$0] } ?? now.introduction, among: now.advice + [now.introduction]), named: "words")
        for index in 0..<Self.mostHeadlines {
            let name = Self.headline(index)
            view.setHidden(!now.headlines.indices.contains(index), named: name)
            guard now.headlines.indices.contains(index) else { continue }
            let room = (view.bounds(named: name, at: .zero)?.width ?? 0) - 16
            view.setText(Interface.shortened(now.headlines[index], size: Interface.theme.textSizes.body, to: room), named: name)
            view.setSelected(index == now.open, named: name)
        }
        view.setHidden(now.help == nil, named: "help")
        if let help = now.help {
            let text: AdvisorText = switch help {
            case .budget: .openBudget
            case .demand: .openDemand
            case .place: .showPlace
            }
            view.setText(gameText.string(text), named: "help")
        }
        view.fitHeight()
    }

    // The words with empty lines under them, up to as many as the longest has, so the headlines
    // stay where they are as one opens and another closes.
    private func roomy(_ words: String, among all: [String]) -> String {
        let width = Int(view.bounds(named: "words", at: .zero)?.width ?? 0)
        func lines(_ text: String) -> Int { Interface.theme.wrappedLines(for: text, size: Interface.theme.textSizes.body, maximumWidth: width).count }
        return words + String(repeating: "\n", count: max(0, (all.map(lines).max() ?? 0) - lines(words)))
    }

    /// Draws the window, with an edge around the portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        view.outline("portrait", in: window)
    }
}
