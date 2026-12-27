import CityLimitsCore
import Hudini
import Raylib

/// The pictures of what the player can hold, on the tools' rows and the building shelf.
@MainActor
struct ToolPictures {
    private static let missingSize: Float = 34
    private static let badgeSize: Float = 12
    private static let badgeFontSize = 10

    let assets: GameAssets
    let zoneTypeArt: ZoneTypeArt?
    let buildingArt: BuildingArt?

    // A zone type's own icon, or its core zone's, which the type marks with a letter.
    private func icon(_ tool: PaletteTool, selected: Bool) -> (texture: Texture2D, own: Bool)? {
        if let id = tool.zoneType?.id, let own = zoneTypeArt?.icon(id, selected: selected) { return (own, true) }
        return assets.icon(tool.tool, selected: selected).map { ($0, false) }
    }

    /// How big a tool's picture is, drawn whole.
    func size(of tool: PaletteTool) -> Vector2 {
        if let building = tool.building {
            let side = Float(building.standsOn.footprint * ZoneArtLayout.tilePixels)
            return Vector2(x: side, y: side)
        }
        guard let icon = icon(tool, selected: false)?.texture else { return Vector2(x: Self.missingSize, y: Self.missingSize) }
        return Vector2(x: Float(icon.width), y: Float(icon.height))
    }

    /// Where a tool's picture goes in the middle of an area, smaller when the area hasn't room for all of it.
    func place(_ tool: PaletteTool, in area: Rectangle) -> Rectangle {
        let size = size(of: tool), fit = min(1, area.width / size.x, area.height / size.y)
        let width = (size.x * fit).rounded(), height = (size.y * fit).rounded()
        return Rectangle(x: (area.x + (area.width - width) / 2).rounded(), y: (area.y + (area.height - height) / 2).rounded(), width: width, height: height)
    }

    /// Draws a tool's picture. The one held shows its highlighted icon, as Micropolis' pressed button does.
    func draw(_ tool: PaletteTool, in bounds: Rectangle, isHeld: Bool) {
        if let id = tool.building?.id, let buildingArt, buildingArt.draw(id, in: bounds) {
            if buildingArt.drawing(id) == nil { drawBadge(of: tool, on: bounds) }
        } else if let (icon, own) = icon(tool, selected: isHeld) {
            DrawTexturePro(icon, Rectangle(x: 0, y: 0, width: Float(icon.width), height: Float(icon.height)), bounds, .zero, 0, .white)
            if !own { drawBadge(of: tool, on: bounds) }
        } else {
            // A missing icon keeps the tool's label, so the button still says what it is.
            let theme = Interface.theme
            DrawRectangleLinesEx(bounds, isHeld ? 2 : 1, isHeld ? theme.accent : theme.secondaryText)
            theme.drawText(tool.shortName, x: Int(bounds.x) + 3, y: Int(bounds.y) + 3, size: 10, color: theme.secondaryText)
        }
    }

    // A zone type's or building's letter in the bottom-right corner of the picture it borrows, so the two differ.
    private func drawBadge(of tool: PaletteTool, on picture: Rectangle) {
        guard picture.width >= Self.badgeSize * 2, let letter = tool.badge else { return }
        let box = Rectangle(
            x: picture.x + picture.width - Self.badgeSize - 2, y: picture.y + picture.height - Self.badgeSize - 2,
            width: Self.badgeSize, height: Self.badgeSize)
        DrawRectangleRec(box, Palette.hintBackground)
        DrawRectangleLinesEx(box, 1, Palette.hintText)
        let textX = Int(box.x) + (Int(Self.badgeSize) - Interface.theme.textWidth(of: letter, size: Self.badgeFontSize)) / 2 + 1
        Interface.theme.drawText(letter, x: textX, y: Int(box.y) + 1, size: Self.badgeFontSize, color: Palette.hintText)
    }
}
