import CityLimitsCore
import Hudini
import Raylib

extension RegionLand.Quarter {
    /// Where the quarter is, in land drawn over `bounds`.
    @MainActor
    func place(in bounds: Rectangle) -> Rectangle {
        let (width, height) = (bounds.width / Float(RegionLand.across), bounds.height / Float(RegionLand.across))
        return Rectangle(x: bounds.x + Float(column) * width, y: bounds.y + Float(row) * height, width: width, height: height)
    }

    /// Draws lines between the quarters of land drawn over `bounds`.
    @MainActor
    static func drawLines(over bounds: Rectangle, thickness: Float = 2) {
        let line = Fade(Interface.theme.inputBackground, 0.7)
        DrawRectangleRec(Rectangle(x: bounds.x + (bounds.width - thickness) / 2, y: bounds.y, width: thickness, height: bounds.height), line)
        DrawRectangleRec(Rectangle(x: bounds.x, y: bounds.y + (bounds.height - thickness) / 2, width: bounds.width, height: thickness), line)
    }
}
