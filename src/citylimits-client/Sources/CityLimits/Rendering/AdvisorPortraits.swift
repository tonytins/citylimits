import CityLimitsCore
import Raylib

/// The portraits of a city's advisors, petitioners, and neighbours' mayors: those its mods bring, loaded when the city opens and
/// unloaded when it closes, and the game's own. One that's missing or the wrong size is reported,
/// and the game's own stands in for it, or a silhouette for someone who has none.
@MainActor
final class AdvisorPortraits {
    /// Half the size the largest portraits are drawn at, and all of it.
    private static let sizes = [50, 100]
    /// A thumbnail's width over its height, inside its button's edge in `meet.uix`.
    private static let shape: Float = 52 / 66

    private let assets: GameAssets
    // The mods', by their files.
    private var brought: [String: Texture2D] = [:]
    private let silhouette = drawnSilhouette()
    // The middles of the advisors' portraits, by their ids, for the Meet window.
    private var thumbnails: [String: Texture2D] = [:]

    /// What couldn't be loaded: a line for the news ticker, and the file, for the log.
    private(set) var problems: [(text: String, file: String?)] = []

    /// Loads the portraits the definitions name. Call after `InitWindow`.
    init(definitions: CityDefinitions, assets: GameAssets) {
        self.assets = assets
        let people = definitions.advisors.map { ($0.name, $0.portrait) } + definitions.petitioners.map { ($0.name, $0.portrait) }
            + definitions.neighbours.map { ($0.mayor ?? $0.name, $0.portrait) }
        for (name, file) in people {
            let what = "\(name)'s portrait"
            guard let file, brought[file] == nil, let texture = loadModTexture(file, what, problems: &problems) else { continue }
            guard texture.width == texture.height, Self.sizes.contains(Int(texture.width)) else {
                problems.append(("\(what) needs to be 50 by 50 or 100 by 100 pixels, not \(texture.width) by \(texture.height)", file))
                UnloadTexture(texture)
                continue
            }
            // One drawn at another size than its own is blended, so no pixels are dropped or doubled.
            SetTextureFilter(texture, .bilinear)
            brought[file] = texture
        }
        for advisor in definitions.advisors { thumbnails[advisor.id] = Self.middle(of: portrait(of: advisor)) }
    }

    /// An advisor's portrait with its sides cut, to the shape Meet shows them in.
    func thumbnail(of advisor: AdvisorSpec) -> Texture2D { thumbnails[advisor.id] ?? portrait(of: advisor) }

    // Nil when the picture can't be read back.
    private static func middle(of portrait: Texture2D) -> Texture2D? {
        var image = LoadImageFromTexture(portrait)
        defer { UnloadImage(image) }
        guard IsImageValid(image) else { return nil }
        let (size, width) = (Float(image.height), (Float(image.height) * shape).rounded())
        ImageCrop(&image, Rectangle(x: ((Float(image.width) - width) / 2).rounded(), y: 0, width: width, height: size))
        // Drawn smaller than it is, where thin lines drop out without these.
        ImageMipmaps(&image)
        let texture = LoadTextureFromImage(image)
        guard IsTextureValid(texture) else { return nil }
        SetTextureFilter(texture, .trilinear)
        return texture
    }

    /// An advisor's portrait.
    func portrait(of advisor: AdvisorSpec) -> Texture2D { advisor.portrait.flatMap { brought[$0] } ?? assets.portrait(advisor.id) ?? silhouette }

    /// A petitioner's portrait, or the silhouette for residents with no petitioner. The game has none
    /// of its own yet.
    func portrait(of petitioner: PetitionerSpec?) -> Texture2D { petitioner?.portrait.flatMap { brought[$0] } ?? silhouette }

    /// The mayor of a made-up neighbour, or the silhouette, as for all the game's own.
    func portrait(of neighbour: NeighbourSpec?) -> Texture2D { neighbour?.portrait.flatMap { brought[$0] } ?? silhouette }

    // Someone with no portrait: a head and shoulders in one colour. Drawn larger and shrunk, which
    // smooths its edges.
    private static func drawnSilhouette() -> Texture2D {
        let (size, scale) = (100, 4)
        let full = size * scale
        var image = GenImageColor(full, full, Interface.theme.selectedItem)
        ImageDrawCircle(&image, full / 2, full * 2 / 5, full / 5, Interface.theme.border)
        ImageDrawCircle(&image, full / 2, full, full * 9 / 25, Interface.theme.border)
        ImageResize(&image, size, size)
        let texture = LoadTextureFromImage(image)
        UnloadImage(image)
        SetTextureFilter(texture, .bilinear)
        return texture
    }

    /// Releases the mods' portraits, the thumbnails, and the silhouette. Call before `CloseWindow`.
    func unload() {
        for texture in brought.values { UnloadTexture(texture) }
        brought.removeAll()
        for texture in thumbnails.values { UnloadTexture(texture) }
        thumbnails.removeAll()
        UnloadTexture(silhouette)
    }
}
