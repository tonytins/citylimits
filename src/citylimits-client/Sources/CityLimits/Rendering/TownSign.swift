import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The sign at the edge of town, with the city's name and how many people it has, and a plate hung under it for
/// each thing the city has unlocked. It stands before a skyline, which is for show and not the city's own.
@MainActor
enum TownSign {
    /// When each part of the sign moves, in seconds since it went up. It needs no window.
    enum Motion {
        /// Once everything is in its place.
        static let end: Float = 2.2
        private static let digit: Float = 1.1
        private static let digitStep: Float = 0.12

        /// How far the digit `place` from the right has turned over, from 0 to 1.
        static func turn(_ place: Int, at time: Float) -> Float { eased((time - 0.05 - Float(place) * digitStep) / digit) }
        /// How far a plate has dropped.
        static func drop(_ index: Int, at time: Float) -> Float { eased((time - 0.4 - Float(index) * 0.15) / 0.35) }
        /// How far the car has come.
        static func drive(at time: Float) -> Float { eased(time / 1.6) }

        // Quick at first and slower towards the end. Never past either.
        private static func eased(_ part: Float) -> Float {
            guard part.isFinite else { return 1 }
            let left = 1 - min(max(part, 0), 1)
            return 1 - left * left * left
        }
    }

    /// A board's measures, for a sign with one line on it. It's as wide as its words make it. It needs no window.
    struct Board {
        let height: Float
        /// The size of the words on it.
        let lettering: Int
        /// The room on either side of the words.
        let margin: Float
        let postWidth: Float
        /// How far in from its sides the middles of the posts are.
        let postInset: Float

        /// For a sign that's alone on its posts.
        static let alone = Board(height: 126, lettering: 76, margin: 38, postWidth: 10, postInset: 39)
        /// For one with another sign hung under it.
        static let overAnother = Board(height: 106, lettering: 76, margin: 38, postWidth: 10, postInset: 39)

        /// The same board, `share` of its size.
        func scaled(by share: Float) -> Board {
            Board(
                height: (height * share).rounded(), lettering: Int(Float(lettering) * share), margin: (margin * share).rounded(),
                postWidth: (postWidth * share).rounded(), postInset: (postInset * share).rounded())
        }

        /// Where the board goes around words `textWidth` wide.
        func bounds(x: Float, y: Float, textWidth: Float) -> Rectangle { Rectangle(x: x, y: y, width: textWidth + margin * 2, height: height) }

        /// The top of the words on a board whose own top is `y`. Overpass' capitals sit above the middle of its line.
        func textTop(y: Float) -> Float { (y + height / 2 - Float(lettering) * 0.42).rounded() }

        /// The middles of the posts that hold up a board at `bounds`.
        func posts(of bounds: Rectangle) -> [Float] { [bounds.x + postInset, bounds.x + bounds.width - postInset] }
    }

    private static let scale: Float = 0.8
    private static let rows: [(row: SkylineRow, color: Color)] = [
        (SkylineRow(.init(seed: 5, width: 900, heights: 90...200, widths: 38...82, lit: 0)), Palette.skylineFar),
        (SkylineRow(.init(seed: 15, width: 900, heights: 55...130, widths: 38...82, lit: 0.05)), Palette.skylineNear),
        (SkylineRow(.init(seed: 25, width: 900, heights: 25...70, widths: 38...82, lit: 0.09)), Palette.skylineRooftops),
    ]

    /// Draws `scene` within `bounds`, over a skyline that stands on `ground`.
    static func draw(in bounds: Rectangle, ground: Float, _ scene: () -> Void) {
        let clip = Interface.scale.pixels(under: bounds)
        BeginScissorMode(Int(clip.x), Int(clip.y), Int(clip.width), Int(clip.height))
        DrawRectangleRec(bounds, Palette.splash)
        for (row, color) in rows {
            for building in row.buildings {
                let left = bounds.x + (Float(building.x) * scale).rounded()
                guard left < bounds.x + bounds.width else { break }
                Skyline.draw(building, from: left, to: bounds.x + (Float(building.x + building.width) * scale).rounded(), ground: ground, scale: scale, color: color)
            }
        }
        DrawRectangleRec(Rectangle(x: bounds.x, y: ground - 4, width: bounds.width, height: bounds.y + bounds.height - ground + 4), Palette.verge)
        scene()
        EndScissorMode()
    }

    /// A post, lit from the left.
    static func drawPost(x: Float, from top: Float, to foot: Float, width: Float = 8) {
        DrawRectangleRec(Rectangle(x: x - width / 2, y: top, width: width, height: foot - top), Palette.post)
        DrawRectangleRec(Rectangle(x: x - width / 2, y: top, width: (width * 0.35).rounded(), height: foot - top), Palette.postLight)
    }

    /// The sign's board with nothing on it, green with a white edge. Returns how far in the edge is.
    @discardableResult
    static func drawBlankBoard(_ board: Rectangle) -> Float {
        let inset = (board.height * 0.035).rounded(), line = max(1.5, board.height * 0.017)
        DrawRectangleRounded(board, 0.14, 12, Palette.sign)
        let edge = Rectangle(x: board.x + inset, y: board.y + inset, width: board.width - inset * 2, height: board.height - inset * 2)
        DrawRectangleRoundedLinesEx(edge, 0.12, 12, line, Palette.signText)
        return inset
    }

    /// The sign's board. `time` is how long ago it went up.
    static func drawBoard(_ board: Rectangle, city: String, population: Int, time: Float) {
        let inset = drawBlankBoard(board)
        let middle = board.x + board.width / 2, room = board.width - inset * 6

        // The name is as large as fits, and cut short when even the smallest doesn't.
        let lettering = Interface.signTheme, most = Int(board.height * 0.3)
        var size = most
        while size > most / 2, Float(lettering.textWidth(of: city, size: size)) > room { size -= 1 }
        let name = Interface.shortened(city, size: size, to: room, theme: lettering)
        lettering.drawText(name, x: Int(middle) - lettering.textWidth(of: name, size: size) / 2, y: Int(board.y + board.height * 0.34) - size / 2, size: size, color: Palette.signText)

        let figure = Int(board.height * 0.18)
        let label = gameText.string(MilestoneText.signPopulation), gap = Float(figure) * 0.4
        let labelWidth = Float(lettering.textWidth(of: label, size: figure))
        let digits = Array(Figures.count(max(0, population)))
        let widths = digits.map { $0.isNumber ? Float(lettering.textWidth(of: "0", size: figure)) + 1 : Float(lettering.textWidth(of: String($0), size: figure)) + 1 }
        var x = middle - (labelWidth + gap + widths.reduce(0, +)) / 2
        let y = board.y + board.height * 0.72 - Float(figure) / 2
        lettering.drawText(label, x: Int(x), y: Int(y), size: figure, color: Palette.signText)
        x += labelWidth + gap
        for (index, digit) in digits.enumerated() {
            draw(digit, x: x, y: y, width: widths[index], size: figure, turned: Motion.turn(digits.count - 1 - index, at: time))
            x += widths[index]
        }
    }

    // A digit coming down over the one before it, which fades as it goes.
    private static func draw(_ digit: Character, x: Float, y: Float, width: Float, size: Int, turned: Float) {
        let lettering = Interface.signTheme, way = Float(size) * 0.8
        func put(_ text: String, _ y: Float, _ alpha: Float) {
            let left = x + (width - Float(lettering.textWidth(of: text, size: size))) / 2
            lettering.drawText(text, x: Int(left.rounded()), y: Int(y.rounded()), size: size, color: Fade(Palette.skylineWindow, alpha))
        }
        if turned < 1, let number = digit.wholeNumberValue { put(String((number + 9) % 10), y + way * turned, 1 - turned) }
        put(String(digit), digit.isNumber ? y - way * (1 - turned) : y, digit.isNumber ? turned : 1)
    }

    /// A white plate under the sign, which has dropped as far as `dropped`, from 0 to 1.
    static func drawPlate(_ plate: Rectangle, dropped: Float = 1) {
        let height = plate.height * dropped
        guard height > 8 else { return }
        DrawRectangleRounded(Rectangle(x: plate.x, y: plate.y, width: plate.width, height: height), corner(6, of: plate.width, height), 8, Palette.signText)
        let edge = Rectangle(x: plate.x + 2, y: plate.y + 2, width: plate.width - 4, height: height - 4)
        DrawRectangleRoundedLinesEx(edge, corner(4, of: edge.width, edge.height), 8, 1.5, Palette.sign)
    }

    // A corner's radius as raylib takes it, so that every plate has the same, whatever its size.
    private static func corner(_ radius: Float, of width: Float, _ height: Float) -> Float { min(1, radius * 2 / max(1, min(width, height))) }

    /// Where a plate goes once it's earned.
    static func drawEmptyPlate(_ plate: Rectangle) {
        DrawRectangleRounded(plate, corner(5, of: plate.width, plate.height), 8, Palette.emptyPlate)
        let color = Fade(Palette.signText, 0.7), dash: Float = 5
        for x in stride(from: plate.x + dash, to: plate.x + plate.width - dash, by: dash * 2) {
            let width = min(dash, plate.x + plate.width - dash - x)
            for y in [plate.y, plate.y + plate.height - 1.5] { DrawRectangleRec(Rectangle(x: x, y: y, width: width, height: 1.5), color) }
        }
        for y in stride(from: plate.y + dash, to: plate.y + plate.height - dash, by: dash * 2) {
            let height = min(dash, plate.y + plate.height - dash - y)
            for x in [plate.x, plate.x + plate.width - 1.5] { DrawRectangleRec(Rectangle(x: x, y: y, width: 1.5, height: height), color) }
        }
    }

    /// The road past the sign, lit along its edge.
    static func drawRoad(_ road: Rectangle) {
        DrawRectangleRec(road, Palette.road)
        DrawRectangleRec(Rectangle(x: road.x, y: road.y, width: road.width, height: 1.5), Palette.roadEdge)
        for x in stride(from: road.x + 6, to: road.x + road.width, by: 40) {
            DrawRectangleRec(Rectangle(x: x, y: road.y + 19, width: min(22, road.x + road.width - x), height: 3), Palette.roadLine)
        }
    }

    /// A yellow car on its way in, from its left end and the road under its wheels.
    static func drawCar(x: Float, road: Float) {
        let y = road - 24
        DrawRectangleRounded(Rectangle(x: x + 2, y: y + 8, width: 52, height: 12), 0.5, 8, Palette.skylineWindow)
        DrawRectangleRounded(Rectangle(x: x + 13, y: y, width: 28, height: 14), 0.5, 8, Palette.skylineWindow)
        for window in [Rectangle(x: x + 17, y: y + 3, width: 9, height: 6), Rectangle(x: x + 29, y: y + 3, width: 8, height: 6)] {
            DrawRectangleRec(window, Palette.skylineRooftops)
        }
        for wheel: Float in [14, 43] {
            DrawCircleV(Vector2(x: x + wheel, y: road - 5), 5, Palette.wheel)
            DrawCircleV(Vector2(x: x + wheel, y: road - 5), 2, Palette.postLight)
        }
    }
}
