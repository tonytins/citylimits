import CityLimitsCore
import CityLimitsText
import Raylib

/// The phrases that scroll along the nearest rooftops while the game loads. One of them tows the
/// main menu in, and the few behind it go on their way once it's there.
@MainActor
final class LoadingPhrases {
    // How many follow the one that tows.
    private static let followers = 2

    private let strip = ScrollingStrip(fontSize: 20)
    private let lines = gameText.lines(LoadingText.loading)
    private var next = 0
    private var last: Int?

    /// Whether the last of them has gone by.
    var isEmpty: Bool { strip.isEmpty }

    /// Scrolls them on by the time a frame took.
    func update(_ elapsed: Float) {
        move(by: ScrollingStrip.distance(in: elapsed, width: Interface.screen.x))
    }

    /// Moves them all `distance` to the left.
    func move(by distance: Float) {
        strip.move(by: distance, width: Interface.screen.x)
        // The first starts a third of the way across, so there's something to read at once.
        strip.fill(startShare: 1.0 / 3) { nextPhrase() }
    }

    // Goes round them until the tow, and then gives only those that follow it.
    private func nextPhrase() -> NewsItem? {
        guard !lines.isEmpty, last.map({ next < $0 }) ?? true else { return nil }
        defer { next += 1 }
        return NewsItem(lines[next % lines.count], kind: .headline)
    }

    /// Puts the phrase that tows behind those showing, off the screen, and gives what it has to
    /// bring in.
    func startTow() -> Tow {
        last = next + Self.followers
        let end = strip.add(NewsItem(gameText.string(LoadingText.tow), kind: .headline))
        return Tow(distance: end + 24)
    }

    func draw() {
        let (width, height) = (Interface.screen.x, Interface.screen.y)
        // In the middle of the lowest rooftop, which is clear of windows.
        let roofs = Float(Skyline.rooftops) * Skyline.scale(width: Float(GetScreenWidth()), height: Float(GetScreenHeight())) / Interface.scale.factor
        strip.draw(in: Rectangle(x: 0, y: height - roofs, width: width, height: roofs))
    }
}

/// How the main menu comes in behind a phrase: at the phrases' own pace at first, then picking up
/// speed, and easing to a stop in its place.
struct Tow {
    static let seconds: Float = 2.5

    private let distance: Float
    private var elapsed: Float = 0

    /// A tow over `distance` pixels.
    init(distance: Float) { self.distance = max(distance, 1) }

    var isDone: Bool { elapsed >= Self.seconds }

    /// How far to the right of its place the menu still is, in pixels.
    var offset: Float {
        guard !isDone else { return 0 }
        let t = elapsed / Self.seconds
        // Steep enough at the start to match the phrases, but never so steep that it overshoots.
        let start = min(ScrollingStrip.speed * Self.seconds / distance, 3)
        let share = start * (t - 2 * t * t + t * t * t) + 3 * t * t - 2 * t * t * t
        return distance * (1 - share)
    }

    /// Goes on by the time a frame took, and gives how far that moved it.
    mutating func advance(_ seconds: Float) -> Float {
        let before = offset
        // A long frame doesn't make it jump.
        elapsed += min(max(0, seconds.isNaN ? 0 : seconds), 0.1)
        return before - offset
    }

    /// Ends it there and then, and gives how far that moved it.
    mutating func finish() -> Float {
        let before = offset
        elapsed = Self.seconds
        return before
    }
}
