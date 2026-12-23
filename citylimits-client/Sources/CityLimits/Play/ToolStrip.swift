import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The tools, in a strip on top of the bar (`Interface/tools.uix`): Query and Bulldoze, and a
/// button for each group of the rest, which opens its tools in a row above it. The row stays open
/// until its button is pressed again or Escape closes it. A city that can't be built in has
/// Query alone.
@MainActor
final class ToolStrip {
    /// What a button of the strip is for. Its name is its region's in the document.
    private enum Button: Hashable {
        case tool(Tool)
        case group(ToolGroup)
        /// Opens the Meet window, beside the data views' button.
        case meet
        /// Opens a row with the two after it, beside the Meet window's button.
        case camera
        /// Takes a photo of the city.
        case takePhoto
        /// Opens the photo album.
        case photoAlbum
        /// Opens the Neighbours map, at the strip's left end.
        case neighbours
        /// Opens the host's window, beside the Neighbours map's button.
        case hosting
        /// Opens the data views.
        case data
        /// Opens the settings, at the strip's right end.
        case settings

        var name: String {
            switch self {
            case .tool(let tool): tool == .query ? "query" : "bulldozer"
            case .group(let group): group.rawValue
            case .meet: "meet"
            case .camera: "camera"
            case .takePhoto: "takePhoto"
            case .photoAlbum: "photoAlbum"
            case .neighbours: "neighbours"
            case .hosting: "hosting"
            case .data: "data"
            case .settings: "settings"
            }
        }

        var icon: String {
            switch self {
            case .takePhoto: "camera"
            case .photoAlbum: "album"
            default: name
            }
        }

        var title: String {
            switch self {
            case .tool(let tool): tool.name
            case .group(let group): group.name
            case .meet: gameText.string(AdvisorText.title)
            case .camera: gameText.string(PhotoText.photos)
            case .takePhoto: gameText.string(PhotoText.take)
            case .photoAlbum: gameText.string(PhotoText.album)
            case .neighbours: gameText.string(NeighbourText.title)
            case .hosting: gameText.string(RegionText.mayorsAndInvites)
            case .data: gameText.string(DataText.title)
            case .settings: gameText.string(MenuText.settings)
            }
        }
    }

    private static let fontSize = 14
    private static let lineHeight: Float = 18
    private static let padding: Float = 8
    private static let gap: Float = 2
    // Between the strip and the row over it, or the name of a button.
    private static let lift: Float = 4
    private static let toolsPerLine = 8
    // The most a tool's name widens its row, and the biggest a zone type's icon is drawn.
    private static let titleWidth: Float = 360
    private static let typeIconSize = Vector2(x: 34, y: 50)
    private static let iconSize: Float = 20
    private static let missingIconSize: Float = 34
    private static let heldWidth: Float = 190
    private static let badgeSize: Float = 12
    private static let badgeFontSize = 10

    private let assets: GameAssets
    private let zoneTypeArt: ZoneTypeArt?
    private let definitions: CityDefinitions
    private let canBuild: Bool
    private let buttons: [Button]
    // The buttons at the strip's right end, which aren't tools: from the edge of the screen inwards.
    private var endButtons: [Button] {
        (onSettings == nil ? [] : [.settings]) + [.data] + (onMeet == nil ? [] : [.meet]) + (onCamera == nil ? [] : [.camera])
    }
    // Those at its left end, which are for what's beyond the city: from the edge of the screen inwards.
    private var startButtons: [Button] { [.neighbours] + (onHosting == nil ? [] : [.hosting]) }
    private static let photoButtons: [Button] = [.takePhoto, .photoAlbum]
    private static let endSize: Float = 30
    private static let endStep: Float = 38
    private static let endMargin: Float = 10
    private let view = Interface.view("tools", fallbackSize: Vector2(x: 800, y: 38))

    private typealias Contents = (tools: [PaletteTool], titleWidth: Float)
    private var contents: [ToolGroup: Contents] = [:]

    /// Told when the data views are asked for.
    var onData: (() -> Void)?
    /// Told when the Neighbours map is asked for.
    var onNeighbours: (() -> Void)?
    /// Told when the host's window is asked for. The button is there only when this is set, as only a
    /// host has one.
    var onHosting: (() -> Void)?
    /// Told when the player asks who they can meet. The button is there only when this is set, as
    /// nobody advises on a city that's only visited or edited.
    var onMeet: (() -> Void)?
    /// Told when the player takes a photo. The camera's button is there only when this is set.
    var onCamera: (() -> Void)?
    /// Told when the player asks for the photo album.
    var onAlbum: (() -> Void)?
    /// Told when the player asks for the settings. The button is there only when this is set, as
    /// they don't open in every session.
    var onSettings: (() -> Void)?
    /// Whether the Meet window is on the screen, which lights its button.
    var showsMeet: () -> Bool = { false }
    /// Whether the Neighbours map is on the screen, which lights its button.
    var showsNeighbours: () -> Bool = { false }
    /// Whether the host's window is on the screen, which lights its button.
    var showsHosting: () -> Bool = { false }
    /// Whether the data views are on the screen, which lights their button.
    var showsData: () -> Bool = { false }

    /// The tool held, or nil for none.
    private(set) var selected: PaletteTool?
    /// The group whose tools are in the row, or nil when it's closed.
    private(set) var open: ToolGroup? {
        didSet { if open != nil { isPhotoRowOpen = false } }
    }
    // Whether the camera's row is open, which a group's takes the place of.
    private var isPhotoRowOpen = false
    /// Whether a row is open over the strip.
    var hasRow: Bool { open != nil || isPhotoRowOpen }

    init(assets: GameAssets, zoneTypeArt: ZoneTypeArt? = nil, definitions: CityDefinitions, canBuild: Bool = true) {
        self.assets = assets
        self.zoneTypeArt = zoneTypeArt
        self.definitions = definitions
        self.canBuild = canBuild
        buttons = canBuild ? [.tool(.query), .tool(.bulldozer)] + ToolGroup.allCases.map(Button.group) : [.tool(.query)]
    }

    // MARK: Where things are

    // On top of the bar, whose top is at `bottom`, across the whole screen.
    private func bounds(bottom: Float) -> Rectangle {
        Rectangle(x: 0, y: bottom - view.windowSize.y, width: Float(GetScreenWidth()), height: view.windowSize.y)
    }

    // The tools are in the middle.
    private func origin(bottom: Float) -> Vector2 {
        Vector2(x: ((Float(GetScreenWidth()) - view.windowSize.x) / 2).rounded(), y: bottom - view.windowSize.y)
    }

    // Where the buttons at the end start, by their place from the edge of the screen inwards.
    private func endX(_ index: Int) -> Float { Float(GetScreenWidth()) - Self.endSize - Self.endMargin - Float(index) * Self.endStep }

    /// The top of the strip, where the map ends.
    func top(bottom: Float) -> Float { bounds(bottom: bottom).y }

    func contains(_ point: Vector2, bottom: Float) -> Bool {
        CheckCollisionPointRec(point, bounds(bottom: bottom)) || row(bottom: bottom).map { CheckCollisionPointRec(point, $0.bounds) } == true
            || photoRow(bottom: bottom).map { CheckCollisionPointRec(point, $0.bounds) } == true
    }

    private func button(at point: Vector2, bottom: Float) -> Button? {
        (startButtons + buttons + endButtons).first { place(of: $0, bottom: bottom).map { CheckCollisionPointRec(point, $0) } == true }
    }

    // The tools' buttons are where the document has them, and the rest are at the screen's edges.
    private func place(of button: Button, bottom: Float) -> Rectangle? {
        let x: Float
        if let index = startButtons.firstIndex(of: button) {
            x = Self.endMargin + Float(index) * Self.endStep
        } else if let index = endButtons.firstIndex(of: button) {
            x = endX(index)
        } else {
            return view.bounds(named: button.name, at: origin(bottom: bottom))
        }
        let strip = bounds(bottom: bottom)
        return Rectangle(
            x: x, y: strip.y + (strip.height - Self.endSize) / 2, width: Self.endSize, height: Self.endSize)
    }

    /// The open group's tools, laid out over its button and kept on the screen.
    private struct Row {
        var bounds: Rectangle
        var tools: [(tool: PaletteTool, bounds: Rectangle)]
    }

    // A group's tools, and how wide the longest of their names is. They're the same for as long as
    // the city is open, so the names are measured once.
    private func contents(of group: ToolGroup) -> Contents {
        if let known = contents[group] { return known }
        let tools = group.tools(definitions)
        let widest = (tools.map(heading) + [group.name]).map { Float(Interface.theme.textWidth(of: $0, size: Self.fontSize)) }.max() ?? 0
        let found = (tools, min(widest, Self.titleWidth))
        contents[group] = found
        return found
    }

    private func row(bottom: Float) -> Row? {
        guard let open, let button = view.bounds(named: open.rawValue, at: origin(bottom: bottom)) else { return nil }
        let (tools, titleWidth) = contents(of: open)
        // The zone types start a line of their own.
        let own = tools.filter { $0.zoneType == nil }, types = tools.filter { $0.zoneType != nil }
        let room = Vector2(
            x: Float(GetScreenWidth()) - Self.padding * 4,
            y: top(bottom: bottom) - Self.lift - Self.padding * 3 - Self.lineHeight - Self.gap * 2 - (own.map { iconSize($0).y }.max() ?? 0))
        let (perLine, scale) = Self.grid(of: types.count, in: room)
        let lines = [own] + stride(from: 0, to: types.count, by: perLine).map { Array(types[$0..<min($0 + perLine, types.count)]) }
        let sizes = lines.map { line in line.map { $0.zoneType == nil ? iconSize($0) : typeIconSize($0, scale: scale) } }
        let widths = sizes.map { $0.reduce(-Self.gap) { $0 + $1.x + Self.gap } }
        let heights = sizes.map { $0.reduce(0) { max($0, $1.y) } }

        let width = max(widths.max() ?? 0, titleWidth) + Self.padding * 2
        let height = heights.reduce(Self.padding * 2 + Self.lineHeight) { $0 + $1 + Self.gap }
        let left = min(max(button.x + (button.width - width) / 2, Self.padding), Float(GetScreenWidth()) - width - Self.padding).rounded()
        let panel = Rectangle(x: left, y: top(bottom: bottom) - Self.lift - height, width: width, height: height)

        var placed: [(PaletteTool, Rectangle)] = []
        var y = panel.y + Self.padding + Self.lineHeight + Self.gap
        for (index, line) in lines.enumerated() {
            var x = (panel.x + (width - widths[index]) / 2).rounded()
            for (tool, size) in zip(line, sizes[index]) {
                placed.append((tool, Rectangle(x: x, y: y + ((heights[index] - size.y) / 2).rounded(), width: size.x, height: size.y)))
                x += size.x + Self.gap
            }
            y += heights[index] + Self.gap
        }
        return Row(bounds: panel, tools: placed)
    }

    // The camera's row, laid out over its button as a group's is, with buttons like the strip's.
    private func photoRow(bottom: Float) -> (bounds: Rectangle, buttons: [(button: Button, bounds: Rectangle)])? {
        guard isPhotoRowOpen, let camera = place(of: .camera, bottom: bottom) else { return nil }
        let titles = ([.camera] + Self.photoButtons).map { Float(Interface.theme.textWidth(of: $0.title, size: Self.fontSize)) }
        let buttonsWidth = Float(Self.photoButtons.count - 1) * Self.endStep + Self.endSize
        let width = max(buttonsWidth, titles.max() ?? 0) + Self.padding * 2
        let height = Self.padding * 2 + Self.lineHeight + Self.gap + Self.endSize
        let left = min(camera.x + (camera.width - width) / 2, Float(GetScreenWidth()) - width - Self.padding).rounded()
        let panel = Rectangle(x: left, y: top(bottom: bottom) - Self.lift - height, width: width, height: height)
        let start = (panel.x + (width - buttonsWidth) / 2).rounded()
        return (panel, Self.photoButtons.enumerated().map { index, button in
            (button, Rectangle(
                x: start + Float(index) * Self.endStep, y: panel.y + Self.padding + Self.lineHeight + Self.gap, width: Self.endSize, height: Self.endSize))
        })
    }

    // A zone type's own icon, or its core zone's, which the type marks with a letter.
    private func icon(_ tool: PaletteTool, selected: Bool) -> (texture: Texture2D, own: Bool)? {
        if let id = tool.zoneType?.id, let own = zoneTypeArt?.icon(id, selected: selected) { return (own, true) }
        return assets.icon(tool.tool, selected: selected).map { ($0, false) }
    }

    private func iconSize(_ tool: PaletteTool) -> Vector2 {
        guard let icon = icon(tool, selected: false)?.texture else { return Vector2(x: Self.missingIconSize, y: Self.missingIconSize) }
        return Vector2(x: Float(icon.width), y: Float(icon.height))
    }

    /// How many zone types go on a line, and how far their icons shrink, so that all of them fit on
    /// the screen: more to a line first, and then smaller, for as many as a city can have.
    private static func grid(of count: Int, in room: Vector2) -> (perLine: Int, scale: Float) {
        var scale: Float = 1
        while true {
            let most = max(1, Int((room.x + gap) / (typeIconSize.x * scale + gap)))
            let lines = max(1, Int(room.y / (typeIconSize.y * scale + gap)))
            let needed = (count + lines - 1) / lines
            if needed <= most || scale <= 0.25 { return (min(max(needed, toolsPerLine), most), scale) }
            scale -= 0.125
        }
    }

    // A mod's icon may be any size, and one too big for the row is drawn smaller.
    private func typeIconSize(_ tool: PaletteTool, scale: Float) -> Vector2 {
        let size = iconSize(tool)
        let fit = min(1, Self.typeIconSize.x / size.x, Self.typeIconSize.y / size.y) * scale
        return Vector2(x: (size.x * fit).rounded(), y: (size.y * fit).rounded())
    }

    private func heading(_ tool: PaletteTool) -> String {
        gameText.string(ToolText.nameAndPrice, tool.name, tool.price(definitions))
    }

    // MARK: Picking

    /// Answers a press on the strip or its row.
    func press(at point: Vector2, bottom: Float) {
        if let tool = row(bottom: bottom)?.tools.first(where: { CheckCollisionPointRec(point, $0.bounds) })?.tool {
            toggle(tool)
            return
        }
        let photoButton = photoRow(bottom: bottom)?.buttons.first { CheckCollisionPointRec(point, $0.bounds) }?.button
        switch photoButton ?? button(at: point, bottom: bottom) {
        case .tool(let tool): toggle(PaletteTool(tool))
        case .group(let group): open = open == group ? nil : group
        case .meet: onMeet?()
        case .camera: (open, isPhotoRowOpen) = (nil, !isPhotoRowOpen)
        // The row stays open for the next one, as a group's does.
        case .takePhoto: onCamera?()
        case .photoAlbum:
            closeRow()
            onAlbum?()
        case .neighbours: onNeighbours?()
        case .hosting: onHosting?()
        case .data: onData?()
        case .settings: onSettings?()
        case nil: break
        }
    }

    /// Holds the tool that places a building the city was offered, or puts it down again once it's placed.
    func hold(offered building: BuildingSpec?) {
        if let building { selected = PaletteTool(offered: building) } else if selected?.building != nil { selected = nil }
    }

    /// Closes the row, and leaves the tool held.
    func closeRow() { (open, isPhotoRowOpen) = (nil, false) }

    /// Picks a tool, or puts it down when it's already held.
    private func toggle(_ tool: PaletteTool) {
        selected = selected == tool ? nil : tool
    }

    /// Holds a tool and opens a group, as another strip of the same city had them.
    func take(_ tool: PaletteTool?, open group: ToolGroup?) {
        selected = canBuild || tool?.tool == .query ? tool : nil
        open = canBuild ? group : nil
    }

    // MARK: Snapshot

    /// The strip's buttons, then what's in the open row, for the screen's snapshot. A tool is named
    /// as its case is, and a zone type's by its id.
    func snapshot(bottom: Float) -> [ControlSnapshot] {
        let strip = (startButtons + buttons + endButtons.reversed()).compactMap { button -> ControlSnapshot? in
            guard let bounds = place(of: button, bottom: bottom) else { return nil }
            let isSelected = switch button {
            case .tool(let tool): selected == PaletteTool(tool)
            case .group(let group): open == group
            case .meet: showsMeet()
            case .camera: isPhotoRowOpen
            case .takePhoto, .photoAlbum, .settings: false
            case .neighbours: showsNeighbours()
            case .hosting: showsHosting()
            case .data: showsData()
            }
            return ControlSnapshot(name: button.name, kind: .button, bounds: bounds, text: button.title, isSelected: isSelected)
        }
        let row = row(bottom: bottom)?.tools.map { tool, bounds in
            ControlSnapshot(
                name: tool.zoneType?.id ?? "\(tool.tool)", kind: .button, bounds: bounds, text: heading(tool), isSelected: selected == tool)
        }
        let photos = photoRow(bottom: bottom)?.buttons.map { button, bounds in
            ControlSnapshot(name: button.name, kind: .button, bounds: bounds, text: button.title)
        }
        return strip + (row ?? photos ?? [])
    }

    // MARK: Drawing

    /// Draws it, with the pointer where it is, or nil while something is over it.
    func draw(pointer: Vector2?, bottom: Float) {
        let theme = Interface.theme
        let strip = bounds(bottom: bottom)
        Interface.drawStrip(top: strip.y, height: strip.height)
        let hovered = pointer.flatMap { button(at: $0, bottom: bottom) }
        let held = selected.map { heldName($0, width: heldWidth(bottom: bottom)) } ?? ""
        view.setText(held, named: "held")
        view.draw(at: origin(bottom: bottom)) { [self] name, bounds in
            if name == "divider" {
                if canBuild { DrawRectangleRec(bounds, theme.border) }
            } else if let button = buttons.first(where: { $0.name == name }) {
                draw(button, in: bounds, isHovered: button == hovered)
            }
        }
        for button in startButtons + endButtons {
            if let place = place(of: button, bottom: bottom) { draw(button, in: place, isHovered: hovered == button) }
        }
        if let row = row(bottom: bottom) { draw(row, pointer: pointer) }
        if let row = photoRow(bottom: bottom) {
            let hovered = pointer.flatMap { point in row.buttons.first { CheckCollisionPointRec(point, $0.bounds) } }?.button
            drawPanel(row.bounds, title: (hovered ?? .camera).title)
            for (button, place) in row.buttons { draw(button, in: place, isHovered: button == hovered) }
        }
        if let hovered, hovered != open.map(Button.group), hovered != .camera || !isPhotoRowOpen, let bounds = place(of: hovered, bottom: bottom) {
            HoverText.draw([hovered.title], over: bounds, top: strip.y)
        }
        // A held tool whose name or price was left out says both.
        if let pointer, let selected, held != heading(selected), let place = heldPlace(bottom: bottom), CheckCollisionPointRec(pointer, place) {
            HoverText.draw([heading(selected)], over: place, top: strip.y)
        }
    }

    // The held tool's name and price, or its name alone where there's no room for both.
    private func heldName(_ tool: PaletteTool, width: Float) -> String {
        let whole = heading(tool)
        if Float(Interface.theme.textWidth(of: whole, size: Self.fontSize)) <= width { return whole }
        return Interface.shortened(tool.name, size: Self.fontSize, to: width)
    }

    // Where the held tool's name is, as tall as the strip, so it's easy to point at.
    private func heldPlace(bottom: Float) -> Rectangle? {
        guard let held = view.bounds(named: "held", at: origin(bottom: bottom)) else { return nil }
        let strip = bounds(bottom: bottom)
        return Rectangle(x: held.x, y: strip.y, width: heldWidth(bottom: bottom), height: strip.height)
    }

    // What's held is named up to the buttons at the end, which a narrow screen brings near it.
    private func heldWidth(bottom: Float) -> Float {
        guard let held = view.bounds(named: "held", at: origin(bottom: bottom)), let end = endButtons.last.flatMap({ place(of: $0, bottom: bottom) }) else { return Self.heldWidth }
        return min(Self.heldWidth, end.x - Self.padding - held.x)
    }

    // A round button, filled with the accent while its tool is held or its row is open. A group
    // whose tool is held with the row closed is ringed instead.
    private func draw(_ button: Button, in bounds: Rectangle, isHovered: Bool) {
        let theme = Interface.theme
        let (isOn, holds) = switch button {
        case .tool(let tool): (selected?.tool == tool, false)
        case .group(let group): (open == group, selected?.tool.group == group)
        case .meet: (showsMeet(), false)
        case .camera: (isPhotoRowOpen, false)
        case .takePhoto, .photoAlbum, .settings: (false, false)
        case .neighbours: (showsNeighbours(), false)
        case .hosting: (showsHosting(), false)
        case .data: (showsData(), false)
        }
        let center = Vector2(x: bounds.x + bounds.width / 2, y: bounds.y + bounds.height / 2)
        let radius = bounds.width / 2
        DrawCircleSector(center, radius, 0, 360, 48, isOn || isHovered || holds ? theme.accent : theme.border)
        if !isOn { DrawCircleSector(center, radius - (holds ? 2.5 : 1), 0, 360, 48, isHovered ? theme.selectedItem : theme.inputBackground) }
        let tint = isOn ? Palette.onAccent : theme.text
        if let icon = assets.stripIcon(button.icon) {
            let target = Rectangle(x: center.x - Self.iconSize / 2, y: center.y - Self.iconSize / 2, width: Self.iconSize, height: Self.iconSize)
            DrawTexturePro(icon, Rectangle(x: 0, y: 0, width: Float(icon.width), height: Float(icon.height)), target, .zero, 0, tint)
        } else {
            // A missing icon leaves the button its first letter.
            let letter = String(button.title.prefix(1))
            theme.drawText(
                letter, x: Int(center.x) - theme.textWidth(of: letter, size: Self.fontSize) / 2, y: Int(center.y) - Self.fontSize / 2,
                size: Self.fontSize, color: tint)
        }
    }

    // What a row is drawn on, with its title across the top.
    private func drawPanel(_ bounds: Rectangle, title: String) {
        let theme = Interface.theme
        theme.fillRectangle(bounds, theme.panel)
        theme.outlineRectangle(bounds, theme.border)
        let titleX = Int(bounds.x + (bounds.width - Float(theme.textWidth(of: title, size: Self.fontSize))) / 2)
        theme.drawText(title, x: titleX, y: Int(bounds.y + Self.padding), size: Self.fontSize, color: theme.text)
    }

    private func draw(_ row: Row, pointer: Vector2?) {
        let theme = Interface.theme
        let shown = pointer.flatMap { point in row.tools.first { CheckCollisionPointRec(point, $0.bounds) } }?.tool ?? row.tools.first { $0.tool == selected }?.tool
        let title = Interface.shortened(shown.map(heading) ?? open?.name ?? "", size: Self.fontSize, to: row.bounds.width - Self.padding * 2)
        drawPanel(row.bounds, title: title)
        for (tool, button) in row.tools {
            // The held tool shows its highlighted icon, as Micropolis' pressed button does.
            let isSelected = tool == selected
            if let (icon, own) = icon(tool, selected: isSelected) {
                DrawTexturePro(icon, Rectangle(x: 0, y: 0, width: Float(icon.width), height: Float(icon.height)), button, .zero, 0, .white)
                if !own, button.width >= Self.badgeSize * 2, let badge = tool.badge { drawBadge(badge, on: button) }
            } else {
                // A missing icon keeps the tool's label, so the button still says what it is.
                DrawRectangleLinesEx(button, 1, theme.secondaryText)
                theme.drawText(tool.shortName, x: Int(button.x) + 3, y: Int(button.y) + 3, size: 10, color: theme.secondaryText)
                if isSelected { DrawRectangleLinesEx(button, 2, theme.accent) }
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
