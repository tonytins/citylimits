import Hudini
import Raylib

/// Runs a screen's windows, and brings one that hangs past the screen's edge back onto it as it's
/// opened or the screen changes size. The player can still drag one past the edge.
@MainActor
final class WholeWindows {
    private let windows: WindowManager
    private var screen = Vector2.zero
    private var showing: Set<ObjectIdentifier> = []

    init(_ windows: WindowManager) { self.windows = windows }

    /// Handles the frame's input in the windows. Call once a frame, in place of the manager's own.
    func update() {
        windows.update()
        let size = Vector2(x: Float(GetScreenWidth()), y: Float(GetScreenHeight()))
        let isResized = size.x != screen.x || size.y != screen.y
        screen = size
        let shown = windows.windows.filter { !windows.isMinimized($0) }
        for frame in shown where isResized || !showing.contains(ObjectIdentifier(frame)) { bringBack(frame) }
        showing = Set(shown.map(ObjectIdentifier.init))
    }

    // Hudini has no call to move a window, so this drags it by the corner of its title bar. One
    // too big for the screen keeps its top left on it.
    private func bringBack(_ frame: WindowFrame) {
        guard !frame.isDragging, let bounds = windows.bounds(of: frame) else { return }
        let x = max(0, min(bounds.x, screen.x - bounds.width)), y = max(0, min(bounds.y, screen.y - bounds.height))
        guard x != bounds.x || y != bounds.y, frame.beginDragging(at: Vector2(x: bounds.x, y: bounds.y), within: bounds) else { return }
        frame.drag(to: Vector2(x: x, y: y), isHeld: false, windowSize: Vector2(x: bounds.width, y: bounds.height))
    }
}
