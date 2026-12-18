import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// A whole region on the screen: its one land with what stands on it, and over each quarter the
/// city that has it, its mayor, and its people. A bar along the top has the region's name
/// and all its people. The bar of the player's own city stays under it, which isn't this view's.
@MainActor
final class RegionView {
    private static let margin: Float = 12
    private static let nameSize = 18
    private static let lineSize = 13

    private let bar = Interface.view("regionview", fallbackSize: Vector2(x: 1024, y: 44))
    private let preview = MapPreview()
    private var land: (seed: Int32, map: TileMap)?
    private var settled: [RegionLand.Quarter: String] = [:]
    private var sights: [RegionLand.Quarter: CitySight] = [:]
    private var own: RegionLand.Quarter?
    private var canFound = false
    private var hovered: RegionLand.Quarter?
    // The bottom of the space the land has.
    private var bottom: Float = 0

    /// Told which empty quarter a player without a city picked.
    var onPick: ((RegionLand.Quarter) -> Void)?
    /// Told which city the player goes to.
    var onVisit: ((RegionLand.Quarter) -> Void)?
    var onChat: (() -> Void)? { didSet { bar.setHidden(onChat == nil, named: "chat") } }
    /// What a city with no mayor says of it, if anything.
    var noMayor: String? = gameText.string(RegionText.noMayor)
    /// Told when the player leaves the region, with no city open.
    var onLeave: (() -> Void)?

    /// Shows the region as it was last heard of. A city that hasn't been seen yet is bare land.
    func show(_ name: String, seed: Int32, settled: [RegionLand.Quarter: String], sights: [RegionLand.Quarter: CitySight]) {
        bar.setText(name, named: "region")
        self.settled = settled
        // A new connection has seen nothing yet, so what's here stays until it has.
        let seen = self.sights.merging(sights) { $1 }
        let isSameLand = land?.seed == seed
        guard !isSameLand || seen != self.sights else { return }
        if !isSameLand { land = (seed, RegionLand(seed: seed).map) }
        self.sights = seen
        bar.setText(gameText.string(RegionText.people, Figures.count(seen.values.reduce(0) { $0 + $1.people })), named: "people")
        if let land { preview.show(Self.picture(of: land.map, seen)) }
    }

    private static func picture(of land: TileMap, _ sights: [RegionLand.Quarter: CitySight]) -> TileMap {
        let (width, height) = (TileMap.defaultWidth, TileMap.defaultHeight)
        let map = TileMap(width: land.width, height: land.height, terrain: (0..<land.height).flatMap { y in (0..<land.width).map { x in land[x, y].kind } })
        for (quarter, sight) in sights {
            for y in 0..<height {
                for x in 0..<width { map.setState(quarter.column * width + x, quarter.row * height + y, sight.picture[x, y]) }
            }
        }
        return map
    }

    // MARK: Each frame

    private var screen: Vector2 { Vector2(x: Float(GetScreenWidth()), y: Float(GetScreenHeight())) }

    // The land keeps its shape, as big as fits under the bar.
    private var landBounds: Rectangle {
        let space = Vector2(x: screen.x - 2 * Self.margin, y: bottom - bar.windowSize.y - 2 * Self.margin)
        let scale = max(0, min(space.x / Float(RegionLand.width), space.y / Float(RegionLand.height)))
        let size = Vector2(x: Float(RegionLand.width) * scale, y: Float(RegionLand.height) * scale)
        return Rectangle(x: (screen.x - size.x) / 2, y: (bar.windowSize.y + bottom - size.y) / 2, width: size.x, height: size.y)
    }

    private func quarter(at point: Vector2) -> RegionLand.Quarter? {
        RegionLand.Quarter.allCases.first { CheckCollisionPointRec(point, LandPreview.bounds(of: $0, in: landBounds)) }
    }

    /// The bar's controls, then a region for each quarter of the land, named as the quarter is,
    /// with its city's name: disabled when a click on it does nothing, and selected when it's the
    /// player's own. For the screen's snapshot.
    func snapshot() -> [ControlSnapshot] {
        bar.snapshot(at: .zero) + RegionLand.Quarter.allCases.map { quarter in
            ControlSnapshot(
                name: quarter.rawValue, kind: .region, bounds: LandPreview.bounds(of: quarter, in: landBounds), text: settled[quarter],
                isDisabled: !isOpen(quarter), isSelected: quarter == own)
        }
    }

    /// Whether a click on a quarter does anything: any city opens, and an empty one is
    /// founded by whoever has no city.
    private func isOpen(_ quarter: RegionLand.Quarter) -> Bool { canFound || settled[quarter] != nil }

    /// Answers the pointer. `about` says what a click does, `isCovered` that a window is over it, and
    /// `bottom` is where the space for the region ends.
    func update(bottom: Float, own: RegionLand.Quarter?, hasCity: Bool, canFound: Bool, about: String, takesInput: Bool, isCovered: Bool) {
        (self.bottom, self.own, self.canFound) = (bottom, own, canFound)
        bar.setWindowSize(Vector2(x: screen.x, y: bar.windowSize.y))
        // With a city to go back to, leaving is on its menu.
        bar.setHidden(hasCity || onChat == nil, named: "leave")
        bar.setHidden(hasCity || onChat != nil, named: "leaveAlone")
        bar.setText(about, named: "about")
        hovered = nil
        guard takesInput, !isCovered else { return }
        for case .pressed(let name) in bar.update(at: .zero) {
            if name == "chat" { onChat?() } else { onLeave?() }
        }
        guard let quarter = quarter(at: GetMousePosition()), isOpen(quarter) else { return }
        hovered = quarter
        guard IsMouseButtonPressed(.left) else { return }
        if settled[quarter] == nil { onPick?(quarter) } else { onVisit?(quarter) }
    }

    /// Draws the land's picture when it has changed. Call before `BeginDrawing`.
    func refresh() { preview.refresh() }

    var barHeight: Float { bar.windowSize.y }

    func draw() {
        let theme = Interface.theme
        ClearBackground(Palette.background)
        let place = landBounds
        preview.draw(in: place)
        let line = Fade(theme.inputBackground, 0.7)
        DrawRectangleRec(Rectangle(x: place.x + place.width / 2 - 1, y: place.y, width: 2, height: place.height), line)
        DrawRectangleRec(Rectangle(x: place.x, y: place.y + place.height / 2 - 1, width: place.width, height: 2), line)
        for quarter in RegionLand.Quarter.allCases {
            let tile = LandPreview.bounds(of: quarter, in: place)
            if quarter == hovered { DrawRectangleLinesEx(tile, 4, Palette.hover) } else if quarter == own { DrawRectangleLinesEx(tile, 3, theme.inputBackground) }
            drawLabel(of: quarter, in: tile)
        }
        let panel = Rectangle(x: 0, y: 0, width: screen.x, height: bar.windowSize.y)
        theme.fillRectangle(panel, theme.panel)
        theme.outlineRectangle(panel, theme.border)
        bar.draw(at: .zero)
    }

    private func drawLabel(of quarter: RegionLand.Quarter, in tile: Rectangle) {
        let theme = Interface.theme
        var lines: [(text: String, size: Int, color: Color)] = []
        if let name = settled[quarter] {
            lines.append((name, Self.nameSize, quarter == own ? theme.accent : theme.text))
            // Until the host has said how it looks, only its name is known.
            if let sight = sights[quarter] {
                if let mayor = mayorLine(sight.mayor) { lines.append((mayor, Self.lineSize, theme.text)) }
                lines.append((gameText.string(SharedText.population, Figures.count(sight.people)), Self.lineSize, theme.secondaryText))
            }
        } else {
            lines.append((gameText.string(quarter == hovered ? RegionText.foundHere : .emptyQuarter), Self.lineSize, theme.secondaryText))
        }
        lines = lines.map { (Interface.shortened($0.text, size: $0.size, to: tile.width - 40), $0.size, $0.color) }
        let width = Float(lines.map { theme.textWidth(of: $0.text, size: $0.size) }.max() ?? 0) + 24
        let height = Float(lines.reduce(0) { $0 + $1.size + 4 }) + 8
        // At the top, so what's built shows under it.
        let label = Rectangle(x: (tile.x + (tile.width - width) / 2).rounded(), y: (tile.y + Self.margin).rounded(), width: width, height: height)
        if sights[quarter]?.mayor?.isHere == true {
            theme.fillRectangle(Rectangle(x: label.x - 3, y: label.y - 3, width: label.width + 6, height: label.height + 6), Palette.here)
        }
        theme.fillRectangle(label, theme.inputBackground)
        var y = Int(label.y) + 6
        for (text, size, color) in lines {
            theme.drawText(text, x: Int(tile.x + (tile.width - Float(theme.textWidth(of: text, size: size))) / 2), y: y, size: size, color: color)
            y += size + 4
        }
    }

    private func mayorLine(_ mayor: CitySight.Mayor?) -> String? {
        mayor.map { RegionRole.mayor.line($0.isHere ? .mayor : .mayorAway, $0.name) } ?? noMayor
    }

    /// Releases what it drew with. Call before `CloseWindow`.
    func unload() { preview.unload() }
}
