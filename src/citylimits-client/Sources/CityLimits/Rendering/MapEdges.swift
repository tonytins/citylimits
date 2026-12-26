import CityLimitsCore
import Hudini
import Raylib

/// The markers at the map's edges: the name of the city beyond each one in sight, and an arrow
/// where a road, rail, or power line runs off the map. An arrow is dim where the line stops at the
/// border, with nothing in the real city there to meet it.
@MainActor
struct MapEdges {
    private static let textSize = 14
    private static let margin: Float = 8
    private static let mostWidth: Float = 220

    /// Draws them over the map, whose part in sight ends at `bottom`, in the screen's pixels. The names
    /// are the interface's, and grow with it; the arrows are the map's.
    func draw(_ city: CitySimulation, _ camera: ViewportCamera, bottom: Float) {
        let size = Float(MapRenderer.tileSize)
        let corner = camera.screenPoint(forWorldPoint: .zero)
        let far = camera.screenPoint(forWorldPoint: Vector2(x: Float(city.map.width) * size, y: Float(city.map.height) * size))
        let map = Rectangle(x: corner.x, y: corner.y, width: far.x - corner.x, height: far.y - corner.y)
        let screen = Rectangle(x: 0, y: 0, width: Float(GetScreenWidth()), height: bottom)
        for side in Side.allCases where Self.isInSight(side, of: map, on: screen) {
            let nextDoor = city.neighbours.nextDoor[side]
            let tile = size * camera.zoom
            city.neighbours.crossings(on: side) { x, y, what in
                let place = Rectangle(x: map.x + Float(x) * tile, y: map.y + Float(y) * tile, width: tile, height: tile)
                drawArrow(side, in: place, isLit: nextDoor.map { !$0.joined.isDisjoint(with: what) } ?? true)
            }
            let (name, seen, scale) = (nextDoor?.name ?? city.neighbours.neighbour(side).name, GetCollisionRec(map, screen), Interface.scale)
            scale.apply {
                drawName(name, side, Rectangle(x: seen.x / scale.factor, y: seen.y / scale.factor, width: seen.width / scale.factor, height: seen.height / scale.factor))
            }
        }
    }

    private static func isInSight(_ side: Side, of map: Rectangle, on screen: Rectangle) -> Bool {
        // The camera stops at the edge, give or take a rounding.
        switch side {
        case .north: map.y >= -1
        case .south: map.y + map.height <= screen.height + 1
        case .west: map.x >= -1
        case .east: map.x + map.width <= screen.width + 1
        }
    }

    private func drawArrow(_ side: Side, in tile: Rectangle, isLit: Bool) {
        // Zoomed far out, it's bigger than its tile, so it can still be seen.
        let (length, half) = (max(tile.width * 0.8, 10), max(tile.width * 0.35, 5))
        let middle = Vector2(x: tile.x + tile.width / 2, y: tile.y + tile.height / 2)
        // Towards the edge, and along it.
        let (way, across): (Vector2, Vector2) = switch side {
        case .north: (Vector2(x: 0, y: -1), Vector2(x: 1, y: 0))
        case .south: (Vector2(x: 0, y: 1), Vector2(x: -1, y: 0))
        case .east: (Vector2(x: 1, y: 0), Vector2(x: 0, y: 1))
        case .west: (Vector2(x: -1, y: 0), Vector2(x: 0, y: -1))
        }
        let tip = middle + way * (tile.width / 2)
        let base = tip - way * length
        let (left, right) = (base - across * half, base + across * half)
        DrawTriangle(tip, left, right, isLit ? Palette.crossing : Palette.crossingStopped)
        DrawTriangleLines(tip, left, right, Palette.crossingLine)
    }

    // In the middle of the part of the edge that's `seen`, in the interface's units.
    private func drawName(_ name: String, _ side: Side, _ seen: Rectangle) {
        let theme = Interface.theme
        let text = Interface.shortened(name, size: Self.textSize, to: Self.mostWidth)
        let (width, height) = (Float(theme.textWidth(of: text, size: Self.textSize)) + 16, Float(Self.textSize) + 8)
        // Clear of the arrows on the edge's own tiles.
        let inset = Self.margin + Float(MapRenderer.tileSize)
        let (middleX, middleY) = (seen.x + (seen.width - width) / 2, seen.y + (seen.height - height) / 2)
        let at = switch side {
        case .north: Vector2(x: middleX, y: seen.y + inset)
        case .south: Vector2(x: middleX, y: seen.y + seen.height - height - inset)
        case .west: Vector2(x: seen.x + inset, y: middleY)
        case .east: Vector2(x: seen.x + seen.width - width - inset, y: middleY)
        }
        let label = Rectangle(x: at.x.rounded(), y: at.y.rounded(), width: width, height: height)
        theme.fillRectangle(label, theme.inputBackground)
        theme.drawText(text, x: Int(label.x) + 8, y: Int(label.y) + 4, size: Self.textSize, color: theme.text)
    }
}
