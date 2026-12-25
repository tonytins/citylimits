import CityLimitsCore
import Hudini
import Raylib

/// The whole city drawn small, for the mini map, the data views, and the Neighbours map: in flat colours, or one of the
/// simulation's maps over them. It's drawn into a texture and redrawn only when the city's map
/// changes, another map is chosen, or the city starts a new count, since its maps change once a
/// cycle; without the texture it's drawn straight to the screen.
@MainActor
final class CityPicture {
    /// The simulation's maps, and one for each public service, by its id.
    enum Map: Hashable {
        case power, fire, police, crime, value, people, traffic, pollution
        case service(String)
    }

    // A value at or above these is shown in the highest band: a fully funded, powered, served
    // station on its own block, and a crowded block.
    private static let highCoverage = 218
    private static let highDensity = 200

    private let city: CitySimulation
    private let pixelsPerTile: Int
    private var texture: RenderTexture2D?
    private var watcher: Int?
    private var stale = true
    private var drawnAt = -1
    private var isDragging = false
    /// The map over the city, or nil for the city alone.
    var map: Map? { didSet { if map != oldValue { stale = true } } }

    /// A picture of `city`. Call after `InitWindow`.
    init(city: CitySimulation, pixelsPerTile: Int) {
        (self.city, self.pixelsPerTile) = (city, pixelsPerTile)
        let made = LoadRenderTexture(city.map.width * pixelsPerTile, city.map.height * pixelsPerTile)
        texture = IsRenderTextureValid(made) ? made : nil
        watcher = city.map.watch { [weak self] _, _ in self?.stale = true }
    }

    /// Stops watching the city and releases the texture. Call before `CloseWindow`.
    func unload() {
        if let texture { UnloadRenderTexture(texture) }
        texture = nil
        if let watcher { city.map.stopWatching(watcher) }
        watcher = nil
    }

    /// Moves the view to the place under the pointer while a press that began on the picture lasts,
    /// as far as the city goes. The map ends at `bottom`, in the interface's units, as `region` is.
    func drag(_ view: CityView, over region: Rectangle, bottom: Float, takesPress: Bool) {
        let (pointer, place) = (Interface.pointer, place(in: region))
        if IsMouseButtonPressed(.left) { isDragging = takesPress && CheckCollisionPointRec(pointer, place) }
        guard IsMouseButtonDown(.left) else { isDragging = false; return }
        guard isDragging, place.width > 0, place.height > 0 else { return }
        let size = Float(MapRenderer.tileSize)
        let x = min(max((pointer.x - place.x) / place.width, 0), 1) * Float(city.map.width) * size
        let y = min(max((pointer.y - place.y) / place.height, 0), 1) * Float(city.map.height) * size
        // The middle of what's seen, not of the screen.
        view.camera.center(on: Vector2(x: x, y: y + (view.camera.screenSize.y - bottom * Interface.scale.factor) / 2 / view.camera.zoom))
    }

    /// Redraws the texture when what it shows has changed. Call before `BeginDrawing`.
    func refresh() {
        guard let texture, stale || drawnAt != city.cityTime else { return }
        BeginTextureMode(texture)
        ClearBackground(.blank)
        drawTiles(left: 0, top: 0, pixels: Float(pixelsPerTile))
        EndTextureMode()
        stale = false
        drawnAt = city.cityTime
    }

    /// Draws it as big as fits `region`, with what `view` shows above `bottom` outlined.
    func draw(in region: Rectangle, outlining view: CityView, bottom: Float) {
        draw(in: region)
        drawOutline(view.camera, bottom: bottom, in: place(in: region))
    }

    /// Draws it as big as fits `region`.
    func draw(in region: Rectangle) {
        let place = place(in: region)
        if let texture {
            // A render texture is stored upside down, so it's drawn with a negative height.
            let source = Rectangle(x: 0, y: 0, width: Float(texture.texture.width), height: -Float(texture.texture.height))
            DrawTexturePro(texture.texture, source, place, .zero, 0, .white)
        } else {
            drawTiles(left: place.x, top: place.y, pixels: place.width / Float(city.map.width))
        }
    }

    // The city keeps its shape, centred in the region.
    private func place(in region: Rectangle) -> Rectangle {
        let (width, height) = (Float(city.map.width), Float(city.map.height))
        let scale = min(region.width / width, region.height / height)
        return Rectangle(
            x: region.x + (region.width - width * scale) / 2, y: region.y + (region.height - height * scale) / 2,
            width: width * scale, height: height * scale)
    }

    private func drawOutline(_ camera: ViewportCamera, bottom: Float, in place: Rectangle) {
        let topLeft = camera.worldPoint(forScreenPoint: .zero)
        let bottomRight = camera.worldPoint(forScreenPoint: Vector2(x: camera.screenSize.x, y: bottom * Interface.scale.factor))
        let size = Float(MapRenderer.tileSize)
        let scaleX = place.width / (Float(city.map.width) * size)
        let scaleY = place.height / (Float(city.map.height) * size)
        func clamp(_ value: Float, _ low: Float, _ length: Float) -> Float { min(max(value, low), low + length) }
        let left = clamp(place.x + topLeft.x * scaleX, place.x, place.width)
        let top = clamp(place.y + topLeft.y * scaleY, place.y, place.height)
        let right = clamp(place.x + bottomRight.x * scaleX, place.x, place.width)
        let low = clamp(place.y + bottomRight.y * scaleY, place.y, place.height)
        DrawRectangleLinesEx(Rectangle(x: left, y: top, width: right - left, height: low - top), 1, Palette.hover)
    }

    private func drawTiles(left: Float, top: Float, pixels: Float) {
        for y in 0..<city.map.height {
            for x in 0..<city.map.width {
                let cell = Rectangle(x: left + Float(x) * pixels, y: top + Float(y) * pixels, width: pixels, height: pixels)
                DrawRectangleRec(cell, color(x, y))
            }
        }
    }

    // MARK: Colours

    /// A tile in flat colours: fire or water over it first, then what's
    /// built, then the ground.
    static func cityColor(_ city: CitySimulation, _ x: Int, _ y: Int) -> Color {
        if city.hazards.isBurning(x, y) { return Palette.fire }
        if city.hazards.isFlooded(x, y) { return Palette.flood }
        if city.hazards.isRadioactive(x, y) { return Palette.radiation }
        return Palette.tile(city.map[x, y])
    }

    // The city in flat colours; a map shows its values over the city dimmed. A fire or a flood
    // shows on every map, so it can be found whichever is up.
    private func color(_ x: Int, _ y: Int) -> Color {
        let base = Self.cityColor(city, x, y)
        if city.hazards.isBurning(x, y) || city.hazards.isFlooded(x, y) { return base }
        switch map {
        case nil: return base
        case .power: return powerColor(x, y, base)
        case .fire: return Self.band(city.services.fireCoverage(x, y), Self.highCoverage, base)
        case .police: return Self.band(city.services.policeCoverage(x, y), Self.highCoverage, base)
        case .service(let id): return Self.band(city.coverStrength(of: id, x, y), Self.highCoverage, base)
        case .value: return Self.band(city.maps.landValue(x, y), CityMaps.maxLandValue, base)
        case .people: return Self.band(city.maps.density(x, y), Self.highDensity, base)
        case .traffic: return Self.band(city.traffic.density(x, y), TrafficMap.most, base)
        case .pollution: return Self.band(city.maps.pollution(x, y), CityMaps.mostPollution, base)
        case .crime: return Self.band(city.maps.crime(x, y), CityMaps.mostCrime, base)
        }
    }

    // As Micropolis shows power: a zone or building lit or dark by what its centre last had, the
    // lines that carry it, and everything else dimmed.
    private func powerColor(_ x: Int, _ y: Int, _ base: Color) -> Color {
        let state = city.map[x, y]
        if state.hasFootprint { return city.map.centerState(x, y).powered ? Palette.dataPowered : Palette.dataUnpowered }
        return state.hasPowerLine ? Palette.dataLine : Self.dim(base)
    }

    // A value in one of four bands, from a quarter of the high mark up; nothing at all shows the
    // city dimmed beneath.
    private static func band(_ value: Int, _ high: Int, _ base: Color) -> Color {
        guard value > 0 else { return dim(base) }
        let bands = Palette.dataBands
        return bands[min(value * bands.count / high, bands.count - 1)]
    }

    private static func dim(_ color: Color) -> Color { Color(r: color.r / 3, g: color.g / 3, b: color.b / 3, a: 255) }
}
