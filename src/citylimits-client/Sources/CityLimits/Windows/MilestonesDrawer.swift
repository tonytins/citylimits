import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// All a city can unlock (`Interface/milestones.uix`), in a drawer on the left: the town's sign, with a plate hung
/// under it for each thing. One on the way says what it takes and how the city stands, and one that's earned can be
/// built. A click on a plate opens it, in place of the one that was open. The city goes on beside it.
@MainActor
final class MilestonesDrawer {
    /// How many plates the document has. A city with more moves them to those in view.
    nonisolated static let places = 16
    nonisolated static let parts = ["art", "open", "summary", "plate", "cost", "needs", "standing", "build"]
    nonisolated private static let closedHeight: Float = 36
    // The height of a line of what it takes, and of a plate's words, as the view draws them.
    nonisolated private static let line: Float = 18
    nonisolated private static let width: Float = 260
    // Beside an earned one's picture.
    nonisolated private static let besidePicture: Float = 174
    private static let left: Float = 20
    private static let top: Float = 8

    /// One thing the city can unlock, and where its plate is on the page.
    struct Card {
        let progress: UnlockProgress
        let tool: PaletteTool
        let needs: [String]
        let standing: [String]
        /// Whether it's a reward the city has placed.
        let isPlaced: Bool
        var isOpen = false
        /// How many lines what's on its plate takes, or 0 for one that says no more than its name.
        var plateLines = 0
        /// Whether it can be built from here.
        var canBuild = false
        var top: Float = 0

        var name: String { progress.name }
        /// Whether each line of what it takes has been met, the months last.
        var met: [Bool] { progress.needs.map(\.isMet) + (progress.spec.months > 1 ? [progress.isEarned] : []) }
        var needsTop: Float { 62 }
        var barTop: Float { isOpen ? needsTop + Float(needs.count) * MilestonesDrawer.line + 4 : 26 }
        var costTop: Float { 36 + Float(plateLines) * MilestonesDrawer.line }
        var height: Float {
            guard isOpen else { return MilestonesDrawer.closedHeight }
            guard progress.isEarned else { return barTop + 16 }
            return max(80, costTop + (canBuild ? 60 : 26))
        }
        var picture: Rectangle { progress.isEarned ? Rectangle(x: 12, y: 12, width: 56, height: 56) : Rectangle(x: 10, y: 10, width: 44, height: 44) }
    }

    let frame: WindowFrame
    private let view = Interface.view("milestones", fallbackSize: Vector2(x: 300, y: 500), onSky: true)
    private let city: CitySimulation
    private let buildingArt: BuildingArt
    private let canBuild: Bool
    private var cards: [Card] = []
    private var first = 0
    private var gap: Float = 7
    // What it was opened for, by the names, which come first and drop into place, and when they started to.
    private var fresh: [String] = []
    private var time = TownSign.Motion.end
    // The plate that's open, by its name.
    private var opened: String?
    // When the cards were last looked at, since how a city stands takes a count of its tiles to say.
    private var seen: (date: GameDate, unlocked: Int, room: Float)?
    /// Told when the player wants the tool that places something earned.
    var onBuild: ((PaletteTool) -> Void)?
    /// Told when the player asks to put it away.
    var onClose: (() -> Void)?

    init(city: CitySimulation, buildingArt: BuildingArt, canBuild: Bool) {
        (self.city, self.buildingArt, self.canBuild) = (city, buildingArt, canBuild)
        frame = Interface.frame(view)
        // Its handle has the windows' look, and what's on it the sky's. The frame gives its own to the view.
        frame.theme = Interface.theme
        view.theme = Interface.skyTheme
        frame.drawBackground = { [unowned self] bounds in drawScene(in: bounds) }
        frame.drawRegion = { [unowned self] name, bounds in
            if name == "board" {
                TownSign.drawBoard(bounds, city: city.name, population: city.census.cityPopulation, time: time)
            } else if let index = card(of: name, "art") {
                draw(cards[index], at: index % Self.places, in: bounds)
            }
        }
    }

    /// Whether it's open, and not on its way out.
    func isOpen(in windows: WindowManager) -> Bool { windows.drawer === frame }

    /// Opens it, at what the city just `earned` when that's why, by the names. More earned while it's open join them.
    func open(earned: [String] = [], isMoving: Bool = true, in windows: WindowManager) {
        fresh = earned + (isOpen(in: windows) ? fresh.filter { !earned.contains($0) } : [])
        time = earned.isEmpty || !isMoving ? TownSign.Motion.end : 0
        opened = earned.first ?? Self.cards(of: city).first?.name
        seen = nil
        refresh(0, in: windows)
        view.scrollToTop(named: "page")
        windows.openDrawer(frame) { [unowned self] event in
            switch event {
            case .closeRequested: onClose?()
            case .view(.pressed(control: let name)):
                if let index = card(of: name, "open") {
                    opened = opened == cards[index].name ? nil : cards[index].name
                    layOut()
                } else if let index = card(of: name, "build") {
                    onBuild?(cards[index].tool)
                }
            default: break
            }
        }
    }

    /// Everything there is to unlock: what was just earned, then what's on the way, then the rest.
    static func cards(of city: CitySimulation, fresh: [String] = []) -> [Card] {
        let all = city.definitions.unlockNames.compactMap { name -> Card? in
            guard let progress = city.unlockProgress(of: name), let tool = PaletteTool.unlocked(by: name, city.definitions) else { return nil }
            return Card(progress: progress, tool: tool, needs: gameText.words(for: progress.spec, in: city.definitions), standing: gameText.standing(progress), isPlaced: city.hasReward(name))
        }
        let news = fresh.compactMap { name in all.first { $0.name == name && $0.progress.isEarned } }
        let rest = all.filter { card in !news.contains { $0.name == card.name } }
        return news + rest.filter { !$0.progress.isEarned } + rest.filter(\.progress.isEarned)
    }

    /// Puts it in step with the city, once a month or as something unlocks, and moves the plates to what's in view.
    /// Call while it's open.
    func refresh(_ elapsed: Float, in windows: WindowManager) {
        let wasDropping = isDropping
        // The plates drop once there's someone to see them.
        if windows.drawerProgress == 1 { time = min(time + min(max(elapsed, 0), 0.1), TownSign.Motion.end) }
        let room = view.bounds(named: "page", at: .zero)?.height ?? 0
        let now = (date: city.date, unlocked: city.definitions.unlocks.keys.count { city.isUnlocked($0) }, room: room)
        if seen == nil || seen! != now {
            seen = now
            layOut()
        } else if firstInReach != first || wasDropping != isDropping {
            placeCards()
        }
    }

    private var isDropping: Bool { !fresh.isEmpty && TownSign.Motion.drop(fresh.count - 1, at: time) < 1 }

    private func layOut() {
        cards = Self.cards(of: city, fresh: fresh)
        // In a room so tall that there'd be more in view than there are places, they're further apart.
        let page = view.bounds(named: "page", at: .zero)?.height ?? 0
        gap = cards.count > Self.places ? max(7, (page / Float(Self.places - 2) - Self.closedHeight).rounded(.up)) : 7
        var top = Self.top
        for index in cards.indices {
            var card = cards[index]
            card.isOpen = card.name == opened
            card.canBuild = canBuild && card.progress.isEarned && card.tool.isForSale(city.definitions) && !card.isPlaced
            if card.isOpen, card.progress.isEarned, let plate = card.progress.spec.plate {
                card.plateLines = Self.lines(of: plate, in: Self.besidePicture) { Float(Interface.theme.textWidth(of: $0, size: 14)) }
            }
            card.top = top
            cards[index] = card
            top += card.height + gap
        }
        // The page is as long as the lowest thing on it, wherever the plates are.
        view.setBounds(Rectangle(x: 0, y: top, width: 1, height: 1), named: "end")
        placeCards()
    }

    /// How many lines words take, broken between them where they'd pass `width`.
    nonisolated static func lines(of words: String, in width: Float, measure: (String) -> Float) -> Int {
        var (lines, current) = (1, "")
        for word in words.split(separator: " ") {
            let longer = current.isEmpty ? String(word) : current + " " + word
            if measure(longer) > width, !current.isEmpty { (lines, current) = (lines + 1, String(word)) } else { current = longer }
        }
        return lines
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
        // The words come once the plate they're on has dropped.
        let isThere = fresh.firstIndex(of: card.name).map { TownSign.Motion.drop($0, at: time) == 1 } ?? true
        func set(_ part: String, _ x: Float, _ y: Float, _ width: Float, _ height: Float, isShown: Bool = true, text: String? = nil) {
            view.setBounds(Rectangle(x: Self.left + x, y: card.top + y, width: width, height: height), named: "\(part)\(place)")
            view.setHidden(!isShown, named: "\(part)\(place)")
            if let text { view.setText(text, named: "\(part)\(place)") }
        }
        let (isEarned, isOpen, spec) = (card.progress.isEarned, card.isOpen, card.progress.spec)
        let isWaiting = isOpen && !isEarned, lines = Float(card.needs.count) * Self.line
        for part in ["summary", "cost", "plate"] { view.setStyle(isEarned ? "plateText" : "wayText", named: "\(part)\(place)") }
        view.setStyle(isEarned ? "plateName" : "wayName", named: "open\(place)")

        let isApproved = isEarned && isOpen && spec.plate == nil
        let beside: Float = !isOpen ? 12 : isEarned ? 78 : 66
        let summary = isEarned ? earnedSummary(of: card) : gameText.summary(card.progress)
        let hasButton = isEarned && !isOpen && card.canBuild
        let summaryWidth: Float = hasButton ? 68 : isOpen || summary.isEmpty ? 0 : Float(Interface.theme.textWidth(of: summary, size: 14)) + 6
        set("art", 0, 0, Self.width, card.height)
        set(
            "open", beside, isOpen || isEarned ? 6 : 1, Self.width - beside - 12 - summaryWidth, 24, isShown: isThere,
            text: isApproved ? gameText.string(MilestoneText.approved, card.tool.name) : card.tool.name)
        set("summary", Self.width - 12 - summaryWidth, isEarned ? 11 : 6, summaryWidth, 14, isShown: isThere && summaryWidth > 0 && !hasButton, text: summary)
        set("plate", beside, 36, Self.besidePicture, Float(card.plateLines) * Self.line, isShown: isThere && card.plateLines > 0, text: spec.plate ?? "")
        set("cost", beside, isEarned ? card.costTop : 36, Self.width - beside - 12, 14, isShown: isThere && isOpen, text: card.isPlaced ? gameText.string(MilestoneText.standing) : card.tool.costs(city.definitions))
        set("needs", 34, card.needsTop, 160, lines, isShown: isWaiting, text: card.needs.joined(separator: "\n"))
        set("standing", 150, card.needsTop, Self.width - 162, lines, isShown: isWaiting, text: card.standing.joined(separator: "\n"))
        if isOpen {
            set("build", beside, card.costTop + 22, Self.besidePicture - 4, 28, isShown: isThere && card.canBuild, text: gameText.string(MilestoneText.buildNamed, card.tool.name))
        } else {
            set("build", Self.width - 72, 6, 62, 24, isShown: isThere && hasButton, text: gameText.string(MilestoneText.build))
        }
    }

    // What an earned one that can't be built says in the button's place.
    private func earnedSummary(of card: Card) -> String {
        if card.isPlaced { return gameText.string(MilestoneText.standing) }
        return card.tool.isForSale(city.definitions) ? gameText.string(MilestoneText.earned) : card.tool.costs(city.definitions)
    }

    // The card in view that a part is of, by its place in the list.
    private func card(of control: String, _ part: String) -> Int? {
        cards.indices.dropFirst(first).prefix(Self.places).first { control == "\(part)\($0 % Self.places)" }
    }

    // MARK: Drawing

    // The sign's posts, before the skyline and beside the road. It stays put while the plates scroll over it.
    private func drawScene(in bounds: Rectangle) {
        let road = bounds.y + bounds.height - 38
        TownSign.draw(in: bounds, ground: road - 8) {
            TownSign.drawRoad(Rectangle(x: bounds.x, y: road, width: bounds.width, height: 38))
            for x: Float in [66, 234] { TownSign.drawPost(x: bounds.x + x, from: bounds.y + 60, to: road - 6) }
            let isFresh = !fresh.isEmpty
            TownSign.drawCar(x: bounds.x + 42 + (isFresh ? 136 * TownSign.Motion.drive(at: time) : 0), road: road + 29)
        }
    }

    private func draw(_ card: Card, at place: Int, in bounds: Rectangle) {
        let theme = Interface.theme
        let picture = Rectangle(x: bounds.x + card.picture.x, y: bounds.y + card.picture.y, width: card.picture.width, height: card.picture.height)
        guard !card.progress.isEarned else {
            let dropped = fresh.firstIndex(of: card.name).map { TownSign.Motion.drop($0, at: time) } ?? 1
            TownSign.drawPlate(bounds, dropped: dropped)
            guard dropped == 1 else { return }
            if card.isOpen { _ = buildingArt.drawWhole(card.tool, in: picture) }
            // The view's own ring is the yellow of what's over the sky, which is lost on white.
            for part in ["open", "build"] where view.focusedControl == "\(part)\(place)" {
                guard let button = view.bounds(named: "\(part)\(place)", at: .zero), let art = view.bounds(named: "art\(place)", at: .zero) else { continue }
                let around = Rectangle(x: bounds.x + button.x - art.x - 6, y: bounds.y + button.y - art.y - 6, width: button.width + 12, height: button.height + 12)
                MapLabel.drawKeyboardRing(in: around)
            }
            return
        }
        TownSign.drawEmptyPlate(bounds)
        if card.isOpen {
            DrawRectangleRec(Rectangle(x: picture.x - 2, y: picture.y - 2, width: picture.width + 4, height: picture.height + 4), theme.inputBackground)
            _ = buildingArt.drawWhole(card.tool, in: picture)
            DrawRectangleRec(picture, Fade(theme.inputBackground, 0.6))
            Padlock.draw(onCornerOf: picture)
            for (index, isMet) in card.met.enumerated() {
                drawMark(Rectangle(x: bounds.x + 12, y: bounds.y + card.needsTop + Float(index) * Self.line, width: 13, height: 13), isMet: isMet)
            }
        }
        let bar = Rectangle(x: bounds.x + 12, y: bounds.y + card.barTop, width: bounds.width - 24, height: 4)
        DrawRectangleRounded(bar, 1, 6, Fade(Palette.signText, 0.28))
        let filled = (bar.width * Float(card.progress.share)).rounded()
        if filled >= 4 { DrawRectangleRounded(Rectangle(x: bar.x, y: bar.y, width: filled, height: bar.height), 1, 6, Palette.skylineWindow) }
    }

    private func drawMark(_ box: Rectangle, isMet: Bool) {
        DrawRectangleLinesEx(box, 1.5, Palette.signText)
        guard isMet else { return }
        let corner = Vector2(x: box.x + 5.5, y: box.y + 9.5)
        DrawLineEx(Vector2(x: box.x + 3, y: box.y + 6.5), corner, 2, Palette.skylineWindow)
        DrawLineEx(corner, Vector2(x: box.x + 10.5, y: box.y + 3.5), 2, Palette.skylineWindow)
    }
}

extension CitySimulation {
    /// Whether something, by its name, is a reward the city has placed, which leaves none to place.
    func hasReward(_ name: String) -> Bool { !builder.buildsForFree && definitions.isReward(name) && stands(name) }

    /// The most people any of these milestones takes, if the city has that many: it may have shrunk since, or a
    /// cheat unlocked them.
    func milestone(among names: [String]) -> Int? {
        names.compactMap { definitions.unlocks[$0]?.milestone }.max().flatMap { census.cityPopulation >= $0 ? $0 : nil }
    }

    /// The people the next milestone takes, and what it unlocks, or nil when the city is past them all.
    var nextMilestone: (name: String, people: Int)? {
        let names = definitions.unlockNames.filter { !isUnlocked($0) }
        return names.lazy.compactMap { [definitions] name in definitions.unlocks[name]?.milestone.map { (PaletteTool.unlocked(by: name, definitions)?.name ?? name, $0) } }.first
    }
}

extension GameText {
    func milestone(_ next: (name: String, people: Int)) -> String { string(MilestoneText.next, next.name, NewsDesk.grouped(next.people)) }

    /// What a locked tool says under the pointer: its name, each thing it takes, and how the city stands on it.
    func lockedLines(_ progress: UnlockProgress, name: String, in definitions: CityDefinitions) -> [String] {
        [string(MilestoneText.unlocksWith, name)] + zip(words(for: progress.spec, in: definitions), standing(progress)).map { need, standing in
            standing.isEmpty ? need : string(MilestoneText.needNow, need, standing)
        }
    }
}
