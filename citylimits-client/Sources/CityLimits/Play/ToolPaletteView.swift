import CityLimitsCore
import CityLimitsText
import Raylib

/// The tool palette in the top-left corner: Micropolis' icons in its rows, with a row for the zone
/// types after the zones, or Inspect alone for a city that can't be built in, and the name and price of the tool under the pointer, or the one held,
/// above them.
@MainActor
final class ToolPaletteView {
    private static let fontSize = 14
    private static let lineHeight: Float = 18
    private static let padding: Float = 8
    private static let gap: Float = 2
    private static let top: Float = 8
    private static let missingIconSize: Float = 34

    private static let badgeSize: Float = 12
    private static let badgeFontSize = 10

    private let assets: GameAssets
    private let zoneTypeArt: ZoneTypeArt?
    private let definitions: CityDefinitions
    private let rows: [[PaletteTool]]
    private(set) var bounds = Rectangle()
    private var buttons: [(tool: PaletteTool, bounds: Rectangle)] = []
    /// The tool held, or nil for none.
    private(set) var selected: PaletteTool?

    init(assets: GameAssets, zoneTypeArt: ZoneTypeArt? = nil, definitions: CityDefinitions, canBuild: Bool = true) {
        self.assets = assets
        self.zoneTypeArt = zoneTypeArt
        self.definitions = definitions
        rows = canBuild ? PaletteTool.rows(definitions) : [[PaletteTool(.inspect)]]
        layOut()
    }

    // A zone type's own icon, or its core zone's, which the type marks with a letter.
    private func icon(_ tool: PaletteTool, selected: Bool) -> (texture: Texture2D, own: Bool)? {
        if let id = tool.zoneType?.id, let own = zoneTypeArt?.icon(id, selected: selected) { return (own, true) }
        return assets.icon(tool.tool, selected: selected).map { ($0, false) }
    }

    private func iconSize(_ tool: PaletteTool) -> (width: Float, height: Float) {
        guard let icon = icon(tool, selected: false)?.texture else { return (Self.missingIconSize, Self.missingIconSize) }
        return (Float(icon.width), Float(icon.height))
    }

    private func rowWidth(_ row: [PaletteTool]) -> Float {
        row.reduce(-Self.gap) { $0 + iconSize($1).width + Self.gap }
    }

    // The panel is as wide as its widest row of buttons, or its widest header.
    private func layOut() {
        var widest = Float(Interface.theme.textWidth(of: gameText.string(ToolText.pickOne), size: Self.fontSize))
        for row in rows {
            widest = max(widest, rowWidth(row))
            for tool in row {
                widest = max(widest, Float(Interface.theme.textWidth(of: tool.name, size: Self.fontSize)), Float(Interface.theme.textWidth(of: tool.price(definitions), size: Self.fontSize)))
            }
        }
        var y = Self.top + Self.padding + 2 * Self.lineHeight + Self.padding
        for row in rows {
            var x = Self.padding * 2 + (widest - rowWidth(row)) / 2
            var height: Float = 0
            for tool in row {
                let size = iconSize(tool)
                buttons.append((tool, Rectangle(x: x, y: y, width: size.width, height: size.height)))
                x += size.width + Self.gap
                height = max(height, size.height)
            }
            y += height + Self.gap
        }
        bounds = Rectangle(x: Self.padding, y: Self.top, width: widest + Self.padding * 2, height: y - Self.top + Self.padding - Self.gap)
    }

    func contains(_ point: Vector2) -> Bool { CheckCollisionPointRec(point, bounds) }

    func tool(at point: Vector2) -> PaletteTool? {
        buttons.first { CheckCollisionPointRec(point, $0.bounds) }?.tool
    }

    /// Picks a tool, or puts it down when it's already held.
    func toggle(_ tool: PaletteTool) {
        selected = selected == tool ? nil : tool
    }

    func draw(pointer: Vector2) {
        Interface.theme.fillRectangle(bounds, Interface.theme.panel)
        Interface.theme.outlineRectangle(bounds, Interface.theme.border)
        let (headerX, headerY) = (Int(bounds.x + Self.padding), Int(bounds.y + Self.padding))
        if let shown = tool(at: pointer) ?? selected {
            Interface.theme.drawText(shown.name, x: headerX, y: headerY, size: Self.fontSize, color: Interface.theme.text)
            Interface.theme.drawText(shown.price(definitions), x: headerX, y: headerY + Int(Self.lineHeight), size: Self.fontSize, color: Interface.theme.secondaryText)
        } else {
            Interface.theme.drawText(gameText.string(ToolText.noTool), x: headerX, y: headerY, size: Self.fontSize, color: Interface.theme.text)
            Interface.theme.drawText(gameText.string(ToolText.pickOne), x: headerX, y: headerY + Int(Self.lineHeight), size: Self.fontSize, color: Interface.theme.secondaryText)
        }
        for (tool, button) in buttons {
            // The held tool shows its highlighted icon, as Micropolis' pressed button does.
            let isSelected = tool == selected
            if let (icon, own) = icon(tool, selected: isSelected) {
                DrawTexture(icon, Int(button.x), Int(button.y), .white)
                if !own, let badge = tool.badge { drawBadge(badge, on: button) }
            } else {
                // A missing icon keeps the tool's label, so the button still says what it is.
                DrawRectangleLinesEx(button, 1, Interface.theme.secondaryText)
                Interface.theme.drawText(tool.shortName, x: Int(button.x) + 3, y: Int(button.y) + 3, size: 10, color: Interface.theme.secondaryText)
                if isSelected { DrawRectangleLinesEx(button, 2, Interface.theme.accent) }
            }
        }
    }

    // A zone type's letter in the bottom-right corner of its core zone's icon, so the two differ.
    private func drawBadge(_ letter: String, on button: Rectangle) {
        let box = Rectangle(
            x: button.x + button.width - Self.badgeSize - 2, y: button.y + button.height - Self.badgeSize - 2,
            width: Self.badgeSize, height: Self.badgeSize)
        DrawRectangleRec(box, Palette.hintBackground)
        DrawRectangleLinesEx(box, 1, Palette.hintText)
        let textX = Int(box.x) + (Int(Self.badgeSize) - Interface.theme.textWidth(of: letter, size: Self.badgeFontSize)) / 2 + 1
        Interface.theme.drawText(letter, x: textX, y: Int(box.y) + 1, size: Self.badgeFontSize, color: Palette.hintText)
    }
}

/// A hint beside the pointer, in black on yellow, of one line or two. It stays on the screen,
/// moving left or up from the pointer when an edge is near.
@MainActor
enum PointerHint {
    private static let fontSize = 14
    private static let padding = 6
    private static let line = 18
    private static let margin = 3

    static func draw(at pointer: Vector2, _ text: String, _ second: String? = nil, bottom: Int) {
        guard !text.isEmpty else { return }
        let lines: Int = second == nil ? 1 : 2
        let textWidth = max(Interface.theme.textWidth(of: text, size: fontSize), second.map { Interface.theme.textWidth(of: $0, size: fontSize) } ?? 0)
        let (width, height) = (textWidth + padding * 2, lines * line + margin * 2)
        var (x, y) = (Int(pointer.x) + 16, Int(pointer.y) + 16)
        if x + width > GetScreenWidth() { x = Int(pointer.x) - 8 - width }
        if y + height > bottom { y = Int(pointer.y) - 8 - height }
        DrawRectangle(x, y, width, height, Palette.hintBackground)
        let textY = y + margin + (line - fontSize) / 2
        Interface.theme.drawText(text, x: x + padding, y: textY, size: fontSize, color: Palette.hintText)
        if let second { Interface.theme.drawText(second, x: x + padding, y: textY + line, size: fontSize, color: Palette.hintText) }
    }
}
