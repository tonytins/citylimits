import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Who the mayor can meet (`Interface/meet.uix`): the city's advisors, by their portraits, and what
/// the one picked has to say. Their headlines open into advice, with the way to what it's about; with
/// none open, they introduce themselves. It stays open beside the map and minimizes.
@MainActor
final class MeetWindow {
    /// What an advisor's advice leads to.
    enum Help: Hashable {
        case budget
        case demand
        /// The spot on the map where a condition is at its worst.
        case place(CityCondition)
    }

    // Everything the window says, so nothing is laid out again until some of it changes.
    private struct Shown: Hashable {
        var mayor: String
        var city: String
        var headlines: [String]
        var open: Int?
        var words: String
    }

    // Out of the middle, and clear of the Query window's corner.
    private static let start = Vector2(x: 60, y: 60)
    private static let margin: Float = 12
    private static let lineHeight: Float = 18
    private static let headlineHeight: Float = 24
    // How many headlines the document has buttons for.
    private static let mostHeadlines = 8

    let frame: WindowFrame
    private let view = Interface.view("meet", fallbackSize: Vector2(x: 452, y: 260))
    private let city: CitySimulation
    private let portraits: AdvisorPortraits
    private var picked = 0
    // The headline that's open, by its topic's id.
    private var openTopic: String?
    // What everyone has to say, and the picked one's part of it that has a button.
    private var standing: [AdvisorTopic] = []
    private var listed: [AdvisorTopic] = []
    private var shown: Shown?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }
    /// What the advisors have to say of the city now.
    var topics: () -> [AdvisorTopic] = { [] }
    /// Told when the player follows a piece of advice.
    var onHelp: ((Help) -> Void)?

    private var advisors: [AdvisorSpec] { city.definitions.advisors }

    init(city: CitySimulation, portraits: AdvisorPortraits) {
        (self.city, self.portraits) = (city, portraits)
        frame = WindowFrame(view: view, title: gameText.string(AdvisorText.title))
        frame.showsMinimizeButton = true
        for index in 0..<SpecFormat.maxAdvisors {
            let name = Self.button(index)
            view.setHidden(!advisors.indices.contains(index), named: name)
            guard advisors.indices.contains(index), let place = view.bounds(named: name, at: .zero) else { continue }
            // Under the portrait, where it's what the screen's snapshot calls the button.
            view.setText(Interface.shortened(advisors[index].name, size: Interface.theme.textSizes.body, to: place.width - 8), named: name)
        }
    }

    /// Opens it, or closes it when it's on the screen.
    func toggle(in windows: WindowManager) {
        if isShown(in: windows) { windows.close(frame) } else { open(in: windows) }
    }

    /// Opens it on what an advisor has to say of a topic. When that's no longer so, they're there
    /// with whatever else they have.
    func open(on topic: AdvisorTopic, in windows: WindowManager) {
        guard let index = advisors.firstIndex(where: { $0.id == topic.advisor }) else { return }
        (picked, openTopic) = (index, topic.id)
        open(in: windows)
    }

    private func open(in windows: WindowManager) {
        refresh()
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event { press(name) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    private static func button(_ index: Int) -> String { "advisor\(index + 1)" }
    private static func headline(_ index: Int) -> String { "topic\(index + 1)" }

    private func press(_ name: String) {
        if let index = advisors.indices.first(where: { name == Self.button($0) }) {
            (picked, openTopic) = (index, nil)
        } else if let index = listed.indices.first(where: { name == Self.headline($0) }) {
            // A second press on the open one folds it away.
            openTopic = openTopic == listed[index].id ? nil : listed[index].id
        } else if name == "help", let topic = listed.first(where: { $0.id == openTopic }), let help = Self.help(with: topic) {
            onHelp?(help)
        }
        refresh()
    }

    // Good news needs no help, so it leads nowhere on the map.
    private static func help(with topic: AdvisorTopic) -> Help? {
        switch topic.condition {
        case .budgetTrouble, .taxRate, .roadFunding, .fireFunding, .policeFunding: return .budget
        case .residentialDemand, .commercialDemand, .industrialDemand: return .demand
        case .brownout, .crime, .pollution, .fires, .traffic:
            if case .below = topic.limit { return nil }
            return .place(topic.condition)
        case .population: return nil
        }
    }

    /// Puts what they say in step with the city. Call while it's on the screen.
    func refresh() {
        guard advisors.indices.contains(picked) else { return }
        let (mayor, advisor) = (mayorTitle(), advisors[picked])
        standing = topics()
        listed = Array(standing.filter { $0.advisor == advisor.id }.prefix(Self.mostHeadlines))
        let said = listed.compactMap { gameText.advice(on: $0, in: city, mayor: mayor) }
        // Every topic has words: the game's, or its mod's.
        guard said.count == listed.count else { return }
        let open = listed.firstIndex { $0.id == openTopic }
        let words = gameText.words(for: advisor, mayor: mayor, city: city.name)
        let now = Shown(mayor: mayor, city: city.name, headlines: said.map(\.headline), open: open, words: open.map { said[$0].advice } ?? words.introduction)
        guard now != shown else { return }
        shown = now
        lay(out: now, advisor: advisor, role: words.role, help: open.flatMap { Self.help(with: listed[$0]) })
    }

    // Stacks what's said under the last line of portraits, and ends the window below it.
    private func lay(out now: Shown, advisor: AdvisorSpec, role: String, help: Help?) {
        let size = Interface.theme.textSizes.body
        let width = view.windowSize.x - Self.margin * 2
        var y = (view.bounds(named: Self.button(advisors.count - 1), at: .zero).map { $0.y + $0.height } ?? 0) + Self.margin
        func place(_ name: String, _ text: String, height: Float) {
            guard var bounds = view.bounds(named: name, at: .zero) else { return }
            (bounds.y, bounds.height) = (y, height)
            view.setBounds(bounds, named: name)
            view.setText(text, named: name)
        }
        func fitted(_ text: String, _ room: Float) -> String { Interface.shortened(text, size: size, to: room) }

        place("name", fitted(advisor.name, width), height: Self.lineHeight)
        y += Self.lineHeight
        place("role", fitted(role, width), height: Self.lineHeight)
        y += Self.lineHeight + Self.margin / 2
        for index in 0..<Self.mostHeadlines {
            let name = Self.headline(index)
            view.setHidden(!now.headlines.indices.contains(index), named: name)
            guard now.headlines.indices.contains(index) else { continue }
            place(name, fitted(now.headlines[index], width - Self.margin), height: Self.headlineHeight - 4)
            view.setSelected(index == now.open, named: name)
            y += Self.headlineHeight
        }
        if !now.headlines.isEmpty { y += Self.margin / 2 }
        let lines = Interface.theme.wrappedLines(for: now.words, size: size, maximumWidth: Int(width))
        place("words", lines.joined(separator: "\n"), height: Float(lines.count) * Self.lineHeight)
        y += Float(lines.count) * Self.lineHeight + Self.margin
        view.setHidden(help == nil, named: "help")
        if let help {
            let text: AdvisorText = switch help {
            case .budget: .openBudget
            case .demand: .openDemand
            case .place: .showPlace
            }
            place("help", gameText.string(text), height: 22)
            y += 22 + Self.margin
        }
        view.setWindowSize(Vector2(x: view.windowSize.x, y: y))
    }

    /// Draws the window, with the portraits over their buttons, and a dot on whoever has something
    /// to say.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let content = WindowFrame.content(in: window)
        let theme = Interface.theme
        for (index, advisor) in advisors.enumerated() {
            guard let place = view.bounds(named: Self.button(index), at: Vector2(x: content.x, y: content.y)) else { continue }
            if let portrait = portraits.portrait(of: advisor) {
                DrawTexturePro(portrait, Rectangle(x: 0, y: 0, width: Float(portrait.width), height: Float(portrait.height)), place, .zero, 0, .white)
            } else {
                drawSilhouette(in: place)
            }
            DrawRectangleLinesEx(place, index == picked ? 3 : 1, index == picked ? theme.accent : theme.border)
            if standing.contains(where: { $0.advisor == advisor.id }) {
                let dot = Vector2(x: place.x + place.width - 8, y: place.y + 8)
                DrawCircleV(dot, 5, theme.border)
                DrawCircleV(dot, 4, Palette.newsAdvisory)
            }
        }
    }

    // Someone with no portrait: a head and shoulders in one colour.
    private func drawSilhouette(in place: Rectangle) {
        let theme = Interface.theme
        DrawRectangleRec(place, theme.selectedItem)
        let middle = place.x + place.width / 2
        DrawCircleSector(Vector2(x: middle, y: place.y + place.height * 0.4), place.width * 0.2, 0, 360, 48, theme.border)
        DrawCircleSector(Vector2(x: middle, y: place.y + place.height), place.width * 0.36, 180, 360, 48, theme.border)
    }
}
