import CityLimitsCore
import CityLimitsText
import Raylib

/// The city's skyline, with phrases scrolling by on the rooftops in front, for a moment or until
/// any key or click.
@MainActor
final class LoadingScreen {
    private static let seconds: Float = 2.5

    private let skyline: Skyline
    private let isMoving: Bool
    private let phrases = NewsTicker(fontSize: 20)
    private var next = 0
    private var elapsed: Float = 0
    private var skipped = false

    /// A loading screen over `skyline`, which scrolls if `isMoving`.
    init(skyline: Skyline, isMoving: Bool) {
        self.skyline = skyline
        self.isMoving = isMoving
        let lines = gameText.lines(HeadlineText.loading)
        phrases.filler = { [unowned self] in
            guard !lines.isEmpty else { return nil }
            defer { next += 1 }
            return NewsItem(lines[next % lines.count], kind: .headline)
        }
    }

    var isDone: Bool { skipped || elapsed >= Self.seconds }

    func update() {
        let frame = GetFrameTime()
        elapsed += frame
        if isMoving { skyline.update(frame) }
        // The first phrase starts a third of the way across, so there's something to read at once.
        phrases.update(frame, width: Float(GetScreenWidth()), startShare: 1.0 / 3)
        if GetKeyPressed() != nil || IsMouseButtonPressed(.left) || IsMouseButtonPressed(.right) || IsMouseButtonPressed(.middle) {
            skipped = true
        }
    }

    func draw() {
        BeginDrawing()
        skyline.drawBehind()
        skyline.drawInFront()
        let (width, height) = (Float(GetScreenWidth()), Float(GetScreenHeight()))
        // In the middle of the lowest rooftop, which is clear of windows.
        let strip = Float(Skyline.rooftops) * Skyline.scale(width: width, height: height)
        phrases.draw(in: Rectangle(x: 0, y: height - strip, width: width, height: strip))
        EndDrawing()
    }
}
