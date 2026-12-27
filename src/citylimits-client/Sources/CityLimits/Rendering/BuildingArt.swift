import CityLimitsCore
import Foundation
import Raylib

/// The drawings of a city's buildings, by their ids: what mods bring, loaded when the city opens
/// and unloaded when it closes, or else the game's own. One that's missing or the wrong size is
/// reported, and the building is drawn as what it stands on.
@MainActor
final class BuildingArt {
    private let assets: GameAssets
    // The ids of the small ones.
    private let small: Set<String>
    private var brought: [String: Texture2D] = [:]

    /// What couldn't be loaded: a line for the news ticker, and the file, for the log.
    private(set) var problems: [(text: String, file: String?)] = []

    /// Loads the drawings the definitions name. Call after `InitWindow`.
    init(definitions: CityDefinitions, assets: GameAssets) {
        self.assets = assets
        small = Set(definitions.buildings.filter { $0.standsOn == .smallBuilding }.map(\.id))
        for building in definitions.buildings {
            guard let file = building.drawing else { continue }
            let what = "\(building.name)'s image", before = problems.count
            if let texture = loadModTexture(file, what, problems: &problems) {
                if let wrong = ZoneArtLayout.building(on: building.standsOn).check(width: texture.width, height: texture.height) {
                    problems.append(("\(what) \(wrong)", file))
                    UnloadTexture(texture)
                } else {
                    brought[building.id] = texture
                }
            }
            for index in before..<problems.count { problems[index].text += ", so it's drawn as a \(building.standsOn == .smallBuilding ? "solar panel" : "hospital")" }
        }
    }

    /// A building's own drawing, as wide as its tiles, or nil when it looks like what it stands on.
    func drawing(_ id: String) -> Texture2D? { brought[id] ?? assets.building(id) }

    /// Draws a building whole, as its own drawing or what it stands on, and says whether there was
    /// either to draw.
    func draw(_ id: String, in area: Rectangle) -> Bool {
        if let drawing = drawing(id) ?? (small.contains(id) ? drawing(CityDefinitions.solarPanel) : nil) {
            DrawTexturePro(drawing, Rectangle(x: 0, y: 0, width: Float(drawing.width), height: Float(drawing.height)), area, .zero, 0, .white)
            return true
        }
        return !small.contains(id) && drawGames(.hospital, in: area)
    }

    /// Draws what a tool places whole: a building, or one of the game's own.
    func draw(_ tool: PaletteTool, in area: Rectangle) -> Bool {
        if let id = tool.building?.id { return draw(id, in: area) }
        return tool.action.map { drawGames($0.use, in: area) } ?? false
    }

    /// Draws what a tool places in the middle of an area, as large as fits. The drawings are pixels, so they're only
    /// ever made whole times bigger, unless the area has no room for even one.
    func drawWhole(_ tool: PaletteTool, in area: Rectangle) -> Bool {
        let own = Float((tool.building?.standsOn ?? tool.action?.use ?? .hospital).footprint * ZoneArtLayout.tilePixels)
        let room = min(area.width, area.height), side = room < own ? room : (room / own).rounded(.down) * own
        return draw(tool, in: Rectangle(x: (area.x + (area.width - side) / 2).rounded(), y: (area.y + (area.height - side) / 2).rounded(), width: side, height: side))
    }

    private func drawGames(_ use: TileUse, in area: Rectangle) -> Bool {
        guard let sheet = assets.tileSheet, let first = MicropolisTiles.firstTile(of: use) else { return false }
        let size = use.footprint, tile = Vector2(x: area.width / Float(size), y: area.height / Float(size))
        for part in 0..<(size * size) {
            let place = Rectangle(x: area.x + Float(part % size) * tile.x, y: area.y + Float(part / size) * tile.y, width: tile.x, height: tile.y)
            DrawTexturePro(sheet, TileAtlas.source(first + part), place, .zero, 0, .white)
        }
        return true
    }

    /// Releases every texture. Call before `CloseWindow`.
    func unload() {
        for texture in brought.values { UnloadTexture(texture) }
        brought.removeAll()
    }
}
