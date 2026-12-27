import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The town's sign (`Interface/sign.uix`), which goes up over the city when it reaches a milestone: its
/// population turning over, a plate for each thing it unlocked, and the first of them on a billboard.
@MainActor
final class SignWindow {
    // As much as fits between the sign and the ground.
    nonisolated private static let mostPlates = 3
    private static let ground: Float = 292

    let frame: WindowFrame
    private let view = Interface.view("sign", fallbackSize: Vector2(x: 680, y: 392))
    private let city: CitySimulation
    private let buildingArt: BuildingArt
    private var plates: [String] = []
    private var tool: PaletteTool?
    private var time: Float = 0
    /// Told when the player wants the tool that places what's on the billboard.
    var onBuild: ((PaletteTool) -> Void)?
    /// Told when the player wants to see all there is to unlock.
    var onMilestones: (() -> Void)?

    init(city: CitySimulation, buildingArt: BuildingArt) {
        (self.city, self.buildingArt) = (city, buildingArt)
        frame = Interface.frame(view)
        frame.drawRegion = { [unowned self] name, bounds in if name == "scene" { draw(in: bounds) } }
    }

    /// Opens on what the city unlocked, by the names, and the people it `reached`, if it did by growing.
    func open(_ names: [String], reached: Int?, canBuild: Bool, in windows: WindowManager) {
        let definitions = city.definitions
        let tools = names.compactMap { PaletteTool.unlocked(by: $0, definitions) }
        guard let first = tools.first else { return }
        let called = gameText.list(tools.map(\.name))
        if let reached {
            frame.title = gameText.string(MilestoneText.reaches, city.name, Figures.count(reached))
        } else {
            frame.title = gameText.string(MilestoneText.approvedIn, called, city.name)
        }
        let words = names.compactMap { name in
            definitions.unlocks[name]?.plate ?? PaletteTool.unlocked(by: name, definitions).map { gameText.string(MilestoneText.approved, $0.name) }
        }
        plates = Self.plates(words)
        tool = first
        view.setText(city.nextMilestone.map { gameText.milestone($0) } ?? "", named: "next")
        view.setText(gameText.string(MilestoneText.buildNamed, first.name), named: "build")
        view.setHidden(!canBuild || tools.count > 1 || !first.isForSale(definitions) || city.hasReward(first.unlockName ?? ""), named: "build")
        time = 0
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "ok")): windows.close(frame)
            case .view(.pressed(control: "build")):
                windows.close(frame)
                if let tool { onBuild?(tool) }
            case .view(.pressed(control: "milestones")):
                windows.close(frame)
                onMilestones?()
            default: break
            }
        }
    }

    /// The plates there's room for, the last of which says how many more there are.
    nonisolated static func plates(_ words: [String]) -> [String] {
        guard words.count > mostPlates else { return words }
        return words.prefix(mostPlates - 1) + [gameText.string(MilestoneText.andMore, words.count - mostPlates + 1)]
    }

    /// Moves it on. Call while it's open. A click on the scene is for whoever has seen enough of it move.
    func refresh(_ elapsed: Float, in windows: WindowManager) {
        time = min(time + min(max(elapsed, 0), 0.1), TownSign.Motion.end)
        guard IsMouseButtonPressed(.left), windows.frontWindow === frame, let window = windows.bounds(of: frame) else { return }
        let content = WindowFrame.content(in: window)
        if let scene = view.bounds(named: "scene", at: Vector2(x: content.x, y: content.y)), CheckCollisionPointRec(Interface.pointer, scene) { time = TownSign.Motion.end }
    }

    private func draw(in bounds: Rectangle) {
        let ground = bounds.y + Self.ground
        TownSign.draw(in: bounds, ground: ground) {
            drawRoad(in: bounds, top: ground + 10)
            for x: Float in [122, 266] { TownSign.drawPost(x: bounds.x + x, from: bounds.y + 40, to: ground + 4) }
            for x: Float in [456, 594] { TownSign.drawPost(x: bounds.x + x, from: bounds.y + 230, to: ground + 4) }
            for (index, plate) in plates.enumerated() {
                let place = Rectangle(x: bounds.x + 66, y: bounds.y + 162 + Float(index) * 38, width: 256, height: 34)
                TownSign.drawPlate(place, plate, dropped: TownSign.Motion.drop(index, at: time))
            }
            TownSign.drawBoard(Rectangle(x: bounds.x + 36, y: bounds.y + 24, width: 316, height: 134), city: city.name, population: city.census.cityPopulation, time: time)
            if let tool { drawBillboard(tool, Rectangle(x: bounds.x + 400, y: bounds.y + 20, width: 248, height: 216)) }
            TownSign.drawCar(x: bounds.x - 60 + 390 * TownSign.Motion.drive(at: time), road: ground + 34)
        }
    }

    private func drawRoad(in bounds: Rectangle, top: Float) {
        DrawRectangleRec(Rectangle(x: bounds.x, y: top, width: bounds.width, height: bounds.y + bounds.height - top), Palette.road)
        DrawRectangleRec(Rectangle(x: bounds.x, y: top, width: bounds.width, height: 2), Palette.roadEdge)
        for x in stride(from: bounds.x + 6, to: bounds.x + bounds.width, by: 40) { DrawRectangleRec(Rectangle(x: x, y: top + 17, width: 22, height: 3), Palette.roadLine) }
    }

    private func drawBillboard(_ tool: PaletteTool, _ board: Rectangle) {
        let theme = Interface.theme, bold = Interface.boldTheme
        DrawRectangleRounded(board, 0.05, 8, Palette.billboard)
        let face = Rectangle(x: board.x + 7, y: board.y + 7, width: board.width - 14, height: board.height - 14)
        DrawRectangleRec(face, theme.inputBackground)
        let middle = face.x + face.width / 2
        _ = buildingArt.drawWhole(tool, in: Rectangle(x: face.x, y: face.y + 6, width: face.width, height: 144))
        let name = Interface.shortened(tool.name, size: 18, to: face.width - 16, theme: bold)
        bold.drawText(name, x: Int(middle) - bold.textWidth(of: name, size: 18) / 2, y: Int(face.y) + 158, size: 18, color: theme.text)
        let price = Interface.shortened(tool.costs(city.definitions), size: 12, to: face.width - 16)
        theme.drawText(price, x: Int(middle) - theme.textWidth(of: price, size: 12) / 2, y: Int(face.y) + 181, size: 12, color: theme.secondaryText)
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
