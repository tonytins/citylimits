import Hudini
import Raylib

/// Windows with the main menu's skyline behind them, while a region has no city on the screen.
@MainActor
final class SplashWindows {
    let manager = WindowManager()
    private let skyline: Skyline
    private let isMoving: Bool
    private lazy var wholeWindows = WholeWindows(manager)
    private var drawers: [ObjectIdentifier: (Rectangle) -> Void] = [:]

    /// Windows over `skyline`, which scrolls on from where the menu left it if `isMoving`.
    init(skyline: Skyline, isMoving: Bool) { (self.skyline, self.isMoving) = (skyline, isMoving) }

    /// Says how to draw a window the frame alone can't, as with a map in a region.
    func add(_ frame: WindowFrame, draw: @escaping (Rectangle) -> Void) { drawers[ObjectIdentifier(frame)] = draw }

    /// Closes a window and forgets how it's drawn. Call before letting go of one that was added.
    func remove(_ frame: WindowFrame) {
        manager.close(frame)
        drawers[ObjectIdentifier(frame)] = nil
    }

    /// Scrolls the skyline, and handles the frame's input in the windows.
    func update() {
        if isMoving { skyline.update(GetFrameTime()) }
        wholeWindows.update()
    }

    /// Draws the windows over the skyline.
    func draw() {
        BeginDrawing()
        skyline.drawBehind()
        skyline.drawInFront()
        Interface.scale.apply { drawWindows() }
        EndDrawing()
    }

    private func drawWindows() {
        let showing = manager.windows.filter { !manager.isMinimized($0) }
        for (place, frame) in showing.enumerated() {
            guard let bounds = manager.bounds(of: frame) else { continue }
            // Behind them all, and behind one that has to be answered first.
            if place == 0 || (frame === showing.last && manager.hasModal) {
                Interface.dim()
            }
            if let drawer = drawers[ObjectIdentifier(frame)] { drawer(bounds) } else { frame.draw(in: bounds) }
        }
        manager.drawTooltip()
        FrameRate.draw()
    }
}
