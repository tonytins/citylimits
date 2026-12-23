import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The panel beside the land that's being shaped (`Interface/terrain.uix`): what the land is grown
/// with, and what's held to paint it with. It changes the draft itself as the player chooses, and
/// tells the session of what needs a question first or ends it.
@MainActor
final class LandPanel {
    private static let margin: Float = 8
    private static let sides: [(name: String, side: Side)] = [("north", .north), ("west", .west), ("east", .east), ("south", .south)]
    private static let middles: [(name: String, middle: TerrainSettings.Middle)] = [("any", .any), ("plain", .plain), ("river", .river), ("lake", .lake)]
    private static let brushes: [(name: String, brush: LandDraft.Brush)] = [("waterBrush", .water), ("treesBrush", .trees), ("clearBrush", .clear)]

    let frame: WindowFrame
    private let view = Interface.view("terrain", fallbackSize: Vector2(x: 276, y: 470))
    private let draft: LandDraft
    private let picture: CityPicture
    // The seed as it's written, which may not be one.
    private var writtenSeed: String?

    /// What a press on the land paints with, or nil for nothing.
    private(set) var brush: LandDraft.Brush?
    private(set) var brushSize = LandDraft.brushSizes[1]

    var onGenerate: (() -> Void)?
    var onBack: (() -> Void)?
    var onAccept: (() -> Void)?

    /// The panel for a draft, whose land `city` is on. Call after `InitWindow`.
    init(draft: LandDraft, city: CitySimulation, title: String) {
        self.draft = draft
        picture = CityPicture(city: city, pixelsPerTile: 1)
        frame = WindowFrame(view: view, title: title)
        frame.showsCloseButton = false
    }

    /// Releases its picture. Call before `CloseWindow`.
    func unload() { picture.unload() }

    /// How much of the screen's right side it takes where it opens.
    var width: Float { view.windowSize.x + 2 * Self.margin }

    func open(in windows: WindowManager) {
        showSeed()
        showChoices()
        windows.open(frame, at: Vector2(x: Float(GetScreenWidth()) - view.windowSize.x - Self.margin, y: Self.margin)) { [unowned self] event in
            switch event {
            case .view(.pressed(control: "generate")): onGenerate?()
            case .view(.pressed(control: "back")): onBack?()
            case .view(.pressed(control: "accept")): onAccept?()
            case .view(.pressed(control: let name)): choose(name)
            case .view(.changed(control: "water", value: let value)): draft.settings.water = Int(value)
            case .view(.changed(control: "trees", value: let value)): draft.settings.trees = Int(value)
            default: break
            }
        }
    }

    private func choose(_ button: String) {
        if let side = Self.sides.first(where: { $0.name == button })?.side { draft.settings.sea.formSymmetricDifference([side]) }
        if let middle = Self.middles.first(where: { $0.name == button })?.middle { draft.settings.middle = middle }
        // A press on what's held puts it down.
        if let chosen = Self.brushes.first(where: { $0.name == button })?.brush { brush = brush == chosen ? nil : chosen }
        if let index = LandDraft.brushSizes.indices.first(where: { button == "size\($0)" }) { brushSize = LandDraft.brushSizes[index] }
        showChoices()
    }

    func putBrushDown() {
        brush = nil
        showChoices()
    }

    private func showChoices() {
        for (name, side) in Self.sides { view.setSelected(draft.settings.sea.contains(side), named: name) }
        for (name, middle) in Self.middles { view.setSelected(draft.settings.middle == middle, named: name) }
        for (name, each) in Self.brushes { view.setSelected(brush == each, named: name) }
        for (index, size) in LandDraft.brushSizes.enumerated() {
            view.setSelected(size == brushSize, named: "size\(index)")
            view.setDisabled(brush == nil, named: "size\(index)")
        }
        view.setValue(Float(draft.settings.water), named: "water")
        view.setValue(Float(draft.settings.trees), named: "trees")
    }

    /// Writes the draft's seed in its field, in place of one that may have been wrong.
    func showSeed() {
        writtenSeed = String(draft.seed)
        view.setText(String(draft.seed), named: "seed")
        showSeedProblem(false)
    }

    private func showSeedProblem(_ isWrong: Bool) {
        view.setText(isWrong ? gameText.string(NewCityText.badSeed) : "", named: "problem")
        view.setDisabled(isWrong, named: "accept")
    }

    /// Whether the keys are the panel's: a seed is being typed, or a slider moved.
    var takesKeys: Bool { view.textField(named: "seed")?.isFocused == true || view.focusedSlider != nil }

    /// Leaves the field or the slider the keys were for.
    func dropKeys() { view.clearFocus() }

    /// Grows the land for a seed that was typed, or says that it isn't one. Call each frame, before
    /// `BeginDrawing`.
    func refresh() {
        let text = view.text(named: "seed") ?? ""
        if text != writtenSeed {
            writtenSeed = text
            let seed = Int32(text.trimmingCharacters(in: .whitespaces))
            if let seed { draft.seed = seed }
            showSeedProblem(seed == nil)
        }
        picture.refresh()
    }

    private func pictureBounds(in windows: WindowManager) -> Rectangle? {
        guard let window = windows.bounds(of: frame) else { return nil }
        let content = WindowFrame.content(in: window)
        return view.bounds(named: "picture", at: Vector2(x: content.x, y: content.y))
    }

    /// Moves the view to the place under the pointer, when that's on the picture.
    func movePicture(_ land: CityView, in windows: WindowManager) {
        guard let bounds = pictureBounds(in: windows) else { return }
        let takesPress = !windows.hasModal && windows.window(at: GetMousePosition()) === frame
        picture.drag(land, over: bounds, bottom: Float(GetScreenHeight()), takesPress: takesPress)
    }

    /// Draws the panel, with lines between the quarters of a region's land on its picture.
    func draw(in window: Rectangle, outlining land: CityView, showsQuarters: Bool, in windows: WindowManager) {
        frame.draw(in: window)
        guard let bounds = pictureBounds(in: windows) else { return }
        picture.draw(in: bounds, outlining: land, bottom: Float(GetScreenHeight()))
        // The document gives the picture the land's own shape, so it fills its place.
        if showsQuarters { RegionLand.Size.four.drawLines(over: bounds, thickness: 1) }
    }
}
