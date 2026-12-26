import CityLimitsCore
import Hudini
import Raylib

extension RegionLand.Size {
    /// Draws lines between the quarters of land drawn over `bounds`.
    @MainActor
    func drawLines(over bounds: Rectangle, thickness: Float = 2) {
        let line = Fade(Interface.theme.inputBackground, 0.7)
        for index in 1..<across {
            let part = Float(index) / Float(across)
            DrawRectangleRec(Rectangle(x: bounds.x + bounds.width * part - thickness / 2, y: bounds.y, width: thickness, height: bounds.height), line)
            DrawRectangleRec(Rectangle(x: bounds.x, y: bounds.y + bounds.height * part - thickness / 2, width: bounds.width, height: thickness), line)
        }
    }
}
