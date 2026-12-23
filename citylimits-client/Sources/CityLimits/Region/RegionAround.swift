import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText

/// A region as the player finds it: its cities, and what they can do about each quarter.
struct RegionAround {
    struct City {
        let name: String
        /// How it looks, once the host has said.
        let sight: CitySight?
        /// What's said of who its mayor is, once that's known.
        let mayor: String?
    }

    /// What the player can do about a quarter.
    enum Way {
        case visit, play, goBack, found

        var text: NeighbourText {
            switch self {
            case .visit: .visit
            case .play: .play
            case .goBack: .goBack
            case .found: .found
            }
        }
    }

    let name: String
    let land: RegionLand
    let cities: [RegionLand.Quarter: City]
    let ways: [RegionLand.Quarter: Way]

    var people: Int { cities.values.reduce(0) { $0 + ($1.sight?.people ?? 0) } }
    /// How the cities look, those the host has told of.
    var sights: [RegionLand.Quarter: CitySight] { cities.compactMapValues(\.sight) }
}
