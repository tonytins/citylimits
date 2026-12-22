import CityLimitsCore
import Raylib

/// The portraits of a city's advisors and petitioners: those its mods bring, loaded when the city opens and
/// unloaded when it closes, and the game's own. One that's missing or the wrong size is reported,
/// and the game's own, if there is one, stands in for it.
@MainActor
final class AdvisorPortraits {
    /// The size a portrait is drawn at, and twice that, for one with more detail.
    private static let sizes = [50, 100]

    private let assets: GameAssets
    // The mods', by their files.
    private var brought: [String: Texture2D] = [:]

    /// What couldn't be loaded: a line for the news ticker, and the file, for the log.
    private(set) var problems: [(text: String, file: String?)] = []

    /// Loads the portraits the definitions name. Call after `InitWindow`.
    init(definitions: CityDefinitions, assets: GameAssets) {
        self.assets = assets
        let people = definitions.advisors.map { ($0.name, $0.portrait) } + definitions.petitioners.map { ($0.name, $0.portrait) }
        for (name, file) in people {
            let what = "\(name)'s portrait"
            guard let file, brought[file] == nil, let texture = loadModTexture(file, what, problems: &problems) else { continue }
            guard texture.width == texture.height, Self.sizes.contains(Int(texture.width)) else {
                problems.append(("\(what) needs to be 50 by 50 or 100 by 100 pixels, not \(texture.width) by \(texture.height)", file))
                UnloadTexture(texture)
                continue
            }
            // At half its size each pixel drawn is the average of four, so nothing is dropped.
            SetTextureFilter(texture, .bilinear)
            brought[file] = texture
        }
    }

    /// An advisor's portrait, or nil for one who has none.
    func portrait(of advisor: AdvisorSpec) -> Texture2D? { advisor.portrait.flatMap { brought[$0] } ?? assets.portrait(advisor.id) }

    /// A petitioner's portrait, or nil for one who has none. The game has none of its own yet.
    func portrait(of petitioner: PetitionerSpec) -> Texture2D? { petitioner.portrait.flatMap { brought[$0] } }

    /// Releases the mods' portraits. Call before `CloseWindow`.
    func unload() {
        for texture in brought.values { UnloadTexture(texture) }
        brought.removeAll()
    }
}
