import CityLimitsCore
import Hudini
import Raylib

/// Draws the city's map. What's part of the map (ground, roads, zones, buildings) is drawn into
/// cached 32 by 32 tile textures, redrawn only when a tile in them changes, so a frame draws a few
/// textures, not every tile. What moves each frame (traffic, fires, floods, radiation, the
/// hover, a tool's preview) is drawn over them.
@MainActor
final class MapRenderer {
    static let tileSize = 16
    static let chunkTiles = 32

    private let city: CitySimulation
    private let sheet: Texture2D?
    private let zoneTypeArt: ZoneTypeArt?
    // The drawing of a building, by its id, or nil to draw what it stands on.
    private let building: (String) -> Texture2D?
    private var chunks: [RenderTexture2D] = []
    private var stale: [Bool] = []
    private var anyStale = true
    private let chunkColumns: Int
    private var watcher: Int?

    // Micropolis fills a powered stadium when the count and its place come round to a multiple of
    // 32, and empties it eight counts later.
    private static let stadiumGameRound = 32
    private static let stadiumGameCounts = 8

    init(city: CitySimulation, sheet: Texture2D?, zoneTypeArt: ZoneTypeArt? = nil, building: @escaping (String) -> Texture2D? = { _ in nil }) {
        self.city = city
        self.sheet = sheet
        self.zoneTypeArt = zoneTypeArt
        self.building = building
        let map = city.map
        chunkColumns = (map.width + Self.chunkTiles - 1) / Self.chunkTiles
        let rows = (map.height + Self.chunkTiles - 1) / Self.chunkTiles
        for index in 0..<(chunkColumns * rows) {
            let tiles = Self.tiles(of: index, columns: chunkColumns, map: map)
            let chunk = LoadRenderTexture(tiles.width * Self.tileSize, tiles.height * Self.tileSize)
            guard IsRenderTextureValid(chunk) else {
                // Without a cache, the map is drawn tile by tile, which is slower but still right.
                for made in chunks { UnloadRenderTexture(made) }
                chunks = []
                break
            }
            SetTextureFilter(chunk.texture, .point)
            chunks.append(chunk)
        }
        stale = Array(repeating: true, count: chunks.count)
        // A tile's drawing can depend on the tiles around it, so a change stales the chunks of the
        // 3 by 3 around it.
        watcher = map.watch { [weak self] x, y in
            guard let self else { return }
            for dy in -1...1 {
                for dx in -1...1 where map.contains(x + dx, y + dy) {
                    self.stale[((y + dy) / Self.chunkTiles) * self.chunkColumns + (x + dx) / Self.chunkTiles] = true
                    self.anyStale = true
                }
            }
        }
    }

    var isCached: Bool { !chunks.isEmpty }

    /// Releases the chunks. Call before `CloseWindow`, and before dropping the renderer.
    func unload() {
        for chunk in chunks { UnloadRenderTexture(chunk) }
        chunks = []
        stale = []
        if let watcher { city.map.stopWatching(watcher) }
        watcher = nil
    }

    private static func tiles(of index: Int, columns: Int, map: TileMap) -> (x: Int, y: Int, width: Int, height: Int) {
        let x = index % columns * chunkTiles, y = index / columns * chunkTiles
        return (x, y, min(chunkTiles, map.width - x), min(chunkTiles, map.height - y))
    }

    /// Redraws the chunks that changed. Call before `BeginDrawing`: it draws into textures.
    func refresh() {
        guard anyStale, isCached else { return }
        for index in chunks.indices where stale[index] {
            let tiles = Self.tiles(of: index, columns: chunkColumns, map: city.map)
            BeginTextureMode(chunks[index])
            ClearBackground(Color(r: 0, g: 0, b: 0, a: 0))
            for y in tiles.y..<(tiles.y + tiles.height) {
                for x in tiles.x..<(tiles.x + tiles.width) {
                    drawTile(x, y, left: (x - tiles.x) * Self.tileSize, top: (y - tiles.y) * Self.tileSize)
                }
            }
            EndTextureMode()
            stale[index] = false
        }
        anyStale = false
    }

    // MARK: Drawing in the camera

    /// The tiles in view, clamped to the map.
    func visibleRange(_ camera: ViewportCamera) -> (minX: Int, minY: Int, maxX: Int, maxY: Int) {
        let topLeft = camera.worldPoint(forScreenPoint: .zero)
        let bottomRight = camera.worldPoint(forScreenPoint: camera.screenSize)
        let size = Float(Self.tileSize)
        return (
            max(0, Int((topLeft.x / size).rounded(.down))), max(0, Int((topLeft.y / size).rounded(.down))),
            min(city.map.width - 1, Int((bottomRight.x / size).rounded(.up))),
            min(city.map.height - 1, Int((bottomRight.y / size).rounded(.up))))
    }

    /// Draws the map and its overlays. Call inside `BeginMode2D`.
    func draw(_ camera: ViewportCamera, trafficFrame: Int, fireFrame: Int) {
        let view = visibleRange(camera)
        guard view.minX <= view.maxX, view.minY <= view.maxY else { return }
        if isCached {
            for row in (view.minY / Self.chunkTiles)...(view.maxY / Self.chunkTiles) {
                for column in (view.minX / Self.chunkTiles)...(view.maxX / Self.chunkTiles) {
                    let texture = chunks[row * chunkColumns + column].texture
                    // A render texture is stored upside down, so it's drawn with a negative source height.
                    let source = Rectangle(x: 0, y: 0, width: Float(texture.width), height: -Float(texture.height))
                    let destination = Rectangle(
                        x: Float(column * Self.chunkTiles * Self.tileSize), y: Float(row * Self.chunkTiles * Self.tileSize),
                        width: Float(texture.width), height: Float(texture.height))
                    DrawTexturePro(texture, source, destination, .zero, 0, .white)
                }
            }
        } else {
            for y in view.minY...view.maxY {
                for x in view.minX...view.maxX { drawTile(x, y, left: x * Self.tileSize, top: y * Self.tileSize) }
            }
        }

        let hazards = city.hazards
        let anyHazard = hazards.fires.count > 0 || hazards.floods.count > 0 || hazards.radiation.count > 0
        for y in view.minY...view.maxY {
            for x in view.minX...view.maxX {
                // Traffic moves every frame, so a road showing some is drawn again from its frame.
                let level = city.traffic.level(x, y)
                if level != .none, sheet != nil {
                    let road = index(of: x, y)
                    drawSheet(TileAtlas.traffic(road: road, level, frame: trafficFrame), x, y)
                }
                guard anyHazard else { continue }
                if hazards.isFlooded(x, y) { drawSheet(MicropolisTiles.flood(x, y), x, y, fallback: Palette.flood) }
                if hazards.isRadioactive(x, y) { drawSheet(MicropolisTiles.radiation, x, y, fallback: Palette.radiation) }
                if hazards.isBurning(x, y) { drawSheet(TileAtlas.fire(x, y, frame: fireFrame), x, y, fallback: Palette.fire) }
            }
        }
        drawOpenBridges()
        drawStadiumGames(view, frame: fireFrame)

        if camera.zoom >= 0.75 {
            let size = Float(Self.tileSize)
            for x in view.minX...(view.maxX + 1) {
                DrawLineEx(Vector2(x: Float(x) * size, y: Float(view.minY) * size), Vector2(x: Float(x) * size, y: Float(view.maxY + 1) * size), 0.5, Palette.grid)
            }
            for y in view.minY...(view.maxY + 1) {
                DrawLineEx(Vector2(x: Float(view.minX) * size, y: Float(y) * size), Vector2(x: Float(view.maxX + 1) * size, y: Float(y) * size), 0.5, Palette.grid)
            }
        }
    }

    /// A lightning bolt over every zone and building without power, blinking twice a second.
    func drawUnpowered(_ camera: ViewportCamera, seconds: Double) {
        guard Int(seconds * 2) % 2 == 0 else { return }
        let view = visibleRange(camera)
        guard view.minX <= view.maxX, view.minY <= view.maxY else { return }
        for y in view.minY...view.maxY {
            for x in view.minX...view.maxX where city.map[x, y].isBuildingCenter && !city.map[x, y].powered {
                drawSheet(TileAtlas.lightningBolt, x, y, fallback: Palette.unpowered)
            }
        }
    }

    // The bridges that are up for the ship, over the road and its traffic.
    private func drawOpenBridges() {
        guard sheet != nil else { return }
        for bridge in city.vehicles.openBridges(on: city.map) {
            for tile in MicropolisTiles.openDrawings(of: bridge, on: city.map) { drawSheet(tile.number, tile.x, tile.y) }
        }
    }

    // A powered stadium partly in view has its centre at most a tile up or left of the view, and
    // two right or down of it.
    private func drawStadiumGames(_ view: (minX: Int, minY: Int, maxX: Int, maxY: Int), frame: Int) {
        guard sheet != nil else { return }
        let map = city.map
        for y in max(view.minY - 2, 0)...min(view.maxY + 1, map.height - 1) {
            for x in max(view.minX - 2, 0)...min(view.maxX + 1, map.width - 1) {
                let center = map[x, y]
                guard center.use == .stadium, center.isBuildingCenter, center.powered,
                    (city.cityTime + x + y) % Self.stadiumGameRound < Self.stadiumGameCounts
                else { continue }
                let size = TileUse.stadium.footprint
                for part in 0..<Footprint.parts(size) {
                    let offset = Footprint.offsetFromCenter(part: part, size: size)
                    let (px, py) = (x + offset.dx, y + offset.dy)
                    let state = map.state(atOrDefault: px, py)
                    // Only the stadium's own tiles fill: a hole, a fire, or a flood stays as it is.
                    guard state.use == .stadium, state.zonePart == part, !city.hazards.isBurning(px, py), !city.hazards.isFlooded(px, py) else {
                        continue
                    }
                    let drawing = switch part {
                    case TileAtlas.footballGamePart: TileAtlas.footballGame(lower: false, frame: frame)
                    case TileAtlas.footballGameLowerPart: TileAtlas.footballGame(lower: true, frame: frame)
                    default: TileAtlas.fullStadium(part: part)
                    }
                    drawSheet(drawing, px, py)
                }
            }
        }
    }

    func drawExplosion(_ x: Int, _ y: Int, frame: Int) {
        drawSheet(TileAtlas.explosion(frame: frame), x, y, fallback: Palette.fire)
    }

    /// The outline of the tile under the pointer, or of `across` tiles each way with it in the middle.
    func drawHover(_ camera: ViewportCamera, tile: (x: Int, y: Int)?, across: Int = 1) {
        guard let tile else { return }
        let size = Float(Self.tileSize), side = Float(across) * size
        DrawRectangleLinesEx(
            Rectangle(x: Float(tile.x - across / 2) * size, y: Float(tile.y - across / 2) * size, width: side, height: side), 1 / camera.zoom, Palette.hover)
    }

    /// A stroke as it would be built: each tile it changes, the roads, rail, and lines beside it
    /// as they'd join, and its outline, red when it's refused.
    func drawPreview(_ plan: BuildPlan, _ camera: ViewportCamera, outline: Color = Palette.hover) {
        for tile in plan.tiles {
            drawPlanned(plan, tile.x, tile.y)
            for step in [(0, -1), (1, 0), (0, 1), (-1, 0)] {
                let (x, y) = (tile.x + step.0, tile.y + step.1)
                guard city.map.contains(x, y), plan.planned(x, y) == nil else { continue }
                let state = city.map[x, y]
                if state.hasRoad || state.isRail || state.hasPowerLine { drawPlanned(plan, x, y) }
            }
        }
        drawOutline(plan, camera, color: outline)
    }

    /// The outline of a stroke alone, red when it's refused.
    func drawOutline(_ plan: BuildPlan, _ camera: ViewportCamera, color: Color = Palette.hover) {
        let bounds = plan.bounds, size = Float(Self.tileSize)
        DrawRectangleLinesEx(
            Rectangle(x: Float(bounds.x) * size, y: Float(bounds.y) * size, width: Float(bounds.width) * size, height: Float(bounds.height) * size),
            2 / camera.zoom, plan.emptyResult?.status == .refused ? Palette.refused : color)
    }

    /// Where a building would reach: outlined, and tinted where that's only for the new one, in red where it
    /// would do harm.
    func drawReach(_ reach: ReachPreview, _ camera: ViewportCamera) {
        let side = Float(reach.blockSize * Self.tileSize), line = 2 / camera.zoom
        let (right, bottom) = (Float(city.map.width * Self.tileSize), Float(city.map.height * Self.tileSize))
        let (color, tint) = reach.isUnwelcome ? (Palette.harmEdge, Palette.harmGained) : (Palette.reachEdge, Palette.reachGained)
        func block(_ column: Int, _ row: Int) -> ReachPreview.Block {
            let index = row * reach.columns + column
            return column >= 0 && column < reach.columns && reach.blocks.indices.contains(index) ? reach.blocks[index] : .outOfReach
        }
        for index in reach.blocks.indices where reach.blocks[index] != .outOfReach {
            let (column, row) = (index % reach.columns, index / reach.columns)
            let (x, y) = (Float(column) * side, Float(row) * side)
            // The last blocks can go past the map's edge.
            let (width, height) = (min(side, right - x), min(side, bottom - y))
            if reach.blocks[index] == .gained { DrawRectangleRec(Rectangle(x: x, y: y, width: width, height: height), tint) }
            for (step, edge) in [
                ((0, -1), Rectangle(x: x, y: y, width: width, height: line)), ((0, 1), Rectangle(x: x, y: y + height - line, width: width, height: line)),
                ((-1, 0), Rectangle(x: x, y: y, width: line, height: height)), ((1, 0), Rectangle(x: x + width - line, y: y, width: line, height: height)),
            ] where block(column + step.0, row + step.1) == .outOfReach {
                DrawRectangleRec(edge, color)
            }
        }
    }

    // A planned zone is new, so it shows undeveloped; a planned tile is built on or cleared, so it
    // has no shore or wood edge.
    private func drawPlanned(_ plan: BuildPlan, _ x: Int, _ y: Int) {
        let state = plan.state(x, y)
        if state.use.holdsBuildings, plan.planned(x, y) != nil, let drawing = drawing(of: plan.type, on: state.use) {
            draw(drawing, state, in: Self.place(of: x, y))
            return
        }
        let zoneType = plan.type.flatMap { zoneTypeArt?.drawings(forType: $0, on: state.use) }
        let drawing = MicropolisTiles.number(
            state, roads: plan.connections(.road, x, y), lines: plan.connections(.power, x, y), rails: plan.connections(.rail, x, y),
            ground: [], center: .grass, zoneType: zoneType, x: x, y: y)
        drawSheet(drawing, x, y, fallback: Palette.tile(state))
    }

    /// Draws a zone or building in the middle of `area`, as big as whole pixels let it, with what's
    /// wrong there over it. A road, a line, or a park is drawn with the tiles around it, as one
    /// tile alone says little. Call outside the camera.
    func drawBuilding(_ query: CityQuery, in area: Rectangle, fireFrame: Int) {
        let footprint = query.state.use.footprint
        let margin = footprint == 1 ? 1 : 0
        let size = footprint + margin * 2
        let side = Float(size * Self.tileSize)
        let tile = Float(Self.tileSize) * max(1, (min(area.width, area.height) / side).rounded(.down))
        let corner = Footprint.offsetFromCenter(part: 0, size: footprint)
        let left = (area.x + (area.width - tile * Float(size)) / 2).rounded(), top = (area.y + (area.height - tile * Float(size)) / 2).rounded()
        for row in 0..<size {
            for column in 0..<size {
                let (x, y) = (query.x + corner.dx - margin + column, query.y + corner.dy - margin + row)
                guard city.map.contains(x, y) else { continue }
                let place = Rectangle(x: left + Float(column) * tile, y: top + Float(row) * tile, width: tile, height: tile)
                drawTile(x, y, in: place)
                if city.hazards.isFlooded(x, y) { drawSheet(MicropolisTiles.flood(x, y), in: place, fallback: Palette.flood) }
                if city.hazards.isRadioactive(x, y) { drawSheet(MicropolisTiles.radiation, in: place, fallback: Palette.radiation) }
                if city.hazards.isBurning(x, y) { drawSheet(TileAtlas.fire(x, y, frame: fireFrame), in: place, fallback: Palette.fire) }
            }
        }
    }

    // MARK: Tiles

    private func index(of x: Int, _ y: Int) -> Int {
        let map = city.map
        let zoneType = map[x, y].isZoned ? zoneTypeArt?.drawings(forCenter: map.centerState(x, y)) : nil
        return MicropolisTiles.number(on: map, x, y, zoneType: zoneType)
    }

    private func drawTile(_ x: Int, _ y: Int, left: Int, top: Int) {
        drawTile(x, y, in: Rectangle(x: Float(left), y: Float(top), width: Float(Self.tileSize), height: Float(Self.tileSize)))
    }

    private func drawTile(_ x: Int, _ y: Int, in destination: Rectangle) {
        guard let sheet else {
            DrawRectangleRec(destination, Palette.tile(city.map[x, y]))
            return
        }
        let state = city.map[x, y]
        if state.use.holdsBuildings, let drawing = drawing(of: city.definitions.building(of: city.map.centerState(x, y), on: city.map)?.id, on: state.use) {
            draw(drawing, state, in: destination)
            return
        }
        draw(index(of: x, y), sheet, destination)
    }

    // A building's own drawing. The tile sheet has nothing 2 by 2, so a small building without one looks
    // like a solar panel, as a bigger one looks like a hospital.
    private func drawing(of id: String?, on use: TileUse) -> Texture2D? {
        id.flatMap(building) ?? (use == .smallBuilding ? building(CityDefinitions.solarPanel) : nil)
    }

    // One tile of a building's own drawing.
    private func draw(_ drawing: Texture2D, _ state: TileState, in destination: Rectangle) {
        let size = state.use.footprint, part = state.zonePart, tile = Float(Self.tileSize)
        let source = Rectangle(x: Float(part % size) * tile, y: Float(part / size) * tile, width: tile, height: tile)
        DrawTexturePro(drawing, source, destination, .zero, 0, .white)
    }

    private static func place(of x: Int, _ y: Int) -> Rectangle {
        Rectangle(x: Float(x * tileSize), y: Float(y * tileSize), width: Float(tileSize), height: Float(tileSize))
    }

    // A drawing from the base game's sheet, or from the zone types' when its number is theirs.
    private func draw(_ drawing: Int, _ sheet: Texture2D, _ destination: Rectangle) {
        if drawing >= ZoneTypeArt.firstIndex {
            guard let (texture, source) = zoneTypeArt?.source(drawing) else { return }
            DrawTexturePro(texture, source, destination, .zero, 0, .white)
            return
        }
        DrawTexturePro(sheet, TileAtlas.source(drawing), destination, .zero, 0, .white)
    }

    private func drawSheet(_ drawing: Int, _ x: Int, _ y: Int, fallback: Color = Palette.fire) {
        drawSheet(drawing, in: Self.place(of: x, y), fallback: fallback)
    }

    private func drawSheet(_ drawing: Int, in destination: Rectangle, fallback: Color) {
        guard let sheet else {
            DrawRectangleRec(destination, fallback)
            return
        }
        draw(drawing, sheet, destination)
    }
}
