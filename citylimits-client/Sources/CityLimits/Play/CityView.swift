import CityLimitsCore
import Foundation
import Hudini
import Raylib

/// The city as the player sees it: the map in a camera that pans and zooms, the stroke being
/// dragged, and what's animated over the map (traffic, fires, explosions, the train, the city's
/// vehicles and menaces, and an earthquake's shake). It reads the city and never changes it,
/// apart from ordering a finished stroke.
@MainActor
final class CityView {
    private static let panSpeed: Float = 600
    // Explosions play a frame every other animation step; the few at once share a buffer.
    private static let mostExplosions = 8
    private static let stepsPerExplosionFrame = 2
    // An earthquake shakes the drawing from side to side for a moment; the city isn't moved.
    private static let shakeSeconds: Float = 1.5
    private static let shakePixels: Float = 4
    private static let shakesPerSecond: Float = 18

    let city: CitySimulation
    private let orders: CityOrders
    let camera = ViewportCamera()
    let renderer: MapRenderer
    private let assets: GameAssets
    private var traffic = TrafficAnimation()
    private(set) var fireFrame = 0
    private var explosions: [(x: Int, y: Int, steps: Int)] = []
    private var shakeLeft: Float = 0
    // The train runs at the traffic's pace, on random numbers of its own, so it never changes the city.
    private var train = Train()
    private var trainRandom = SystemRandomNumberGenerator()

    private(set) var stroke: BuildStroke?
    /// What the stroke being dragged would do.
    let preview = BuildPlan()
    /// The stroke a click would make with the tool held, or nil for none. Only its outline is shown.
    var aim: BuildStroke?
    private let aimed = BuildPlan()
    /// What the building being placed, or aimed, would add to its public service's reach, where it can stand.
    private(set) var cover: CoverPreview?
    // What it was worked out for. The city's count of residents only changes between ticks.
    private var coverAsked: (type: String?, x: Int, y: Int, tick: Int)?
    // Finished strokes whose order isn't answered yet, as they'd come out, drawn until it is.
    private var waiting: [Int: BuildPlan] = [:]
    private var lastOrder = 0

    init(orders: CityOrders, assets: GameAssets, zoneTypeArt: ZoneTypeArt? = nil, buildingArt: BuildingArt? = nil) {
        let city = orders.city
        (self.city, self.orders) = (city, orders)
        self.assets = assets
        renderer = MapRenderer(city: city, sheet: assets.tileSheet, zoneTypeArt: zoneTypeArt, building: buildingArt?.drawing ?? assets.building)
        explosions.reserveCapacity(Self.mostExplosions)
        camera.resize(to: Vector2(x: Float(GetScreenWidth()), y: Float(GetScreenHeight())))
        let size = Float(MapRenderer.tileSize)
        camera.center(on: Vector2(x: Float(city.map.width) * size / 2, y: Float(city.map.height) * size / 2))
    }

    func unload() { renderer.unload() }

    /// Hears what the city says that the view shows: explosions and earthquakes.
    func show(_ event: CityEvent) {
        switch event {
        case .exploded(let x, let y):
            // A new explosion takes the oldest one's place when the buffer is full.
            if explosions.count == Self.mostExplosions { explosions.removeFirst() }
            explosions.append((x, y, 0))
        case .earthquake:
            shakeLeft = Self.shakeSeconds
        default:
            break
        }
    }

    // MARK: Each frame

    /// Moves the animations on: traffic, fires, explosions, and the train, at the game's speed.
    func animate(_ elapsed: Float, speed: GameSpeed) {
        city.roads.ensureCurrent(city.map)
        let steps = traffic.advance(Double(elapsed), speed: speed)
        for _ in 0..<steps { train.step(map: city.map, population: city.demand.taxablePopulation, random: &trainRandom) }
        fireFrame = (fireFrame + steps) % MicropolisTiles.fireFrames
        var kept = 0
        for index in explosions.indices {
            explosions[index].steps += steps
            if explosions[index].steps < TileAtlas.explosionFrames * Self.stepsPerExplosionFrame {
                explosions[kept] = explosions[index]
                kept += 1
            }
        }
        explosions.removeLast(explosions.count - kept)
        shakeLeft = max(0, shakeLeft - elapsed)
    }

    /// Fits the camera to the window and the map, and plans the stroke being dragged, or aimed, again,
    /// so what's shown of it follows the city as it changes. The map's south edge scrolls clear of the bottom
    /// `covered` pixels, which the tools and the bar are over, and its east edge clear of the last
    /// `beside`, where a panel is.
    func update(covered: Float, beside: Float = 0) {
        camera.resize(to: Vector2(x: Float(GetScreenWidth()), y: Float(GetScreenHeight())))
        if let stroke { city.builder.plan(stroke, into: preview) }
        if let aim { city.builder.plan(aim, into: aimed) }
        planCover()
        let size = Float(MapRenderer.tileSize)
        camera.constrain(to: Vector2(
            x: Float(city.map.width) * size + beside / camera.zoom, y: Float(city.map.height) * size + covered / camera.zoom))
    }

    private func planCover() {
        guard let placed = stroke ?? aim, placed.action == .building, (stroke != nil ? preview : aimed).willChange,
            let building = placed.type.flatMap(city.definitions.building)
        else {
            (cover, coverAsked) = (nil, nil)
            return
        }
        let bounds = (stroke != nil ? preview : aimed).bounds
        let asked = (type: placed.type, x: bounds.x + bounds.width / 2, y: bounds.y + bounds.height / 2, tick: city.tickCount)
        if let coverAsked, coverAsked == asked { return }
        (cover, coverAsked) = (city.coverIfBuilt(building, asked.x, asked.y), asked)
    }

    /// How big the whole map is, as the camera counts.
    var mapSize: Vector2 { Vector2(x: Float(city.map.width * MapRenderer.tileSize), y: Float(city.map.height * MapRenderer.tileSize)) }

    /// Shows as much of the map as fits to the left of the last `beside` pixels.
    func showAll(beside: Float) {
        let size = Float(MapRenderer.tileSize)
        camera.zoom(to: min((camera.screenSize.x - beside) / (Float(city.map.width) * size), camera.screenSize.y / (Float(city.map.height) * size)))
        update(covered: 0, beside: beside)
    }

    /// Pans while WASD or the arrow keys are held, leaving the arrows alone while a window uses them.
    func panWithKeys(elapsed: Float, arrows: Bool = true) {
        // A shortcut's letter, as in Ctrl+S, isn't for the map.
        guard !ShortcutKeys.areHeld else { return }
        var pan = Vector2.zero
        if IsKeyDown(.a) || arrows && IsKeyDown(.left) { pan.x -= 1 }
        if IsKeyDown(.d) || arrows && IsKeyDown(.right) { pan.x += 1 }
        if IsKeyDown(.w) || arrows && IsKeyDown(.up) { pan.y -= 1 }
        if IsKeyDown(.s) || arrows && IsKeyDown(.down) { pan.y += 1 }
        if pan != .zero { self.pan(pan, elapsed: elapsed) }
    }

    /// Zooms around a point on the screen as + and - are typed, wherever the keyboard has them.
    func zoomWithKeys(at point: Vector2) {
        while let typed = GetCharPressed() {
            switch typed {
            case "+", "=": camera.zoom(at: point, by: 1)
            case "-", "_": camera.zoom(at: point, by: -1)
            default: break
            }
        }
    }

    /// Puts a tile in the middle of what shows above `bottom`.
    func look(at tile: (x: Int, y: Int), bottom: Float) {
        let size = Float(MapRenderer.tileSize)
        let below = (Float(GetScreenHeight()) - bottom) / 2 / camera.zoom
        camera.center(on: Vector2(x: (Float(tile.x) + 0.5) * size, y: (Float(tile.y) + 0.5) * size + below))
    }

    private func pan(_ direction: Vector2, elapsed: Float) {
        camera.pan(by: direction * (Self.panSpeed * elapsed / camera.zoom))
    }

    /// The tile under a point on the screen, or nil off the map.
    func tile(at screen: Vector2) -> (x: Int, y: Int)? {
        let tile = anyTile(at: screen)
        return city.map.contains(tile.x, tile.y) ? tile : nil
    }

    /// The tile that would be under a point on the screen if the map went on past its edges.
    func anyTile(at screen: Vector2) -> (x: Int, y: Int) {
        let world = camera.worldPoint(forScreenPoint: screen)
        let size = Float(MapRenderer.tileSize)
        return (Int((world.x / size).rounded(.down)), Int((world.y / size).rounded(.down)))
    }

    /// The map as the camera shows it above `bottom`, for the screen's snapshot.
    func snapshot(bottom: Float) -> ScreenSnapshot.MapView {
        let origin = camera.screenPoint(forWorldPoint: .zero)
        return ScreenSnapshot.MapView(
            columns: city.map.width, rows: city.map.height, tileSize: Float(MapRenderer.tileSize) * camera.zoom, originX: origin.x, originY: origin.y,
            area: Rectangle(x: 0, y: 0, width: Float(GetScreenWidth()), height: bottom))
    }

    // MARK: Strokes

    func beginStroke(_ action: BuildAction, type: String? = nil, at tile: (x: Int, y: Int)) {
        let stroke = BuildStroke(action, tile.x, tile.y, type: type)
        self.stroke = stroke
        city.builder.plan(stroke, into: preview)
    }

    func stretchStroke(to tile: (x: Int, y: Int)) {
        stroke?.drag(to: tile.x, tile.y)
    }

    func cancelStroke() { stroke = nil }

    /// Orders a stroke, and says what came of it once that's known.
    func order(_ stroke: BuildStroke, then answer: @escaping (BuildAction, BuildResult) -> Void) {
        lastOrder += 1
        let order = lastOrder
        let plan = BuildPlan()
        city.builder.plan(stroke, into: plan)
        waiting[order] = plan
        orders.give(.build(stroke)) { [weak self] result in
            self?.waiting[order] = nil
            guard case .built(var built) = result else { return }
            // A host says why it refused, and not the price.
            if built.reason == .notEnoughFunds, built.cost == 0 { built.cost = plan.cost }
            answer(stroke.action, built)
        }
    }

    // MARK: Drawing

    /// Redraws what changed in the map's cache. Call before `BeginDrawing`.
    func refresh() { renderer.refresh() }

    /// Draws the map, with an outline of what a click would build on, or else of the tile under the
    /// pointer, `hoverSize` tiles across.
    func drawMap(hover: (x: Int, y: Int)?, hoverSize: Int = 1) {
        var view = camera.raylibCamera
        if shakeLeft > 0 {
            view.offset.x += sin(shakeLeft * Self.shakesPerSecond * 2 * .pi) * Self.shakePixels * (shakeLeft / Self.shakeSeconds)
        }
        BeginMode2D(view)
        drawWhatStands()
        renderer.drawUnpowered(camera, seconds: GetTime())
        if let cover { renderer.drawCover(cover, camera) }
        for plan in waiting.values { renderer.drawPreview(plan, camera, outline: Palette.waiting) }
        if stroke != nil {
            renderer.drawPreview(preview, camera)
        } else if aim != nil {
            renderer.drawOutline(aimed, camera)
        } else {
            renderer.drawHover(camera, tile: hover, across: hoverSize)
        }
        EndMode2D()
    }

    /// Draws the city alone, for a photo: nothing that's there for the player, such as the stroke
    /// being dragged or the signs of zones without power.
    func drawCity() {
        BeginMode2D(camera.raylibCamera)
        drawWhatStands()
        EndMode2D()
    }

    // The map with all that moves on it. Call in the camera.
    private func drawWhatStands() {
        renderer.draw(camera, trafficFrame: traffic.frame, fireFrame: fireFrame)
        drawSprites()
        for explosion in explosions {
            renderer.drawExplosion(explosion.x, explosion.y, frame: explosion.steps / Self.stepsPerExplosionFrame)
        }
    }

    // The train, then the ship, the monster, the tornado, the plane, and the helicopter, the
    // aircraft above the rest, each centred on where it is but the tornado, whose foot is there,
    // as Micropolis draws them. A missing drawing leaves that one unseen.
    private func drawSprites() {
        func draw(_ texture: Texture2D?, _ x: Int, _ y: Int, foot: Bool = false) {
            guard let texture else { return }
            let top = foot ? y - texture.height + 8 : y - texture.height / 2
            DrawTexture(texture, x - texture.width / 2, top, .white)
        }
        if train.isRunning { draw(assets.trainFrame(train.frame), train.x, train.y) }
        let vehicles = city.vehicles, menaces = city.menaces
        if let ship = vehicles.ship { draw(assets.shipFrame(ship.frame), ship.x, ship.y) }
        if let monster = menaces.monster { draw(assets.monsterFrame(monster.frame), monster.x, monster.y) }
        if let tornado = menaces.tornado { draw(assets.tornadoFrame(tornado.frame), tornado.x, tornado.y, foot: true) }
        if let plane = vehicles.plane { draw(assets.planeFrame(plane.frame), plane.x, plane.y) }
        if let helicopter = vehicles.helicopter { draw(assets.helicopterFrame(helicopter.frame), helicopter.x, helicopter.y) }
    }
}
