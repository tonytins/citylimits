import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Who the mayor can meet (`Interface/meet.uix`): the city's advisors, by their portraits, and the
/// one picked introducing themselves. It stays open beside the map and minimizes.
@MainActor
final class MeetWindow {
    // Out of the middle, and clear of the Query window's corner.
    private static let start = Vector2(x: 60, y: 60)
    private static let margin: Float = 12
    private static let lineHeight: Float = 18
    // The portraits are 100 pixels, drawn at twice their detail, so half of that is as sharp.
    private static let full: Float = 100
    private static let half: Float = 50
    private static let mostAtFull = 4
    private static let perLineAtHalf = 8

    let frame: WindowFrame
    private let view = Interface.view("meet", fallbackSize: Vector2(x: 448, y: 260))
    private let city: CitySimulation
    private let assets: GameAssets
    private var shown = 0
    // Whom they last spoke to and of what city, so nothing is laid out again until that changes.
    private var spokenTo: (mayor: String, city: String)?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }

    private var advisors: [AdvisorSpec] { city.definitions.advisors }

    init(city: CitySimulation, assets: GameAssets) {
        (self.city, self.assets) = (city, assets)
        frame = WindowFrame(view: view, title: gameText.string(AdvisorText.title))
        frame.showsMinimizeButton = true
        placePortraits()
    }

    /// Opens it, or closes it when it's on the screen.
    func toggle(in windows: WindowManager) {
        if isShown(in: windows) {
            windows.close(frame)
            return
        }
        show()
        windows.open(frame, at: Self.start) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event, let index = advisors.indices.first(where: { name == Self.button($0) }) {
                shown = index
                show()
            }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    /// Puts what they say in step with the city's name and its mayor's.
    func refresh() {
        if spokenTo ?? ("", "") != (mayorTitle(), city.name) { show() }
    }

    private static func button(_ index: Int) -> String { "advisor\(index + 1)" }

    private func placePortraits() {
        let isFull = advisors.count <= Self.mostAtFull
        let (size, perLine) = isFull ? (Self.full, Self.mostAtFull) : (Self.half, Self.perLineAtHalf)
        let step = size + (view.windowSize.x - Self.margin * 2 - size * Float(perLine)) / Float(perLine - 1)
        for index in 0..<SpecFormat.maxAdvisors {
            let name = Self.button(index)
            view.setHidden(!advisors.indices.contains(index), named: name)
            guard advisors.indices.contains(index) else { continue }
            let place = Rectangle(
                x: (Self.margin + Float(index % perLine) * step).rounded(), y: Self.margin + Float(index / perLine) * (size + 4), width: size, height: size)
            view.setBounds(place, named: name)
            // Under the portrait, where it's what the screen's snapshot calls the button.
            view.setText(Interface.shortened(advisors[index].name, size: Interface.theme.textSizes.body, to: size - 8), named: name)
        }
    }

    private func show() {
        guard advisors.indices.contains(shown) else { return }
        let (mayor, cityName) = (mayorTitle(), city.name)
        spokenTo = (mayor, cityName)
        let words = gameText.words(for: advisors[shown], mayor: mayor, city: cityName)
        let size = Interface.theme.textSizes.body
        var y = advisors.indices.compactMap { view.bounds(named: Self.button($0), at: .zero) }.map { $0.y + $0.height }.max() ?? 0
        y += Self.margin
        func place(_ name: String, _ text: String, lines: Int = 1) {
            guard var bounds = view.bounds(named: name, at: .zero) else { return }
            (bounds.y, bounds.height) = (y, Float(lines) * Self.lineHeight)
            view.setBounds(bounds, named: name)
            view.setText(text, named: name)
            y += bounds.height
        }
        let width = view.windowSize.x - Self.margin * 2
        place("name", Interface.shortened(advisors[shown].name, size: size, to: width))
        place("role", words.role)
        y += Self.margin / 2
        let lines = Interface.theme.wrappedLines(for: words.introduction, size: size, maximumWidth: Int(width))
        place("words", lines.joined(separator: "\n"), lines: lines.count)
        view.setWindowSize(Vector2(x: view.windowSize.x, y: y + Self.margin))
    }

    /// Draws the window, with the portraits over their buttons.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let content = WindowFrame.content(in: window)
        let theme = Interface.theme
        for index in advisors.indices {
            guard let place = view.bounds(named: Self.button(index), at: Vector2(x: content.x, y: content.y)) else { continue }
            if let portrait = assets.portrait(advisors[index].id) {
                DrawTexturePro(portrait, Rectangle(x: 0, y: 0, width: Float(portrait.width), height: Float(portrait.height)), place, .zero, 0, .white)
            } else {
                drawSilhouette(in: place)
            }
            DrawRectangleLinesEx(place, index == shown ? 3 : 1, index == shown ? theme.accent : theme.border)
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
