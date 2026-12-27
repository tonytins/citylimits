import CityLimitsCore
import Raylib

/// The colours of the map, the news, the bar's drawings, and the skyline, in one place. The windows' and the
/// main menu's are in `Resources/Interface/appearance.xml`, as `Interface.theme`. The flat tile
/// colours are only for a missing tile sheet.
enum Palette {
    static func rgb(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) -> Color { Color(r: r, g: g, b: b, a: a) }

    static let background = rgb(12, 14, 18)
    static let splash = rgb(78, 95, 187)
    static let skylineFar = rgb(71, 86, 170)
    static let skylineNear = rgb(59, 73, 148)
    static let skylineRooftops = rgb(42, 53, 112)
    /// A lit window, the yellow of the ones in `icon.svg`.
    static let skylineWindow = rgb(255, 216, 74)
    static let grid = rgb(255, 255, 255, 28)
    static let hover = rgb(255, 235, 120)
    /// The outline of what can't be built, which has to stand out from bare earth.
    static let refused = rgb(208, 0, 0)
    /// Round work the host has been asked for and hasn't answered.
    static let waiting = rgb(235, 240, 246)
    /// What the building being placed would reach, and where it would do harm.
    static let reachEdge = rgb(250, 215, 80)
    static let reachGained = rgb(250, 215, 80, 70)
    static let harmEdge = rgb(160, 0, 20)
    static let harmGained = rgb(220, 20, 40, 90)
    /// Where a line crosses the map's edge, and where it stops at the border.
    static let crossing = rgb(255, 235, 120)
    static let crossingStopped = rgb(120, 128, 140)
    static let crossingLine = rgb(12, 14, 18)
    static let frameRate = rgb(255, 0, 0)

    /// Text on the theme's accent.
    static let onAccent = rgb(255, 255, 255)
    static let speedResume = rgb(74, 122, 156)
    static let speedUnlit = rgb(122, 138, 164)
    /// Around the city of a mayor who's in the region now, bright against the woods.
    static let here = rgb(130, 235, 90)
    static let helpButton = rgb(46, 125, 50)

    /// The demand meter's and chart's colours, darker than the zones' to show on a pale ground.
    static let liked = rgb(46, 125, 50)
    static let disliked = rgb(179, 48, 58)
    static let meterUnlit = rgb(203, 214, 228)
    static let residentialDemand = rgb(46, 125, 50)
    static let commercialDemand = rgb(31, 95, 191)
    static let industrialDemand = rgb(138, 90, 0)

    static let residential = rgb(74, 138, 66)
    static let commercial = rgb(62, 110, 190)
    static let industrial = rgb(198, 156, 58)

    static let hintBackground = rgb(250, 215, 80)
    static let hintText = rgb(0, 0, 0)

    static let newsStrip = rgb(5, 7, 11)
    /// The papers, then the game itself, what's wrong in the city, disasters, and what can be clicked.
    static let newsHeadline = rgb(240, 240, 240)
    static let newsNotice = rgb(255, 165, 70)
    static let newsAdvisory = rgb(250, 210, 60)
    static let newsDisaster = rgb(255, 80, 70)
    static let newsLink = rgb(92, 200, 245)

    /// Each as far from the others in lightness as in hue, over the city dimmed, so the maps can be
    /// read without telling the hues apart.
    static let dataPowered = rgb(170, 200, 245)
    static let dataUnpowered = rgb(225, 70, 55)
    static let dataLine = rgb(80, 80, 85)
    /// Low to high, from dark to bright, for the data views' maps of land value, pollution, crime,
    /// and the rest.
    static let dataBands = [rgb(62, 84, 160), rgb(200, 70, 90), rgb(240, 150, 50), rgb(255, 235, 140)]

    /// The town's sign and what's around it, which are under the skyline's sky.
    static let sign = rgb(23, 96, 58)
    static let signText = rgb(255, 255, 255)
    static let post = rgb(140, 147, 163)
    static let postLight = rgb(180, 186, 200)
    static let verge = rgb(47, 122, 59)
    static let road = rgb(58, 61, 69)
    static let roadEdge = rgb(217, 220, 226)
    static let roadLine = rgb(242, 194, 48)
    static let wheel = rgb(18, 23, 46)
    static let emptyPlate = rgb(27, 36, 89, 232)

    static let flood = rgb(60, 110, 200)
    static let radiation = rgb(200, 230, 40)
    static let fire = rgb(255, 110, 20)
    static let unpowered = rgb(250, 220, 40)

    static func ground(_ kind: TileKind) -> Color {
        switch kind {
        case .grass: rgb(92, 132, 74)
        case .water: rgb(48, 96, 148)
        case .trees: rgb(44, 96, 56)
        case .rubble: rgb(128, 126, 120)
        }
    }

    static func tile(_ state: TileState) -> Color {
        if state.isRail { return rgb(120, 96, 70) }
        if state.isRoad { return rgb(66, 66, 70) }
        switch state.use {
        case .none: return ground(state.kind)
        case .powerLine: return rgb(210, 190, 80)
        case .park: return rgb(70, 160, 70)
        case .hospital, .church: return rgb(220, 220, 220)
        case .fireStation: return rgb(200, 60, 50)
        case .policeStation: return rgb(60, 80, 190)
        case .residential: return residential
        case .commercial: return commercial
        case .industrial: return industrial
        case .coalPowerPlant, .nuclearPowerPlant, .smallBuilding: return rgb(150, 150, 160)
        case .stadium, .seaport, .airport: return rgb(180, 170, 120)
        default: return ground(state.kind)
        }
    }
}
