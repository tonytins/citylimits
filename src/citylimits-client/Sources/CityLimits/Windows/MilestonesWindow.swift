import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// All a city can unlock (`Interface/milestones.uix`): its sign, with a plate for each thing it has, beside a card
/// for each. What's on the way says what it takes and how the city stands, and what's earned can be built.
@MainActor
final class MilestonesWindow {
    nonisolated static let places = 8
    nonisolated static let parts = ["card", "art", "name", "price", "cost", "needs", "standing", "build"]
    // The height of a line of what it takes, as the view draws them.
    nonisolated private static let line: Float = 18
    private static let gap: Float = 8
    private static let headingHeight: Float = 22

    /// One thing the city can unlock, and where its card is on the page.
    struct Card {
        let progress: UnlockProgress
        let tool: PaletteTool
        let needs: [String]
        let standing: [String]
        /// Whether it's a reward the city has placed.
        let isPlaced: Bool
        var top: Float = 0

        /// Whether each line of what it takes has been met, the months last.
        var met: [Bool] { progress.needs.map(\.isMet) + (progress.spec.months > 1 ? [progress.isEarned] : []) }
        var height: Float { progress.isEarned ? 68 : max(84, barTop + 20) }
        var barTop: Float { 34 + Float(needs.count) * MilestonesWindow.line + 4 }
        var picture: Rectangle { progress.isEarned ? Rectangle(x: 18, y: 10, width: 48, height: 48) : Rectangle(x: 10, y: 10, width: 64, height: 64) }
    }

    let frame: WindowFrame
    private let view = Interface.view("milestones", fallbackSize: Vector2(x: 744, y: 440))
    private let city: CitySimulation
    private let buildingArt: BuildingArt
    private let canBuild: Bool
    private var cards: [Card] = []
    private var first = 0
    // When the cards were last looked at, since how a city stands takes a count of its tiles to say.
    private var seen: (date: GameDate, unlocked: Int)?
    /// Told when the player wants the tool that places something earned.
    var onBuild: ((PaletteTool) -> Void)?

    init(city: CitySimulation, buildingArt: BuildingArt, canBuild: Bool) {
        (self.city, self.buildingArt, self.canBuild) = (city, buildingArt, canBuild)
        frame = Interface.frame(view, title: gameText.string(MilestoneText.title))
        frame.drawRegion = { [unowned self] name, bounds in
            if name == "sign" { drawSign(in: bounds) } else if let card = card(of: name, "art") { draw(card, in: bounds) }
        }
    }

    func open(in windows: WindowManager) {
        seen = nil
        refresh()
        view.scrollToTop(named: "page")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested: windows.close(frame)
            case .view(.pressed(control: let name)):
                guard let card = card(of: name, "build") else { return }
                windows.close(frame)
                onBuild?(card.tool)
            default: break
            }
        }
    }

    /// Everything there is to unlock, what's on the way first.
    static func cards(of city: CitySimulation) -> [Card] {
        let all = city.definitions.unlockNames.compactMap { name -> Card? in
            guard let progress = city.unlockProgress(of: name), let tool = PaletteTool.unlocked(by: name, city.definitions) else { return nil }
            return Card(progress: progress, tool: tool, needs: gameText.words(for: progress.spec, in: city.definitions), standing: gameText.standing(progress), isPlaced: city.hasReward(name))
        }
        return all.filter { !$0.progress.isEarned } + all.filter(\.progress.isEarned)
    }

    /// Puts it in step with the city, once a month or as something unlocks, and moves the cards to what's in view.
    /// Call while it's open.
    func refresh() {
        let now = (date: city.date, unlocked: city.definitions.unlocks.keys.count { city.isUnlocked($0) })
        if seen == nil || seen! != now {
            seen = now
            layOut()
        } else if firstInReach != first {
            placeCards()
        }
    }

    private func layOut() {
        cards = Self.cards(of: city)
        var top: Float = 12
        for (heading, isEarned) in [("onTheWayHeading", false), ("earnedHeading", true)] {
            let indices = cards.indices.filter { cards[$0].progress.isEarned == isEarned }
            view.setHidden(indices.isEmpty, named: heading)
            guard !indices.isEmpty else { continue }
            view.setBounds(Rectangle(x: 0, y: top, width: 470, height: 14), named: heading)
            top += Self.headingHeight
            for index in indices {
                cards[index].top = top
                top += cards[index].height + Self.gap
            }
            top += Self.gap
        }
        // The page is as long as the lowest thing on it, wherever the cards are.
        view.setBounds(Rectangle(x: 0, y: top - 6, width: 1, height: 1), named: "end")
        placeCards()
    }

    // The first card with a place: one above the page's top, so that Tab can go back to it.
    private var firstInReach: Int {
        guard let page = view.bounds(named: "page", at: .zero), let start = view.bounds(named: "top", at: .zero) else { return 0 }
        let scrolled = page.y - start.y
        let inView = cards.firstIndex { $0.top + $0.height > scrolled } ?? 0
        return max(0, min(inView - 1, cards.count - Self.places))
    }

    // A card keeps its place for as long as it has one, so the keyboard stays on its button.
    private func placeCards() {
        first = firstInReach
        let placed = cards.indices.dropFirst(first).prefix(Self.places)
        for place in 0..<Self.places where !placed.contains(where: { $0 % Self.places == place }) {
            for part in Self.parts { view.setHidden(true, named: "\(part)\(place)") }
        }
        for index in placed { place(cards[index], at: index % Self.places) }
    }

    private func place(_ card: Card, at place: Int) {
        func set(_ part: String, _ x: Float, _ y: Float, _ width: Float, _ height: Float, isShown: Bool = true, text: String? = nil) {
            view.setBounds(Rectangle(x: x, y: card.top + y, width: width, height: height), named: "\(part)\(place)")
            view.setHidden(!isShown, named: "\(part)\(place)")
            if let text { view.setText(text, named: "\(part)\(place)") }
        }
        let isEarned = card.progress.isEarned, lines = Float(card.needs.count) * Self.line
        let price = card.isPlaced ? gameText.string(MilestoneText.standing) : card.tool.costs(city.definitions)
        set("card", 0, 0, 470, card.height)
        set("art", 0, 0, 470, card.height)
        set("name", 86, isEarned ? 16 : 11, isEarned ? 280 : 180, 14, text: card.tool.name)
        set("price", 270, 13, 188, 12, isShown: !isEarned, text: price)
        set("cost", 86, 39, 280, 12, isShown: isEarned, text: price)
        set("needs", 108, 34, 230, lines, isShown: !isEarned, text: card.needs.joined(separator: "\n"))
        set("standing", 340, 34, 118, lines, isShown: !isEarned, text: card.standing.joined(separator: "\n"))
        set("build", 378, 19, 80, 30, isShown: isEarned && canBuild && card.tool.isForSale(city.definitions) && !card.isPlaced)
    }

    // The card in view that a part is of.
    private func card(of control: String, _ part: String) -> Card? {
        cards.indices.dropFirst(first).prefix(Self.places).first { control == "\(part)\($0 % Self.places)" }.map { cards[$0] }
    }

    // MARK: Drawing

    private func draw(_ card: Card, in bounds: Rectangle) {
        let theme = Interface.theme
        let place = Rectangle(x: bounds.x + card.picture.x, y: bounds.y + card.picture.y, width: card.picture.width, height: card.picture.height)
        _ = buildingArt.drawWhole(card.tool, in: place)
        guard !card.progress.isEarned else { return }
        DrawRectangleRec(place, Fade(theme.inputBackground, 0.6))
        Padlock.draw(onCornerOf: place)
        for (index, isMet) in card.met.enumerated() {
            drawMark(Rectangle(x: bounds.x + 86, y: bounds.y + 34 + Float(index) * Self.line, width: 14, height: 14), isMet: isMet)
        }
        let bar = Rectangle(x: bounds.x + 86, y: bounds.y + card.barTop, width: bounds.width - 98, height: 8)
        theme.fillRectangle(bar, Palette.meterUnlit)
        // Not so short that its round ends cross.
        let filled = (bar.width * Float(card.progress.share)).rounded()
        if filled >= 4 { theme.fillRectangle(Rectangle(x: bar.x, y: bar.y, width: filled, height: bar.height), theme.accent) }
        theme.outlineRectangle(bar, theme.border)
    }

    private func drawMark(_ box: Rectangle, isMet: Bool) {
        let theme = Interface.theme
        DrawRectangleRec(box, isMet ? Palette.liked : theme.inputBackground)
        DrawRectangleLinesEx(box, 1, isMet ? Palette.liked : theme.border)
        guard isMet else { return }
        let corner = Vector2(x: box.x + 6, y: box.y + 10.5)
        DrawLineEx(Vector2(x: box.x + 3, y: box.y + 7), corner, 2, Palette.onAccent)
        DrawLineEx(corner, Vector2(x: box.x + 11, y: box.y + 3.5), 2, Palette.onAccent)
    }

    // As many plates as fit over the ground, and an empty one for what's next.
    private func drawSign(in bounds: Rectangle) {
        let ground = bounds.y + bounds.height - 48, step: Float = 34
        let earned = cards.filter(\.progress.isEarned).map { $0.progress.spec.plate ?? gameText.string(MilestoneText.approved, $0.tool.name) }
        let hasMore = earned.count < cards.count, firstPlate = bounds.y + 126
        let room = Int((ground - 16 - firstPlate) / step) - (hasMore ? 1 : 0)
        let plates = earned.count <= room ? earned : earned.prefix(room - 1) + [gameText.string(MilestoneText.andMore, earned.count - room + 1)]
        TownSign.draw(in: bounds, ground: ground) {
            for x: Float in [44, 184] { TownSign.drawPost(x: bounds.x + x, from: bounds.y + 36, to: ground + 8) }
            func plate(_ index: Int) -> Rectangle { Rectangle(x: bounds.x + 20, y: firstPlate + Float(index) * step, width: bounds.width - 40, height: 29) }
            for (index, words) in plates.enumerated() { TownSign.drawPlate(plate(index), words) }
            if hasMore { TownSign.drawEmptyPlate(plate(plates.count)) }
            TownSign.drawBoard(
                Rectangle(x: bounds.x + 10, y: bounds.y + 20, width: bounds.width - 20, height: 100), city: city.name, population: city.census.cityPopulation,
                time: TownSign.Motion.end)
        }
    }
}
