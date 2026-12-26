import CityLimitsCore
import CityLimitsNetwork
import Foundation

/// Where an agent keeps who it is and the regions it's been let into. It's apart from the
/// player's own, so a host knows one from the other, and can remove one and keep the other.
public struct AgentFolder: Sendable {
    let folder: URL
    let artFolder: URL

    /// A folder beside the game's settings. Art is shared with the game, as it's the same art.
    public init(_ game: GameFolders) {
        self.init(game.settingsFile.deletingLastPathComponent().appendingPathComponent("agent"), artFolder: game.fetchedArtFolder)
    }

    init(_ folder: URL, artFolder: URL) { (self.folder, self.artFolder) = (folder, artFolder) }

    private var regionsFile: URL { folder.appendingPathComponent("regions.json") }
    var art: ArtCache { ArtCache(folder: artFolder, maxBytes: ArtCache.maxFetchedBytes) }

    func identity() throws(FormatError) -> Identity { try Identity.load(orMakeAt: folder.appendingPathComponent("identity.json")) }

    /// The region the agent was let into last, and the name it goes by there.
    func region() throws(FormatError) -> (region: KnownRegion, name: String) {
        let known = try KnownRegions.load(regionsFile)
        guard let region = known.regions.first else { throw FormatError("The agent hasn't joined a region yet. Ask the region's host for an agent's invite, then run: citylimits-agent join '<invite>'") }
        return (region, known.name)
    }

    func remember(_ region: KnownRegion, name: String) throws(FormatError) {
        var known = try KnownRegions.load(regionsFile)
        known.remember(region)
        known.name = name
        try known.save(to: regionsFile)
    }
}
