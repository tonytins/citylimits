import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Who the mayor can meet (`Interface/meet.uix`): the city's advisors, by their portraits, over the
/// petitions. Each opens in a window of its own. This one stays open beside the map and minimizes.
@MainActor
final class MeetWindow {
    // Out of the middle, and clear of the Query window's corner.
    private static let start = Vector2(x: 60, y: 60)
    // What a row of the list leaves at its ends, with room for the scroll bar.
    private static let rowInset: Float = 32

    let frame: WindowFrame
    private let view = Interface.view("meet", fallbackSize: Vector2(x: 452, y: 240))
    private let orders: CityOrders
    // Who has something to say, by their ids.
    private var speaking: Set<String> = []
    private var asked: [Petition] = []
    // The petitions as they're listed, so the list is only filled when they change.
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
        self.orders = orders
        frame = WindowFrame(view: view, title: gameText.string(AdvisorText.title))
        frame.showsMinimizeButton = true
        for index in 0..<SpecFormat.maxAdvisors {
            let name = Self.button(index)
            view.setHidden(!advisors.indices.contains(index), named: name)
            guard advisors.indices.contains(index) else { continue }
            view.setImage(portraits.portrait(of: advisors[index]), named: name)
            // The portrait covers it, and the screen's snapshot gives it.
            view.setText(advisors[index].name, named: name)
        }
    }

    /// Opens it, or closes it when it's on the screen.
    func toggle(in windows: WindowManager) {
        if isShown(in: windows) { windows.close(frame) } else { open(in: windows) }
    }

    private func open(in windows: WindowManager) {
        refresh()
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: let name)): press(name)
            // A quick second click means the same as the first.
            case .view(.selected(control: "petitions", index: _, item: _)), .view(.submitted(control: "petitions", text: _)): openPicked()
            default: closeOrMinimize(event, frame, in: windows)
            }
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    private static func button(_ index: Int) -> String { "advisor\(index + 1)" }

    private func press(_ name: String) {
        if let index = advisors.indices.first(where: { name == Self.button($0) }) { onAdvisor?(advisors[index]) }
    }

    // Nothing stays selected, so the same petition can be picked again.
    private func openPicked() {
        guard let list = view.list(named: "petitions"), let row = list.selectedIndex else { return }
        list.selectedIndex = nil
        if asked.indices.contains(row) { onPetition?(asked[row]) }
    }

    /// Puts it in step with the city. Call while it's on the screen.
    func refresh() {
        speaking = Set(topics().map(\.advisor))
        asked = petitions()
        let mayor = mayorTitle()
        let now = asked.map { gameText.words(for: $0, in: city, mayor: mayor) }.map { "\($0.petitioner): \($0.wanted)" }
        guard now != shown else { return }
        shown = now
        view.setHidden(now.isEmpty, named: "asking")
        view.setHidden(!now.isEmpty, named: "noPetitions")
        let room = (view.bounds(named: "petitions", at: .zero)?.width ?? 0) - Self.rowInset
        view.list(named: "petitions")?.items = now.map { Interface.shortened($0, size: Interface.theme.textSizes.body, to: room) }
        view.fitHeight()
    }

    /// Draws the window, with a dot on whoever has something to say.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let content = WindowFrame.content(in: window)
        for (index, advisor) in advisors.enumerated() where speaking.contains(advisor.id) {
            guard let place = view.bounds(named: Self.button(index), at: Vector2(x: content.x, y: content.y)) else { continue }
            let dot = Vector2(x: place.x + place.width - 8, y: place.y + 8)
            DrawCircleV(dot, 5, Interface.theme.border)
            DrawCircleV(dot, 4, Palette.newsAdvisory)
        }
    }
}
