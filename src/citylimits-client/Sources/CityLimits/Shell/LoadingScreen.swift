import Raylib

/// The city's skyline, with phrases scrolling by on the rooftops in front while the game loads, and
/// for a moment at least, unless the player skips it with a key or a click.
@MainActor
final class LoadingScreen {
    /// Time to read a phrase or two, in seconds.
    static let moment: Float = 2.5

    let phrases = LoadingPhrases()
    private let skyline: Skyline
    private let isMoving: Bool
    private let shortest: Float
    private var elapsed: Float = 0
    private var skipped = false

    /// A loading screen over `skyline`, which scrolls if `isMoving`, shown for `shortest` seconds
    /// or more.
    init(skyline: Skyline, isMoving: Bool, shortest: Float) {
        self.skyline = skyline
        self.isMoving = isMoving
        self.shortest = shortest
    }

    /// Whether the player asked to get on with it, with a key or a click.
    static var isSkipped: Bool {
        GetKeyPressed() != nil || [.left, .right, .middle].contains { IsMouseButtonPressed($0) }
    }

    /// Shows until `work`, called once a frame, says it's done, and the moment is over. False if the
    /// window was closed first.
    func run(_ work: () -> Bool) -> Bool {
        var isLoaded = false
        while !WindowShouldClose() {
            Interface.update { update() }
            draw()
            isLoaded = isLoaded || work()
            if isLoaded, skipped || elapsed >= shortest { return true }
        }
        return false
    }

    private func update() {
        let frame = GetFrameTime()
        elapsed += frame
        if isMoving { skyline.update(frame) }
        phrases.update(frame)
        if Self.isSkipped { skipped = true }
    }

    private func draw() {
        BeginDrawing()
        skyline.drawBehind()
        skyline.drawInFront()
        Interface.scale.apply { phrases.draw() }
        EndDrawing()
    }
}
