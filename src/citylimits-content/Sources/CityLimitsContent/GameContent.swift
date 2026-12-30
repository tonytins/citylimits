import Foundation

/// Where the game's content is, by what it's for. It only says where a thing should be: whoever reads it
/// finds out whether it's there, and says so when it isn't.
public struct GameContent: Hashable, Sendable {
    /// The game's own, as it was installed.
    public static let bundled = GameContent(folder: ResourceFolder.named("CityLimitsContent_CityLimitsContent"))

    /// The base game's folders, each laid out as a mod is, in the order they're read. Something can only be
    /// changed or named by one after it.
    public static let baseGameFolders = [
        "zones", "infrastructure", "power", "services", "facilities", "economy", "ordinances", "petitioners", "neighbours", "advisors", "tpaw", "solar-panels", "news",
    ]
    /// What's beside them, for whoever looks in.
    public static let baseGameReadme = "README.md"

    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// What `baseGameFolders` are in.
    public var baseGame: URL { folder.appendingPathComponent("Common") }
    /// The scenarios and challenges that come with the game.
    public var scenarios: URL { folder.appendingPathComponent("Scenarios") }
    /// The cities that come with the game. They're read and never written: a city opened from one is the
    /// player's own from then on, and saved with theirs.
    public var cities: URL { folder.appendingPathComponent("Cities") }
    /// The tables of the game's text, in English, the only language so far.
    public var text: URL { folder.appendingPathComponent("Text/english.dir") }
    /// The tables of the news ticker's lines, which are with the rest of the news in the base game.
    public var newsText: URL { baseGame.appendingPathComponent("news/english.dir") }
}
