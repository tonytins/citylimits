import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Who the mayor can meet (`Interface/meet.uix`): the city's advisors, by their portraits, over the
/// petitions, listed with what mods ask and the windows they have. Each opens in a window of its own.
/// This one keeps its size, stays open beside the map, and minimizes.
@MainActor
final class MeetWindow {
    // Out of the middle, and clear of the Query window's corner.
    private static let start = Vector2(x: 60, y: 60)
    // What a row of the list leaves at its ends, with room for the scroll bar.
    private static let rowInset: Float = 32
    private static let portraitsPerRow = 7
    private static let margin: Float = 12

    let frame: WindowFrame
    private let view = Interface.view("meet", fallbackSize: Vector2(x: 452, y: 400))
    private let orders: CityOrders
    // Who has something to say, by their ids.
    private var speaking: Set<String> = []
    // The advisor under the pointer, by their place.
    private var hovered: Int?
    private var asked: [Petition] = []
    private var fromMods: [ModDesk.Row] = []
    // The rows as they're listed, so the list is only filled when they change.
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

    /// What mods ask, and the windows they have, listed after the petitions.
    var modRows: () -> [ModDesk.Row] = { [] }
    /// Told the link of one of those that the player picks.
    var onMod: ((String) -> Void)?

    private var city: CitySimulation { orders.city }
    private var advisors: [AdvisorSpec] { city.definitions.advisors }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        self.orders = orders
        frame = Interface.frame(view, title: gameText.string(AdvisorText.title))
        frame.showsMinimizeButton = true
        for index in 0..<SpecFormat.maxAdvisors {
            let name = Self.button(index)
            view.setHidden(!advisors.indices.contains(index), named: name)
            guard advisors.indices.contains(index) else { continue }
            view.setImage(portraits.thumbnail(of: advisors[index]), named: name)
            // The portrait covers it, and the screen's snapshot gives it.
            view.setText(advisors[index].name, named: name)
        }
        placePetitions()
    }

    // Under the last row of portraits, down to the window's margin.
    private func placePetitions() {
        view.setHidden(advisors.isEmpty, named: "advisorsLabel")
        let last = advisors.isEmpty ? nil : view.bounds(named: Self.button((advisors.count - 1) / Self.portraitsPerRow * Self.portraitsPerRow), at: .zero)
        var top = last.map { $0.y + $0.height + Self.margin } ?? Self.margin
        guard var label = view.bounds(named: "petitionsLabel", at: .zero), var list = view.bounds(named: "petitions", at: .zero),
            var nobody = view.bounds(named: "nobodyAsks", at: .zero)
        else { return }
        label.y = top
        top += label.height + 6
        list.y = top
        list.height = view.windowSize.y - Self.margin - top
        nobody.y = top + 6
        for (name, place) in [("petitionsLabel", label), ("petitions", list), ("nobodyAsks", nobody)] { view.setBounds(place, named: name) }
    }

    /// Opens it, or closes it when it's on the screen.
    func toggle(in windows: WindowManager) {
        if isShown(in: windows) { windows.close(frame) } else { open(in: windows) }
    }

    func open(in windows: WindowManager) {
        refresh(in: windows)
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: let name)): press(name)
            // The arrows only choose one, and Enter opens it. A click does both, and a quick second
            // click means the same as the first.
            case .view(.selected(control: "petitions", index: _, item: _)): if IsMouseButtonPressed(.left) { openPicked() }
            case .view(.submitted(control: "petitions", text: _)): openPicked()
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
        if asked.indices.contains(row) {
            onPetition?(asked[row])
        } else if fromMods.indices.contains(row - asked.count) {
            onMod?(fromMods[row - asked.count].link)
        }
    }

    /// Puts it in step with the city. Call while it's on the screen.
    func refresh(in windows: WindowManager) {
        let pointer = Interface.pointer
        hovered = nil
        if windows.window(at: pointer) === frame, let window = windows.bounds(of: frame) {
            hovered = advisors.indices.first { place(of: $0, in: window).map { CheckCollisionPointRec(pointer, $0) } ?? false }
        }
        speaking = Set(topics().map(\.advisor))
        asked = petitions()
        fromMods = modRows()
        let mayor = mayorTitle()
        let now = asked.map { gameText.words(for: $0, in: city, mayor: mayor) }.map { "\($0.petitioner): \($0.wanted)" } + fromMods.map(\.text)
        guard now != shown else { return }
        shown = now
        let room = (view.bounds(named: "petitions", at: .zero)?.width ?? 0) - Self.rowInset
        view.list(named: "petitions")?.items = now.map { Interface.shortened($0, size: Interface.theme.textSizes.body, to: room) }
        view.setHidden(!now.isEmpty, named: "nobodyAsks")
    }

    // Where an advisor's portrait is, in the window drawn at `window`.
    private func place(of index: Int, in window: Rectangle) -> Rectangle? {
        let content = WindowFrame.content(in: window)
        return view.bounds(named: Self.button(index), at: Vector2(x: content.x, y: content.y))
    }

    /// Draws the window, with a dot on whoever has something to say, and who's under the pointer.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        for (index, advisor) in advisors.enumerated() where speaking.contains(advisor.id) {
            guard let place = place(of: index, in: window) else { continue }
            let dot = Vector2(x: place.x + place.width - 8, y: place.y + 8)
            DrawCircleV(dot, 5, Interface.theme.border)
            DrawCircleV(dot, 4, Palette.newsAdvisory)
        }
        if let hovered, advisors.indices.contains(hovered), let place = place(of: hovered, in: window) {
            let advisor = advisors[hovered]
            HoverText.draw([advisor.name, gameText.words(for: advisor, mayor: mayorTitle(), city: city.name).role], over: place, top: place.y)
        }
    }
}
