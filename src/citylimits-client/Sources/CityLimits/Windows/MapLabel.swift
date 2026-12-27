import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// What a city on a map of several says of itself, over the place it's at.
@MainActor
enum MapLabel {
    typealias Line = (text: String, size: Int, color: Color)

    static let nameSize = 14
    static let lineSize = 12

    /// A region's city: its name, who its mayor is, and its people, as far as they're known, which are only a number
    /// where it's narrow.
    static func lines(name: String, mayor: String?, people: Int?, width: Float, isNarrow: Bool = false) -> [Line] {
        let theme = Interface.theme
        var lines: [Line] = [(name, nameSize, theme.text)]
        if let mayor { lines.append((Interface.shortened(mayor, size: lineSize, to: width), lineSize, theme.text)) }
        if let people { lines.append((isNarrow ? Figures.count(people) : gameText.string(NeighbourText.people, Figures.count(people)), lineSize, theme.secondaryText)) }
        return lines
    }

    /// Draws one in the middle of its place, or at the top, so what's built shows under it. One
    /// whose mayor is in the region has a border, and one with a deal for power has a bolt before its name.
    static func draw(_ lines: [Line], in place: Rectangle, isAtTop: Bool, isHere: Bool = false, hasBolt: Bool = false) {
        let theme = Interface.theme
        // The name is in bold, over the rest.
        func font(_ size: Int) -> InterfaceTheme { size == nameSize ? Interface.boldTheme : theme }
        let width = Float(lines.map { font($0.size).textWidth(of: $0.text, size: $0.size) }.max() ?? 0) + 16 + (hasBolt ? boltRoom : 0)
        let height = Float(lines.reduce(0) { $0 + $1.size + 3 }) + 7
        let top = isAtTop ? place.y + 6 : place.y + (place.height - height) / 2
        let label = Rectangle(x: (place.x + (place.width - width) / 2).rounded(), y: top.rounded(), width: width, height: height)
        if isHere {
            theme.fillRectangle(Rectangle(x: label.x - 3, y: label.y - 3, width: label.width + 6, height: label.height + 6), Palette.here)
        }
        theme.fillRectangle(label, theme.inputBackground)
        if hasBolt { drawBolt(Vector2(x: label.x + 12, y: label.y + label.height / 2)) }
        let middle = label.x + (label.width + (hasBolt ? boltRoom : 0)) / 2
        var y = Int(label.y) + 5
        for (text, size, color) in lines {
            font(size).drawText(text, x: Int(middle - Float(font(size).textWidth(of: text, size: size)) / 2), y: y, size: size, color: color)
            y += size + 3
        }
    }

    private static let boltRoom: Float = 12

    private static func drawBolt(_ middle: Vector2) {
        func at(_ x: Float, _ y: Float) -> Vector2 { Vector2(x: middle.x + x, y: middle.y + y) }
        DrawTriangle(at(1.5, -8), at(-4.5, 1.5), at(1.5, 1.5), Interface.theme.accent)
        DrawTriangle(at(-1.5, 8), at(4.5, -1.5), at(-1.5, -1.5), Interface.theme.accent)
    }

    /// Outlines a place that's chosen, or that the pointer is over.
    static func outline(_ place: Rectangle, isChosen: Bool, isHovered: Bool) {
        if isChosen {
            DrawRectangleLinesEx(place, 3, Palette.hover)
        } else if isHovered {
            DrawRectangleLinesEx(place, 2, Interface.theme.inputBackground)
        }
    }

    /// The ring around the place with the keyboard, inside a chosen one's outline. Hudini's own is under the map.
    static func drawKeyboardRing(in place: Rectangle) {
        func inset(_ by: Float) -> Rectangle { Rectangle(x: place.x + by, y: place.y + by, width: place.width - by * 2, height: place.height - by * 2) }
        DrawRectangleLinesEx(inset(3), 5, Interface.theme.inputBackground)
        DrawRectangleLinesEx(inset(4), 3, Interface.theme.accent)
    }
}

extension TileMap {
    /// Puts what stands in a city on a map of more than one, with its corner at a tile.
    func lay(_ sight: CitySight, atX left: Int, y top: Int) {
        for y in 0..<Self.defaultHeight {
            for x in 0..<Self.defaultWidth where contains(left + x, top + y) { setState(left + x, top + y, sight.picture[x, y]) }
        }
    }
}
