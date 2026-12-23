import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Who the mayor can meet (`Interface/meet.uix`): the city's advisors, by their portraits, the
/// residents with a petition, and what the one picked has to say. An advisor's headlines open into
/// advice, with the way to what it's about; with none open, they introduce themselves. A petition is
/// enacted or turned down, or for a deal, leads to a place for its building, and while one is open the portraits ask what an advisor thinks of it. It stays open beside the map and minimizes.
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
        var petitions: [String]
        var openPetition: Int?
        var name: String
        var role: String
        var headlines: [String] = []
        var open: Int?
        var words: String
        // What the open petition would do, under its petitioner's words, and the way to agree to it.
        var effects: [String] = []
        var agree = AdvisorText.enact
        // Who was asked about it, and what they think.
        var asked: String?
        var opinion = ""
        var help: Help?
    }

    // Out of the middle, and clear of the Query window's corner.
    private static let start = Vector2(x: 60, y: 60)
    private static let margin: Float = 12
    private static let lineHeight: Float = 18
    private static let headlineHeight: Float = 24
    private static let buttonHeight: Float = 22
    // How many headlines, and petitions, the document has buttons for.
    private static let mostHeadlines = 8
    private static let mostPetitions = 8
    private static let portraitSize: Float = 50

    let frame: WindowFrame
    private let view = Interface.view("meet", fallbackSize: Vector2(x: 452, y: 260))
    private let orders: CityOrders
    private let portraits: AdvisorPortraits
    private var picked = 0
    // The headline that's open, by its topic's id.
    private var openTopic: String?
    // What everyone has to say, and the picked one's part of it that has a button.
    private var standing: [AdvisorTopic] = []
    private var listed: [AdvisorTopic] = []
    // The petition that's open, by its id. While one is, no advisor is.
    private var openPetition: String?
    private var asked: [Petition] = []
    // The advisor asked about the open petition.
    private var consulted: Int?
    // Where the open petition's portrait goes in the window.
    private var petitionerPlace: Rectangle?
    private var shown: Shown?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }
    /// What the advisors have to say of the city now.
    var topics: () -> [AdvisorTopic] = { [] }
    /// The petitions that wait for an answer.
    var petitions: () -> [Petition] = { [] }
    /// Told when the player follows a piece of advice.
    var onHelp: ((Help) -> Void)?
    /// Told when the player takes a deal, for them to place its building.
    var onPlace: ((BuildingSpec) -> Void)?

    private var city: CitySimulation { orders.city }
    private var advisors: [AdvisorSpec] { city.definitions.advisors }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        (self.orders, self.portraits) = (orders, portraits)
        frame = WindowFrame(view: view, title: gameText.string(AdvisorText.title))
        frame.showsMinimizeButton = true
        view.setText(gameText.string(AdvisorText.petitions), named: "petitions")
        view.setText(gameText.string(AdvisorText.turnDown), named: "turnDown")
        view.setText(gameText.string(AdvisorText.ask), named: "ask")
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
        (picked, openTopic, openPetition) = (index, topic.id, nil)
        open(in: windows)
    }

    /// Opens it on a petition.
    func open(on petition: Petition, in windows: WindowManager) {
        (openPetition, consulted) = (petition.id, nil)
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
    private static func petition(_ index: Int) -> String { "petition\(index + 1)" }

    private func press(_ name: String) {
        if let index = advisors.indices.first(where: { name == Self.button($0) }) {
            if openPetition != nil {
                // A second press folds away what they think.
                consulted = consulted == index ? nil : index
            } else {
                (picked, openTopic) = (index, nil)
            }
        } else if let index = asked.indices.first(where: { name == Self.petition($0) }) {
            // A second press goes back to the advisor.
            (openPetition, consulted) = (openPetition == asked[index].id ? nil : asked[index].id, nil)
        } else if let index = listed.indices.first(where: { name == Self.headline($0) }) {
            // A second press on the open one folds it away.
            openTopic = openTopic == listed[index].id ? nil : listed[index].id
        } else if name == "help", let topic = listed.first(where: { $0.id == openTopic }), let help = Self.help(with: topic) {
            onHelp?(help)
        } else if name == "enact", let petition = asked.first(where: { $0.id == openPetition }) {
            switch petition {
            case .ordinance(let ordinance): orders.give(.setOrdinance(ordinance.id, enacted: true))
            case .taxCut(let cut): orders.give(.cutTax(to: cut.to))
            case .deal(let building, _): onPlace?(building)
            }
        } else if name == "turnDown", let openPetition {
            orders.give(.declinePetition(openPetition))
        } else if name == "ask", let petition = asked.first(where: { $0.id == openPetition }) {
            consulted = firstToAsk(about: petition)
        }
        refresh()
    }

    // Whoever looks after what the petition is about, or else the last one picked.
    private func firstToAsk(about petition: Petition) -> Int {
        let topic = city.definitions.advisorTopics.first { $0.condition == petition.spec?.condition }
        return advisors.firstIndex { $0.id == topic?.advisor } ?? picked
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
        let mayor = mayorTitle()
        (standing, listed) = (topics(), [])
        asked = Array(petitions().prefix(Self.mostPetitions))
        let told = asked.map { gameText.words(for: $0, in: city, mayor: mayor) }
        // One that was answered, or isn't wanted any more, gives way to the advisor.
        let index = asked.firstIndex { $0.id == openPetition }
        if index == nil { (openPetition, consulted) = (nil, nil) }
        var now = Shown(mayor: mayor, city: city.name, petitions: told.map { "\($0.petitioner): \($0.wanted)" }, openPetition: index, name: "", role: "", words: "")
        if let index {
            let petition = asked[index]
            (now.name, now.role, now.words) = (told[index].petitioner, told[index].wanted, told[index].plea)
            switch petition {
            case .ordinance(let ordinance):
                now.effects = [ordinance.description, CityPanelWindow.effects(of: ordinance)].compactMap { $0 }
            case .taxCut(let cut):
                now.effects = [CityPanelWindow.list(cut.effects, of: gameText.taxes(of: cut))]
                now.agree = .agree
            case .deal(let building, let deal):
                now.effects = gameText.terms(of: building, deal)
                now.agree = .choosePlace
            }
            if let money = gameText.yearlyMoney(of: petition, in: city) { now.effects.append(money) }
            if let consulted, advisors.indices.contains(consulted) {
                now.asked = advisors[consulted].name
                now.opinion = gameText.opinion(of: advisors[consulted], on: petition, in: city, mayor: mayor)
            }
        } else {
            guard advisors.indices.contains(picked) else { return }
            let advisor = advisors[picked]
            listed = Array(standing.filter { $0.advisor == advisor.id }.prefix(Self.mostHeadlines))
            let said = listed.compactMap { gameText.advice(on: $0, in: city, mayor: mayor) }
            // Every topic has words: the game's, or its mod's.
            guard said.count == listed.count else { return }
            let words = gameText.words(for: advisor, mayor: mayor, city: city.name)
            now.open = listed.firstIndex { $0.id == openTopic }
            (now.name, now.role, now.headlines) = (advisor.name, words.role, said.map(\.headline))
            now.words = now.open.map { said[$0].advice } ?? words.introduction
            now.help = now.open.flatMap { Self.help(with: listed[$0]) }
        }
        guard now != shown else { return }
        shown = now
        lay(out: now)
    }

    // Stacks the petitions, and then what's said, under the last line of portraits, and ends the
    // window below it.
    private func lay(out now: Shown) {
        let size = Interface.theme.textSizes.body
        let left = Self.margin
        let width = view.windowSize.x - left * 2
        var y = (view.bounds(named: Self.button(advisors.count - 1), at: .zero).map { $0.y + $0.height } ?? 0) + Self.margin
        func place(_ name: String, _ text: String, height: Float, indent: Float = 0) {
            view.setBounds(Rectangle(x: left + indent, y: y, width: width - indent, height: height), named: name)
            view.setText(text, named: name)
        }
        func lift(_ name: String) {
            guard var bounds = view.bounds(named: name, at: .zero) else { return }
            bounds.y = y
            view.setBounds(bounds, named: name)
        }
        func fitted(_ text: String, _ room: Float) -> String { Interface.shortened(text, size: size, to: room) }
        func stack(_ rows: [String], _ most: Int, selected: Int?, name: (Int) -> String) {
            for index in 0..<most {
                view.setHidden(!rows.indices.contains(index), named: name(index))
                guard rows.indices.contains(index) else { continue }
                place(name(index), fitted(rows[index], width - Self.margin), height: Self.headlineHeight - 4)
                view.setSelected(index == selected, named: name(index))
                y += Self.headlineHeight
            }
            if !rows.isEmpty { y += Self.margin / 2 }
        }
        func write(_ name: String, _ lines: [String]) {
            place(name, lines.joined(separator: "\n"), height: Float(lines.count) * Self.lineHeight)
            y += Float(lines.count) * Self.lineHeight
        }
        func wrapped(_ text: String) -> [String] { Interface.theme.wrappedLines(for: text, size: size, maximumWidth: Int(width)) }

        view.setHidden(now.petitions.isEmpty, named: "petitions")
        if !now.petitions.isEmpty {
            lift("petitions")
            y += Self.lineHeight
        }
        stack(now.petitions, Self.mostPetitions, selected: now.openPetition, name: Self.petition)

        // A petitioner's portrait is beside their name, as they have none above.
        let isPetition = now.openPetition != nil
        petitionerPlace = isPetition ? Rectangle(x: left, y: y, width: Self.portraitSize, height: Self.portraitSize) : nil
        let indent = isPetition ? Self.portraitSize + Self.margin : 0
        let top = y
        if isPetition { y += (Self.portraitSize - Self.lineHeight * 2) / 2 }
        place("name", fitted(now.name, width - indent), height: Self.lineHeight, indent: indent)
        y += Self.lineHeight
        place("role", fitted(now.role, width - indent), height: Self.lineHeight, indent: indent)
        y = isPetition ? top + Self.portraitSize + Self.margin / 2 : y + Self.lineHeight + Self.margin / 2

        stack(now.headlines, Self.mostHeadlines, selected: now.open, name: Self.headline)
        write("words", wrapped(now.words))
        view.setHidden(!isPetition, named: "effects")
        if isPetition {
            y += Self.margin / 2
            write("effects", now.effects.flatMap(wrapped))
        }
        for name in ["asked", "opinion"] { view.setHidden(now.asked == nil, named: name) }
        if let asked = now.asked {
            y += Self.margin
            write("asked", [fitted(asked, width)])
            write("opinion", wrapped(now.opinion))
        }
        y += Self.margin

        view.setHidden(now.help == nil, named: "help")
        for name in ["enact", "turnDown"] { view.setHidden(!isPetition, named: name) }
        view.setText(gameText.string(now.agree), named: "enact")
        view.setHidden(!isPetition || now.asked != nil, named: "ask")
        if let help = now.help {
            let text: AdvisorText = switch help {
            case .budget: .openBudget
            case .demand: .openDemand
            case .place: .showPlace
            }
            view.setText(gameText.string(text), named: "help")
            lift("help")
        } else if isPetition {
            for name in ["enact", "turnDown", "ask"] { lift(name) }
        }
        if isPetition || now.help != nil { y += Self.buttonHeight + Self.margin }
        view.setWindowSize(Vector2(x: view.windowSize.x, y: y))
    }

    /// Draws the window, with the portraits over their buttons, a dot on whoever has something to
    /// say, and an open petition's petitioner.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let content = WindowFrame.content(in: window)
        let theme = Interface.theme
        for (index, advisor) in advisors.enumerated() {
            guard let place = view.bounds(named: Self.button(index), at: Vector2(x: content.x, y: content.y)) else { continue }
            draw(portraits.portrait(of: advisor), in: place, isPicked: index == (openPetition == nil ? picked : consulted))
            if standing.contains(where: { $0.advisor == advisor.id }) {
                let dot = Vector2(x: place.x + place.width - 8, y: place.y + 8)
                DrawCircleV(dot, 5, theme.border)
                DrawCircleV(dot, 4, Palette.newsAdvisory)
            }
        }
        if let place = petitionerPlace, let petition = asked.first(where: { $0.id == openPetition }) {
            let portrait = city.definitions.petitioner(for: petition).flatMap { portraits.portrait(of: $0) }
            draw(portrait, in: Rectangle(x: content.x + place.x, y: content.y + place.y, width: place.width, height: place.height), isPicked: false)
        }
    }

    private func draw(_ portrait: Texture2D?, in place: Rectangle, isPicked: Bool) {
        if let portrait {
            DrawTexturePro(portrait, Rectangle(x: 0, y: 0, width: Float(portrait.width), height: Float(portrait.height)), place, .zero, 0, .white)
        } else {
            drawSilhouette(in: place)
        }
        let theme = Interface.theme
        DrawRectangleLinesEx(place, isPicked ? 3 : 1, isPicked ? theme.accent : theme.border)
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
