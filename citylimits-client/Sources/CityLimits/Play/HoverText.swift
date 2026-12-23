import Hudini
import Raylib

/// What's under the pointer, in black on yellow, in a line or two: a tile's readout beside the
/// pointer, or what a control is, over the control. It keeps to the screen either way.
@MainActor
enum HoverText {
    /// Where a box goes. It needs no window, so it can be tested without one.
    struct Placing {
        let screenWidth: Float

        /// Below and right of the pointer, or on its other side when an edge is near.
        func beside(_ pointer: Vector2, size: Vector2, bottom: Float) -> Vector2 {
            var place = Vector2(x: pointer.x + 16, y: pointer.y + 16)
            if place.x + size.x > screenWidth { place.x = pointer.x - 8 - size.x }
            if place.y + size.y > bottom { place.y = pointer.y - 8 - size.y }
            return Vector2(x: place.x.rounded(), y: place.y.rounded())
        }

        /// In the middle over a control, whose window or strip has its top at `top`.
        func over(_ control: Rectangle, size: Vector2, top: Float) -> Vector2 {
            let x = min(max(control.x + (control.width - size.x) / 2, margin), screenWidth - size.x - margin)
            return Vector2(x: x.rounded(), y: (top - lift - size.y).rounded())
        }

        private let margin: Float = 8
        private let lift: Float = 4
    }

    private static let fontSize = 14
    private static let padding = Vector2(x: 6, y: 3)
    private static let line = 18

    private static var placing: Placing { Placing(screenWidth: Float(GetScreenWidth())) }

    /// Draws lines beside the pointer, above `bottom`.
    static func draw(_ lines: [String], beside pointer: Vector2, bottom: Float) {
        draw(lines) { placing.beside(pointer, size: $0, bottom: bottom) }
    }

    /// Draws what a control is, over it.
    static func draw(_ lines: [String], over control: Rectangle, top: Float) {
        draw(lines) { placing.over(control, size: $0, top: top) }
    }

    private static func draw(_ lines: [String], at place: (_ size: Vector2) -> Vector2) {
        let lines = lines.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }
        let theme = Interface.theme
        let width = lines.map { theme.textWidth(of: $0, size: fontSize) }.max() ?? 0
        let size = Vector2(x: Float(width) + padding.x * 2, y: Float(lines.count * line) + padding.y * 2)
        let corner = place(size)
        DrawRectangleV(corner, size, Palette.hintBackground)
        for (index, text) in lines.enumerated() {
            let y = Int(corner.y + padding.y) + index * line + (line - fontSize) / 2
            theme.drawText(text, x: Int(corner.x + padding.x), y: y, size: fontSize, color: Palette.hintText)
        }
    }
}
