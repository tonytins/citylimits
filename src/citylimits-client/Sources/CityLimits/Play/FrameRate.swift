import CityLimitsText
import Raylib

/// The frame rate at the top right, for working on the game. A release build shows it only once the
/// console asks for it.
@MainActor
enum FrameRate {
    #if DEBUG
        static var isShown = true
    #else
        static var isShown = false
    #endif

    /// Call last before `EndDrawing`, so nothing covers it.
    static func draw() {
        guard isShown else { return }
        let text = gameText.string(StatusText.frameRate, GetFPS())
        let size = 14
        let x = Int(Interface.screen.x) - 10 - Interface.theme.textWidth(of: text, size: size)
        Interface.theme.drawText(text, x: x, y: 8, size: size, color: Palette.frameRate)
    }
}
