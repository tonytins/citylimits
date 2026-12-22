import CityLimitsCore
import Foundation
import Raylib

/// Loads an image a mod names, called `what` when it's missing or can't be read. Call after
/// `InitWindow`.
@MainActor
func loadModTexture(_ file: String, _ what: String, problems: inout [(text: String, file: String?)]) -> Texture2D? {
    guard FileManager.default.fileExists(atPath: file) else {
        problems.append(("\(what) is missing", file))
        return nil
    }
    let texture = LoadTexture(file)
    guard IsTextureValid(texture) else {
        problems.append(("\(what) couldn't be loaded", file))
        return nil
    }
    SetTextureFilter(texture, .point)
    return texture
}

/// The drawings and icons of a city's zone types, loaded when the city opens and unloaded when it
/// closes. Each type's image is cut into tiles and packed into one sheet of its own, so the map is
/// drawn by tile numbers as the base game's sheet is: numbers from `firstIndex` on are in it. A
/// type whose image is missing or the wrong size is reported, and drawn as its core zone.
@MainActor
final class ZoneTypeArt {
    /// The first tile number in this sheet rather than the base game's.
    static let firstIndex = 1 << 20
    /// The tallest sheet made, in pixels, well inside what any GPU takes.
    static let mostSheetHeight = 8192

    private let city: CitySimulation
    private(set) var sheet: Texture2D?
    private var drawings: [String: MicropolisTiles.ZoneDrawings] = [:]
    private var icons: [String: Texture2D] = [:]
    private var selectedIcons: [String: Texture2D] = [:]

    /// What couldn't be loaded: a line for the news ticker, and the file, for the log.
    private(set) var problems: [(text: String, file: String?)] = []

    /// Loads the art the city's zone types name. Call after `InitWindow`.
    init(city: CitySimulation) {
        self.city = city
        let types = city.definitions.zoneTypes.values.sorted { $0.id < $1.id }
        loadDrawings(types)
        for type in types {
            if let icon = type.icon { icons[type.id] = loadModTexture(icon, "\(type.name)'s icon", problems: &problems) }
            if let selected = type.selectedIcon { selectedIcons[type.id] = loadModTexture(selected, "\(type.name)'s highlighted icon", problems: &problems) }
        }
    }

    private func loadDrawings(_ types: [ZoneSpec]) {
        let columns = TileAtlas.columns, tile = ZoneArtLayout.tilePixels
        var images: [(type: ZoneSpec, image: Image, first: Int)] = []
        var tiles = 0
        for type in types {
            guard let file = type.drawings else { continue }
            let core = city.definitions.zone(type.use).name.lowercased()
            let what = "\(type.name)'s image", fallback = "so it's drawn as a \(core)"
            guard FileManager.default.fileExists(atPath: file) else {
                problems.append(("\(what) is missing, \(fallback)", file))
                continue
            }
            let image = LoadImage(file)
            guard IsImageValid(image) else {
                problems.append(("\(what) couldn't be loaded, \(fallback)", file))
                continue
            }
            let layout = ZoneArtLayout(type)
            if let wrong = layout.check(width: image.width, height: image.height) {
                problems.append(("\(what) \(wrong), \(fallback)", file))
                UnloadImage(image)
                continue
            }
            let needed = layout.cells * ZoneLayout.parts
            guard (tiles + needed + columns - 1) / columns * tile <= Self.mostSheetHeight else {
                problems.append(("\(what) doesn't fit with the other zone types' art, \(fallback)", file))
                UnloadImage(image)
                continue
            }
            images.append((type, image, tiles))
            tiles += needed
        }
        guard !images.isEmpty else { return }

        // Each cell's nine tiles go into the sheet in turn, row by row, as the base game's sheet
        // holds a zone's.
        var packed = GenImageColor(columns * tile, (tiles + columns - 1) / columns * tile, Color(r: 0, g: 0, b: 0, a: 0))
        for (type, image, first) in images {
            let layout = ZoneArtLayout(type)
            for cell in 0..<layout.cells {
                let origin = layout.origin(ofCell: cell)
                for part in 0..<ZoneLayout.parts {
                    let index = first + cell * ZoneLayout.parts + part
                    let source = Rectangle(
                        x: Float(origin.x + part % ZoneLayout.size * tile), y: Float(origin.y + part / ZoneLayout.size * tile),
                        width: Float(tile), height: Float(tile))
                    let destination = Rectangle(
                        x: Float(index % columns * tile), y: Float(index / columns * tile), width: Float(tile), height: Float(tile))
                    ImageDraw(&packed, image, source, destination, .white)
                }
            }
            drawings[type.id] = MicropolisTiles.ZoneDrawings(
                emptyZone: Self.firstIndex + first, firstBuilding: Self.firstIndex + first + ZoneLayout.parts,
                levels: layout.levels, valueClasses: layout.valueClasses)
            UnloadImage(image)
        }
        let texture = LoadTextureFromImage(packed)
        UnloadImage(packed)
        guard IsTextureValid(texture) else {
            problems.append(("The zone types' images couldn't be loaded, so they're drawn as their core zones", nil))
            drawings.removeAll()
            return
        }
        SetTextureFilter(texture, .point)
        sheet = texture
    }

    /// The drawings of the zone type a zone's centre names, when it has its own and the
    /// definitions have it on that zone.
    func drawings(forCenter center: TileState) -> MicropolisTiles.ZoneDrawings? {
        guard center.zoneType > 0, !drawings.isEmpty, let id = city.map.zoneTypeID(center.zoneType) else { return nil }
        return drawings(forType: id, on: center.use)
    }

    /// The drawings of a zone type by id, when it has its own and is on that core zone.
    func drawings(forType id: String, on use: TileUse) -> MicropolisTiles.ZoneDrawings? {
        guard let found = drawings[id], city.definitions.zoneTypes[id]?.use == use else { return nil }
        return found
    }

    /// A zone type's button icon, or nil to draw its core zone's with a letter.
    func icon(_ id: String, selected: Bool) -> Texture2D? {
        selected ? selectedIcons[id] ?? icons[id] : icons[id]
    }

    /// The texture and place of a drawing in this sheet, for a tile number from `firstIndex` on.
    func source(_ index: Int) -> (texture: Texture2D, rectangle: Rectangle)? {
        guard index >= Self.firstIndex, let sheet else { return nil }
        return (sheet, TileAtlas.source(index - Self.firstIndex))
    }

    /// Releases every texture. Call before `CloseWindow`.
    func unload() {
        if let sheet { UnloadTexture(sheet) }
        sheet = nil
        for texture in icons.values { UnloadTexture(texture) }
        for texture in selectedIcons.values { UnloadTexture(texture) }
        icons.removeAll()
        selectedIcons.removeAll()
        drawings.removeAll()
    }
}
