import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Who the mayor can meet (`Interface/meet.uix`): the city's advisors, by their portraits, and the
/// petitions. Each opens in a window of its own. This one stays open beside the map and minimizes.
@MainActor
final class MeetWindow {
    // Out of the middle, and clear of the Query window's corner.
    private static let start = Vector2(x: 60, y: 60)
    private static let margin: Float = 12
    private static let lineHeight: Float = 18
    private static let rowHeight: Float = 24
    // How many petitions the document has buttons for.
    private static let mostPetitions = 8

    let frame: WindowFrame
    private let view = Interface.view("meet", fallbackSize: Vector2(x: 452, y: 260))
    private let orders: CityOrders
    private let portraits: AdvisorPortraits
    // Who has something to say, by their ids.
    private var speaking: Set<String> = []
    private var asked: [Petition] = []
    // The petitions as they're listed, so nothing is laid out again until they change.
    private var shown: [String]?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }
    /// What the advisors have to say of the city now.
    var topics: () -> [AdvisorTopic] = { [] }
    /// The petitions that wait for an answer.
    var petitions: () -> [Petition] = { [] }
    /// Told when the player picks an advisor.
    var onAdvisor: ((AdvisorSpec) -> Void)?
    /// Told when the player picks a petition.
    var onPetition: ((Petition) -> Void)?

    private var city: CitySimulation { orders.city }
    private var advisors: [AdvisorSpec] { city.definitions.advisors }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        (self.orders, self.portraits) = (orders, portraits)
        frame = WindowFrame(view: view, title: gameText.string(AdvisorText.title))
        frame.showsMinimizeButton = true
        view.setText(gameText.string(AdvisorText.petitions), named: "petitions")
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

    private func open(in windows: WindowManager) {
        refresh()
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event { press(name) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    private static func button(_ index: Int) -> String { "advisor\(index + 1)" }
    private static func petition(_ index: Int) -> String { "petition\(index + 1)" }

    private func press(_ name: String) {
        if let index = advisors.indices.first(where: { name == Self.button($0) }) {
            onAdvisor?(advisors[index])
        } else if let index = asked.indices.first(where: { name == Self.petition($0) }) {
            onPetition?(asked[index])
        }
    }

    /// Puts it in step with the city. Call while it's on the screen.
    func refresh() {
        speaking = Set(topics().map(\.advisor))
        asked = Array(petitions().prefix(Self.mostPetitions))
        let mayor = mayorTitle()
        let now = asked.map { gameText.words(for: $0, in: city, mayor: mayor) }.map { "\($0.petitioner): \($0.wanted)" }
        guard now != shown else { return }
        shown = now
        lay(out: now)
    }

    // Stacks the petitions under the last line of portraits, and ends the window below them.
    private func lay(out petitions: [String]) {
        let width = view.windowSize.x - Self.margin * 2
        var y = (view.bounds(named: Self.button(advisors.count - 1), at: .zero).map { $0.y + $0.height } ?? 0) + Self.margin
        func place(_ name: String, height: Float) {
            view.setBounds(Rectangle(x: Self.margin, y: y, width: width, height: height), named: name)
        }
        view.setHidden(petitions.isEmpty, named: "petitions")
        if !petitions.isEmpty {
            place("petitions", height: Self.lineHeight)
            y += Self.lineHeight
        }
        for index in 0..<Self.mostPetitions {
            let name = Self.petition(index)
            view.setHidden(!petitions.indices.contains(index), named: name)
            guard petitions.indices.contains(index) else { continue }
            place(name, height: Self.rowHeight - 4)
            view.setText(Interface.shortened(petitions[index], size: Interface.theme.textSizes.body, to: width - Self.margin), named: name)
            y += Self.rowHeight
        }
        view.setWindowSize(Vector2(x: view.windowSize.x, y: petitions.isEmpty ? y : y + Self.margin - 4))
    }

    /// Draws the window, with the portraits over their buttons, and a dot on whoever has something
    /// to say.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let content = WindowFrame.content(in: window)
        let theme = Interface.theme
        for (index, advisor) in advisors.enumerated() {
            guard let place = view.bounds(named: Self.button(index), at: Vector2(x: content.x, y: content.y)) else { continue }
            let portrait = portraits.portrait(of: advisor)
            DrawTexturePro(portrait, Rectangle(x: 0, y: 0, width: Float(portrait.width), height: Float(portrait.height)), place, .zero, 0, .white)
            DrawRectangleLinesEx(place, 1, theme.border)
            if speaking.contains(advisor.id) {
                let dot = Vector2(x: place.x + place.width - 8, y: place.y + 8)
                DrawCircleV(dot, 5, theme.border)
                DrawCircleV(dot, 4, Palette.newsAdvisory)
            }
        }
    }
}
