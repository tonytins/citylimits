import CityLimitsText
import Raylib

/// The frame rate at the top right, for working on the game. A release build leaves it out.
@MainActor
enum FrameRate {
    /// Call last before `EndDrawing`, so nothing covers it. `top` is the bottom of what's along the
    /// screen's top, if anything.
    static func draw(below top: Float = 0) {
        #if DEBUG
            let text = gameText.string(StatusText.frameRate, GetFPS())
            let size = 14
            let x = GetScreenWidth() - 10 - Interface.theme.textWidth(of: text, size: size)
            Interface.theme.drawText(text, x: x, y: Int(top) + 8, size: size, color: Palette.frameRate)
        #endif
    }
}
