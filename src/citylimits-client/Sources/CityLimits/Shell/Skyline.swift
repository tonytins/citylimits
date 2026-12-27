import CityLimitsCore
import Foundation
import Raylib

/// One building of a skyline, in a drawing 800 pixels high: where it starts, its size, what's on
/// its roof, and its lit windows, from its top left.
struct SkylineBuilding: Equatable {
    enum Roof: CaseIterable {
        case flat, stepped, mast, pitched, waterTower, shed
    }

    let x: Int
    let width: Int
    let height: Int
    let roof: Roof
    let windows: [SIMD2<Int>]
}

/// A row of buildings that repeats as it scrolls by. The seed picks them, so it's the same row
/// every time the game starts.
struct SkylineRow {
    /// What a row's buildings are picked from.
    struct Plan {
        let seed: Int32
        let width: Int
        let heights: ClosedRange<Int>
        let widths: ClosedRange<Int>
        /// The share of windows with a light on.
        let lit: Double
        /// The height at the foot of every building with no windows.
        var dark = 8
    }

    let width: Int
    let buildings: [SkylineBuilding]

    init(_ plan: Plan) {
        width = plan.width
        var generator = SeededGenerator(seed: plan.seed)
        var buildings: [SkylineBuilding] = []
        var x = 0
        while x < plan.width {
            var width = generator.next(in: plan.widths.lowerBound..<plan.widths.upperBound + 1)
            // The last one takes what's too narrow to build on, so the row ends where it repeats.
            if plan.width - x - width < plan.widths.lowerBound { width = plan.width - x }
            // Bent down a little, so the tall ones stand out.
            let rise = pow(generator.nextUnit(), 1.3)
            let height = plan.heights.lowerBound + Int(rise * Double(plan.heights.upperBound - plan.heights.lowerBound))
            let roof = SkylineBuilding.Roof.allCases[generator.next(in: 0..<SkylineBuilding.Roof.allCases.count)]
            var windows: [SIMD2<Int>] = []
            for top in stride(from: 10, to: height - plan.dark, by: 13) {
                for left in stride(from: 7, to: width - 9, by: 11) where generator.nextUnit() < plan.lit {
                    windows.append(SIMD2(left, top))
                }
            }
            buildings.append(SkylineBuilding(x: x, width: width, height: height, roof: roof, windows: windows))
            x += width
        }
        self.buildings = buildings
    }
}

/// The city behind the loading screen, the main menu, and a region with no city on the screen yet:
/// three rows of buildings under a plain sky, the near ones scrolling by faster than the far ones.
@MainActor
final class Skyline {
    /// The rooftops in front are never lower than this, so a line of text fits on them.
    nonisolated static let rooftops = 74
    /// The height the rows are laid out for; they're scaled to the window's.
    nonisolated static let designHeight: Float = 800

    private struct Layer {
        let row: SkylineRow
        let color: Color
        /// Pixels a second, in the rows' own measure.
        let speed: Float
        var offset: Float
    }

    private static let windowSize = SIMD2(4, 6)
    // How many pixels something moves for the rows to go on by a second.
    private static let followed: Float = 80

    private var behind = [
        Layer(
            row: SkylineRow(.init(seed: 77, width: 2090, heights: 132...363, widths: 42...92, lit: 0)),
            color: Palette.skylineFar, speed: 6, offset: 0),
        Layer(
            row: SkylineRow(.init(seed: 1234, width: 2300, heights: 70...250, widths: 48...104, lit: 0.06)),
            color: Palette.skylineNear, speed: 13, offset: 0),
    ]
    private var front = Layer(
        row: SkylineRow(.init(seed: 991, width: 2700, heights: rooftops...136, widths: 70...150, lit: 0.07, dark: 62)),
        color: Palette.skylineRooftops, speed: 36, offset: 0)

    /// How much bigger than it's laid out the skyline is in a window of the given size. A tall,
    /// narrow window doesn't make it taller than it can show.
    nonisolated static func scale(width: Float, height: Float) -> Float { min(height, width * 1.1) / designHeight }

    /// Scrolls the rows on by the time a frame took.
    func update(_ elapsed: Float) {
        // A long frame doesn't make the city jump.
        let elapsed = min(max(0, elapsed.isNaN ? 0 : elapsed), 0.1)
        advance(elapsed)
    }

    /// Scrolls the rows on as something in the city moves `pixels` to the left, so they seem to go
    /// by with it.
    func follow(_ pixels: Float) {
        let scale = Self.scale(width: Float(GetScreenWidth()), height: Float(GetScreenHeight()))
        guard scale > 0 else { return }
        advance(pixels / scale / Self.followed)
    }

    private func advance(_ seconds: Float) {
        for index in behind.indices { Self.scroll(&behind[index], seconds) }
        Self.scroll(&front, seconds)
    }

    private static func scroll(_ layer: inout Layer, _ elapsed: Float) {
        layer.offset = (layer.offset + layer.speed * elapsed).truncatingRemainder(dividingBy: Float(layer.row.width))
    }

    /// Draws the sky and the rows at the back, for what stands in the city to be drawn over.
    func drawBehind() {
        ClearBackground(Palette.splash)
        for layer in behind { draw(layer) }
    }

    /// Draws the rooftops in front.
    func drawInFront() { draw(front) }

    private func draw(_ layer: Layer) {
        let (screenWidth, screenHeight) = (GetScreenWidth(), GetScreenHeight())
        let scale = Self.scale(width: Float(screenWidth), height: Float(screenHeight))
        let width = Float(layer.row.width) * scale
        guard width >= 1 else { return }
        // Whole pixels, so a row moves as one rather than each building on its own.
        var left = -(layer.offset * scale).rounded()
        while left < Float(screenWidth) {
            for building in layer.row.buildings {
                let x = left + (Float(building.x) * scale).rounded()
                guard x < Float(screenWidth) else { break }
                let right = left + (Float(building.x + building.width) * scale).rounded()
                guard right > -20 * scale else { continue }
                Self.draw(building, from: x, to: right, ground: Float(screenHeight), scale: scale, color: layer.color)
            }
            left += width.rounded()
        }
    }

    /// Draws one building standing on `ground`.
    static func draw(_ building: SkylineBuilding, from left: Float, to right: Float, ground: Float, scale: Float, color: Color) {
        let top = ground - (Float(building.height) * scale).rounded()
        let (width, middle) = (right - left, (left + right) / 2)
        func box(_ x: Float, _ above: Float, _ width: Float, _ height: Float) {
            DrawRectangleRec(Rectangle(x: x, y: top - above * scale, width: width, height: height * scale), color)
        }
        func gable(_ from: Float, _ to: Float, base: Float, peak: Float) {
            DrawTriangle(
                Vector2(x: middle, y: top - peak * scale), Vector2(x: from, y: top - base * scale), Vector2(x: to, y: top - base * scale), color)
        }
        DrawRectangleRec(Rectangle(x: left, y: top, width: width, height: ground - top), color)
        switch building.roof {
        case .flat:
            break
        case .stepped:
            box(left + width * 0.18, 14, width * 0.64, 15)
            box(left + width * 0.34, 24, width * 0.32, 11)
        case .mast:
            box(middle - 1.5 * scale, 30, 3 * scale, 31)
            box(left + width * 0.3, 8, width * 0.4, 9)
        case .pitched:
            gable(left + width * 0.1, right - width * 0.1, base: -1, peak: 20)
        case .waterTower:
            box(middle - 8 * scale, 8, 2 * scale, 9)
            box(middle + 6 * scale, 8, 2 * scale, 9)
            box(middle - 10 * scale, 21, 20 * scale, 14)
            gable(middle - 12 * scale, middle + 12 * scale, base: 20, peak: 29)
        case .shed:
            box(left + width * 0.12, 9, width * 0.3, 10)
        }
        for window in building.windows {
            DrawRectangleRec(
                Rectangle(
                    x: left + Float(window.x) * scale, y: top + Float(window.y) * scale,
                    width: Float(Self.windowSize.x) * scale, height: Float(Self.windowSize.y) * scale),
                Palette.skylineWindow)
        }
    }
}
