import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Hudini
import Raylib

/// A region's quarters, for a player with no city on the screen to see its neighbours from
/// (`Interface/quarters.uix`): a new mayor picks where to found theirs, and anyone may visit one.
/// It's all there is to the region until then, so closing it leaves.
@MainActor
final class QuartersWindow {
    private static let size = Vector2(x: 420, y: 432)
    private static let nameWidth: Float = 396

    let frame: WindowFrame
    private let view = Interface.view("quarters", fallbackSize: size)
    private let land = MapPreview()
    private var drawn: (name: String, sights: [RegionLand.Quarter: CitySight])?
    private var around: RegionAround?
    private var chosen: RegionLand.Quarter?
    // How many quarters its buttons are placed for.
    private var size = RegionLand.Size.four
    private var quarters: [RegionLand.Quarter] { size.quarters }
    private var hovered: RegionLand.Quarter?
    // What fits over a quarter, with a little room to either side.
    private var labelWidth: Float { (view.bounds(named: "map", at: .zero)?.width ?? 0) / Float(size.across) - 24 }

    /// Asked to go to a city.
    var onGo: ((RegionLand.Quarter) -> Void)?
    /// Asked to found a city in an empty quarter.
    var onFound: ((RegionLand.Quarter) -> Void)?
    /// Asked for the region's chat. Its button is there only when this is set.
    var onChat: (() -> Void)? { didSet { view.setHidden(onChat == nil, named: "chat") } }
    /// Told when the player leaves the region.
    var onLeave: (() -> Void)?

    /// Call after `InitWindow`.
    init() {
        frame = WindowFrame(view: view, title: "")
        view.setHidden(true, named: "chat")
        placeQuarters()
    }

    private func placeQuarters() {
        guard let map = view.bounds(named: "map", at: .zero) else { return }
        let (width, height) = (map.width / Float(size.across), map.height / Float(size.across))
        for quarter in RegionLand.Quarter.allCases { view.setHidden(!quarters.contains(quarter), named: quarter.rawValue) }
        for quarter in quarters {
            let (column, row) = (Float(size.column(of: quarter)), Float(size.row(of: quarter)))
            view.setBounds(Rectangle(x: map.x + column * width, y: map.y + row * height, width: width, height: height), named: quarter.rawValue)
        }
    }

    /// Releases its picture. Call before `CloseWindow`.
    func unload() { land.unload() }

    /// Opens it in the middle of the screen, with nothing chosen.
    func open(in windows: WindowManager) {
        choose(nil)
        windows.open(frame, at: view.middleOfScreen) { [unowned self] event in
            switch event {
            case .closeRequested: onLeave?()
            case .view(.pressed(control: let name)): press(name)
            default: break
            }
        }
    }

    private func press(_ name: String) {
        switch name {
        case "leave": onLeave?()
        case "chat": onChat?()
        case "go":
            guard let chosen, let way = around?.ways[chosen] else { return }
            if way == .found { onFound?(chosen) } else { onGo?(chosen) }
        default: if let quarter = RegionLand.Quarter(rawValue: name) { choose(quarter) }
        }
    }

    private func choose(_ quarter: RegionLand.Quarter?) {
        chosen = quarter
        for each in quarters { view.setSelected(each == quarter, named: each.rawValue) }
        showChosen()
    }

    /// Shows the region as it stands. `about` says what the player can do, until they've chosen a
    /// quarter. Call each frame while it's open.
    func refresh(_ region: RegionAround?, about: String, in windows: WindowManager) {
        // What was known stays on it while the host can't be reached.
        if let region { around = region }
        if let known = around?.land.size, known != size {
            size = known
            placeQuarters()
        }
        frame.title = around?.name ?? ""
        view.setText(about, named: "about")
        hovered = nil
        let pointer = GetMousePosition()
        if windows.window(at: pointer) === frame, !windows.hasModal, let window = windows.bounds(of: frame) {
            hovered = quarters.first { CheckCollisionPointRec(pointer, bounds(of: $0.rawValue, window: window)) }
        }
        for quarter in quarters { view.setText(name(of: quarter, width: labelWidth), named: quarter.rawValue) }
        view.setText(gameText.string(RegionText.people, Figures.count(around?.people ?? 0)), named: "region")
        showChosen()
    }

    private func name(of quarter: RegionLand.Quarter, width: Float) -> String {
        Interface.shortened(around?.cities[quarter]?.name ?? gameText.string(RegionText.emptyQuarter), size: MapLabel.nameSize, to: width)
    }

    private func showChosen() {
        view.setHidden(chosen != nil, named: "about")
        view.setHidden(chosen == nil, named: "name")
        let city = chosen.flatMap { around?.cities[$0] }
        view.setText(chosen.map { name(of: $0, width: Self.nameWidth) } ?? "", named: "name")
        view.setText(city?.mayor ?? "", named: "mayor")
        let way = chosen.flatMap { around?.ways[$0] }
        view.setHidden(way == nil, named: "go")
        view.setText(way.map { gameText.string($0.text) } ?? "", named: "go")
    }

    // MARK: Drawing

    /// Redraws the land when it or a city on it has changed. Call before `BeginDrawing`.
    func redraw() {
        guard let around else { return }
        let sights = around.sights
        if drawn?.name != around.name || drawn?.sights != sights {
            drawn = (around.name, sights)
            let map = around.land.map
            for (quarter, sight) in sights { map.lay(sight, atX: size.column(of: quarter) * TileMap.defaultWidth, y: size.row(of: quarter) * TileMap.defaultHeight) }
            land.show(map)
        }
        land.refresh()
    }

    private func bounds(of name: String, window: Rectangle) -> Rectangle {
        let content = WindowFrame.content(in: window)
        return view.bounds(named: name, at: Vector2(x: content.x, y: content.y)) ?? Rectangle()
    }

    /// Draws the window, and over the buttons on its map, the land and who is where.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        let map = bounds(of: "map", window: window)
        land.draw(in: map)
        size.drawLines(over: map)
        for quarter in quarters {
            let place = bounds(of: quarter.rawValue, window: window)
            MapLabel.outline(place, isChosen: quarter == chosen, isHovered: quarter == hovered)
            let name = view.text(named: quarter.rawValue) ?? ""
            if let city = around?.cities[quarter] {
                let lines = MapLabel.lines(name: name, mayor: city.mayor, people: city.sight?.people, width: labelWidth)
                MapLabel.draw(lines, in: place, isAtTop: true, isHere: city.sight?.mayor?.isHere == true)
            } else {
                MapLabel.draw([(name, MapLabel.lineSize, Interface.theme.secondaryText)], in: place, isAtTop: false)
            }
        }
        Interface.theme.outlineRectangle(map, Interface.theme.border)
    }
}
