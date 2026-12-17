import Hudini
import Raylib

/// Windows with only the menu's colour behind them, while a region has no city on the screen.
@MainActor
final class SplashWindows {
    let manager = WindowManager()
    private lazy var wholeWindows = WholeWindows(manager)
    private var drawers: [ObjectIdentifier: (Rectangle) -> Void] = [:]

    /// Says how to draw a window the frame alone can't, as with a map in a region.
    func add(_ frame: WindowFrame, draw: @escaping (Rectangle) -> Void) { drawers[ObjectIdentifier(frame)] = draw }

    /// Handles the frame's input in the windows.
    func update() { wholeWindows.update() }

    /// Draws the windows, over the splash colour or whatever `behind` draws, with
    /// a bar `barHeight` tall along the top if it has one.
    func draw(barHeight: Float = 0, behind: (() -> Void)? = nil) {
        BeginDrawing()
        ClearBackground(Palette.splash)
        behind?()
        let showing = manager.windows.filter { !manager.isMinimized($0) }
        for (place, frame) in showing.enumerated() {
            guard let bounds = manager.bounds(of: frame) else { continue }
            // Behind them all where there's nothing to see, and behind one that has to be answered first.
            if (place == 0 && behind == nil) || (frame === showing.last && manager.hasModal) {
                DrawRectangle(0, 0, GetScreenWidth(), GetScreenHeight(), Interface.theme.overlay)
            }
            if let drawer = drawers[ObjectIdentifier(frame)] { drawer(bounds) } else { frame.draw(in: bounds) }
        }
        manager.drawTooltip()
        FrameRate.draw(below: barHeight)
        EndDrawing()
    }
}
