import CityLimitsCore
import Raylib

/// Where each drawing is on the tile sheet, and the drawings that move. A tile's drawing is its
/// Micropolis number, from `MicropolisTiles`; `Resources/Assets/README.md` lists them, so new art
/// is a change to those two tables, not the renderer. The sheet is Micropolis', 16 tiles across,
/// each 16 pixels square.
enum TileAtlas {
    static let cellSize = 16
    static let columns = 16

    static let lightningBolt = 827
    static let explosionFrames = 8
    private static let explosion = 860

    // The game on a full stadium's field: two eight-frame tiles, a tile right of the centre and
    // the tile below that.
    private static let footballGame = 932
    private static let footballGameLower = 940
    static let footballGamePart = 6
    static let footballGameLowerPart = 10

    // Traffic: each frame holds a drawing for every quiet road, in the same order, and Micropolis
    // plays the first and then the rest backwards.
    static let trafficFrames = 4
    private static let frameOrder = [0, 3, 2, 1]

    /// A road's drawing with its traffic, at an animation frame.
    static func traffic(road: Int, _ level: TrafficLevel, frame: Int) -> Int {
        let quiet = MicropolisTiles.quietRoads
        guard quiet.contains(road), level != .none else { return road }
        let first = level == .heavy ? MicropolisTiles.firstHeavyTraffic : MicropolisTiles.firstLightTraffic
        return first + frameOrder[(frame % trafficFrames + trafficFrames) % trafficFrames] * quiet.count + road - quiet.lowerBound
    }

    static func fire(_ x: Int, _ y: Int, frame: Int) -> Int {
        let frames = MicropolisTiles.fireFrames
        return MicropolisTiles.firstFire + ((frame + x * 3 + y * 5) % frames + frames) % frames
    }

    static func explosion(frame: Int) -> Int { explosion + min(max(frame, 0), explosionFrames - 1) }

    static func fullStadium(part: Int) -> Int { MicropolisTiles.fullStadium + part }

    static func footballGame(lower: Bool, frame: Int) -> Int {
        (lower ? footballGameLower : footballGame) + (frame % 8 + 8) % 8
    }

    /// Where a drawing is on the sheet.
    static func source(_ index: Int) -> Rectangle {
        Rectangle(x: Float(index % columns * cellSize), y: Float(index / columns * cellSize), width: Float(cellSize), height: Float(cellSize))
    }
}
