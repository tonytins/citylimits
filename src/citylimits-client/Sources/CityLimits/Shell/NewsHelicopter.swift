import Foundation
import Raylib

/// FNN's helicopter on the main menu: it comes in from above on the right, crosses in front of the
/// tower, and climbs away into the sky, then does it again after a while.
struct NewsHelicopter {
    /// Where the helicopter is, and how it looks, at one moment of a flight.
    struct Pose {
        /// The middle of its body.
        let position: Vector2
        /// The width of its drawing in pixels.
        let width: Float
        /// In degrees: its nose is down below zero, and up above it.
        let tilt: Float
        let opacity: Float
    }

    /// How long a flight takes, the wait before the first, and the wait between one and the next, in seconds.
    static let flight: Float = 10
    static let firstWait: Float = 4
    static let wait: Float = 20

    // The drawing's own measure, that of docs/design/fnn-helicopter.svg: its size, where the body's
    // middle is in it, and the rotors, from that middle.
    private static let drawing = Vector2(x: 440, y: 220)
    private static let middle = Vector2(x: 170, y: 130)
    private static let rotor = (hub: Vector2(x: 10, y: -98), radius: Float(150), flatness: Float(0.16), width: Float(5), color: Color(r: 211, g: 215, b: 207, a: 255))
    private static let tailRotor = (hub: Vector2(x: 219, y: -72), radius: Float(26), flatness: Float(1), width: Float(5), color: Color(r: 136, g: 138, b: 133, a: 255))
    // Degrees a second.
    private static let spin = (rotor: Float(1130), tail: Float(1370))
    /// How wide it is in front of the tower, where it's nearest, in the skyline's measure.
    private static let widest: Float = 274

    // Seconds since the flight began, or until it does, below zero.
    private var clock = -firstWait

    /// How far through its flight it is, from 0 to 1, or nil between flights.
    var progress: Float? { clock < 0 ? nil : clock / Self.flight }

    /// Flies on by the time a frame took.
    mutating func update(_ elapsed: Float) {
        // A long frame doesn't make it jump.
        clock += min(max(0, elapsed.isNaN ? 0 : elapsed), 0.1)
        if clock > Self.flight { clock = -Self.wait }
    }

    /// Where it is `progress` of the way through a flight, over a menu whose title is `titleWidth` wide.
    /// It ends between the title and the tower, so it never crosses the menu's text.
    static func pose(at progress: Float, over layout: MainMenuLayout, titleWidth: Float) -> Pose {
        let scale = Skyline.scale(width: layout.width, height: layout.height)
        // Only the tower's place is needed, and its middle is the same however wide it is.
        let tower = layout.tower(shape: 0)
        let near = Vector2(x: tower.x, y: tower.y + tower.height * 0.38)
        let isComing = progress < 0.5
        let part = isComing ? progress * 2 : progress * 2 - 1
        let widest = widest * scale

        let position: Vector2
        let width: Float
        if isComing {
            let start = Vector2(x: layout.width + widest * 0.8, y: -widest * 0.4)
            position = curve(from: start, SIMD2(0.72, 0.59), SIMD2(0.38, 0.03), to: near, corner: start, origin: near, part)
            width = widest * (0.62 + 0.38 * smooth(0, 1, part))
        } else {
            let towerEdge = tower.x - tower.height * 0.2
            let end = Vector2(x: (layout.left + titleWidth + towerEdge) / 2, y: layout.height * 0.11)
            position = curve(from: near, SIMD2(0.49, -0.04), SIMD2(0.85, 0.36), to: end, corner: end, origin: near, part)
            width = widest * (1 - 0.95 * pow(part, 1.15))
        }
        let tilt = -13 * (1 - smooth(0.32, 0.57, progress)) + 13 * smooth(0.52, 0.85, progress)
        return Pose(position: position, width: width, tilt: tilt, opacity: 1 - smooth(0.95, 1, progress))
    }

    // A cubic curve whose two handles are given as shares of the way from `origin` to `corner`.
    private static func curve(
        from start: Vector2, _ first: SIMD2<Float>, _ second: SIMD2<Float>, to end: Vector2, corner: Vector2, origin: Vector2, _ part: Float
    ) -> Vector2 {
        let reach = SIMD2(corner.x - origin.x, corner.y - origin.y)
        let base = SIMD2(origin.x, origin.y)
        let (a, d) = (SIMD2(start.x, start.y), SIMD2(end.x, end.y))
        let (b, c) = (base + reach * first, base + reach * second)
        let rest = 1 - part
        let point = a * (rest * rest * rest) + b * (3 * rest * rest * part) + c * (3 * rest * part * part) + d * (part * part * part)
        return Vector2(x: point.x, y: point.y)
    }

    // From 0 at `low` to 1 at `high`, easing in and out.
    private static func smooth(_ low: Float, _ high: Float, _ value: Float) -> Float {
        let part = min(max((value - low) / (high - low), 0), 1)
        return part * part * (3 - 2 * part)
    }

    /// Draws it with its `texture`, if it's flying.
    @MainActor
    func draw(_ texture: Texture2D, over layout: MainMenuLayout, titleWidth: Float) {
        guard let progress else { return }
        let pose = Self.pose(at: progress, over: layout, titleWidth: titleWidth)
        let scale = pose.width / Self.drawing.x
        DrawTexturePro(
            texture, Rectangle(x: 0, y: 0, width: Float(texture.width), height: Float(texture.height)),
            Rectangle(x: pose.position.x, y: pose.position.y, width: pose.width, height: Self.drawing.y * scale),
            Vector2(x: Self.middle.x * scale, y: Self.middle.y * scale), pose.tilt, Fade(.white, pose.opacity))

        let (sine, cosine) = (sin(pose.tilt * .pi / 180), cos(pose.tilt * .pi / 180))
        func onScreen(_ x: Float, _ y: Float) -> Vector2 {
            Vector2(x: pose.position.x + (x * cosine - y * sine) * scale, y: pose.position.y + (x * sine + y * cosine) * scale)
        }
        for (rotor, spin) in [(Self.rotor, Self.spin.rotor), (Self.tailRotor, Self.spin.tail)] {
            let turn = (clock * spin).truncatingRemainder(dividingBy: 360) * .pi / 180
            let (x, y) = (cos(turn) * rotor.radius, sin(turn) * rotor.radius * rotor.flatness)
            DrawLineEx(
                onScreen(rotor.hub.x - x, rotor.hub.y - y), onScreen(rotor.hub.x + x, rotor.hub.y + y), rotor.width * scale, Fade(rotor.color, pose.opacity))
        }
    }
}
