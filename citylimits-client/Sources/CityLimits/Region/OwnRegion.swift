import CityLimitsCore
import CityLimitsServer
import Foundation

/// One of the player's own regions, to host.
struct OwnRegion {
    let place: HostedRegion.Place
    /// What the player goes by in it.
    let name: String

    var regionName: String { place.folder.lastPathComponent }

    /// Opens it, on a port if it's given one. It's made, moved, or brought together only once, so this
    /// can be called again after something went wrong.
    @MainActor
    func open(port: Int?, version: String, definitions: CityDefinitions) -> HostedRegion {
        let folder = place.folder
        let isDone = switch place.start {
        case .asItIs: true
        case .new: Region.folders(in: folder.deletingLastPathComponent()).contains { $0.lastPathComponent == regionName }
        case .newLand: !Region.needsNewLand(folder)
        case .together: Region.datesApart(folder) == nil
        }
        return HostedRegion(isDone ? .init(folder, .asItIs) : place, port: port, version: version, definitions: definitions)
    }
}

/// A region that waits for its land, which is shaped before it's made or moved.
struct RegionToShape {
    let folder: URL
    /// Whether it's there already, on land from before its cities shared one.
    let isMoving: Bool
    /// How many cities it's to have room for.
    let size: RegionLand.Size
    /// What the player goes by in it.
    let name: String
    /// The port it's to be hosted on.
    let port: Int

    func on(_ land: LandDraft) -> OwnRegion {
        let land = RegionLand(seed: land.seed, map: land.map)
        return OwnRegion(place: .init(folder, isMoving ? .newLand(land) : .new(land)), name: name)
    }
}
