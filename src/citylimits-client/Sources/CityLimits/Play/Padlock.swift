import Raylib

/// The mark of what a city hasn't unlocked, so it isn't left to its picture being greyed.
@MainActor
enum Padlock {
    private static let box = Vector2(x: 18, y: 20)

    /// Draws one on a pale ground in the bottom-right corner of a picture.
    static func draw(onCornerOf picture: Rectangle) {
        let place = Rectangle(x: picture.x + picture.width - box.x + 3, y: picture.y + picture.height - box.y + 3, width: box.x, height: box.y)
        let theme = Interface.theme
        theme.fillRectangle(place, theme.inputBackground)
        theme.outlineRectangle(place, theme.border)
        let middle = Vector2(x: place.x + box.x / 2, y: place.y + 8)
        DrawRing(middle, 2.5, 4.5, 180, 360, 24, theme.text)
        DrawRectangleRec(Rectangle(x: middle.x - 6, y: middle.y, width: 12, height: 8), theme.text)
    }
}
