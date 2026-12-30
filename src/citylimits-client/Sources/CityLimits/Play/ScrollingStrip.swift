import CityLimitsCore
import Raylib

/// Lines of text that scroll from right to left, one behind the other: where each is, and how it's
/// drawn. What they say, and which comes next, is up to whoever has the strip, the news ticker or
/// the loading screen.
///
/// A line that can be clicked is underlined, and blue unless it's a disaster's; any other is in its
/// kind's colour.
@MainActor
final class ScrollingStrip {
    /// A line and where it is, in pixels from the strip's left edge.
    struct Line {
        let item: NewsItem
        var x: Float
        let width: Float
    }

    // Pixels a second: slow enough to read a line as it passes.
    nonisolated static let speed: Float = 90
    // The space between one line and the next, which is all that parts them.
    private static let spacing: Float = 40
    // More lines than can ever fit across a screen at once, so the list never grows.
    private static let mostLines = 64

    private var lines: [Line] = []
    private let fontSize: Int
    // How wide the strip was at the last move, past which lines wait their turn.
    private var width: Float = 0

    init(fontSize: Int) {
        self.fontSize = fontSize
        lines.reserveCapacity(Self.mostLines)
    }

    var isEmpty: Bool { lines.isEmpty }

    /// What's on the strip now, from left to right, leaving out lines still past its right edge.
    var itemsInView: [NewsItem] { lines.filter { $0.x < width }.map(\.item) }

    /// How far the lines go in the time a frame took: at most a strip's `width`, so a stall doesn't
    /// skip any.
    static func distance(in elapsed: Float, width: Float) -> Float { min(speed * max(0, elapsed.isNaN ? 0 : elapsed), width) }

    /// Moves the lines `pixels` to the left on a strip `width` wide, and drops those that have gone by.
    func move(by pixels: Float, width: Float) {
        self.width = width
        for index in lines.indices { lines[index].x -= pixels }
        lines.removeAll { $0.x + $0.width < 0 }
    }

    /// Brings on lines from `next` until one waits past the right edge, or there are no more. On an
    /// empty strip the first starts at `startShare` of the width.
    func fill(startShare: Float = 1, from next: () -> NewsItem?) {
        while lines.count < Self.mostLines {
            let x = behindLast ?? width * min(max(startShare, 0), 1)
            if !lines.isEmpty, x > width { break }
            guard let item = next() else { break }
            append(item, at: x)
        }
    }

    /// Puts a line right behind the last one, but no nearer than the right edge, and gives where it
    /// ends.
    func add(_ item: NewsItem) -> Float {
        let x = offscreen
        return x + append(item, at: x)
    }

    /// Takes the lines still past the right edge off the strip, and gives what they say.
    func removeWaiting() -> [NewsItem] {
        let waiting = lines.filter { $0.x >= width }.map(\.item)
        lines.removeAll { $0.x >= width }
        return waiting
    }

    /// Takes the lines `isLeaving` says off the strip, and gives them as they were.
    @discardableResult
    func remove(where isLeaving: (NewsItem) -> Bool) -> [Line] {
        let leaving = lines.filter { isLeaving($0.item) }
        lines.removeAll { isLeaving($0.item) }
        return leaving
    }

    /// Puts lines taken off back on, as far apart as they were, behind the last one and past the
    /// right edge.
    func putBack(_ taken: [Line]) {
        guard let first = taken.first else { return }
        let start = offscreen
        lines += taken.map { Line(item: $0.item, x: $0.x - first.x + start, width: $0.width) }
    }

    private var behindLast: Float? { lines.last.map { $0.x + $0.width + Self.spacing } }
    private var offscreen: Float { max(width, behindLast ?? width) }

    // Gives how wide the line is.
    @discardableResult
    private func append(_ item: NewsItem, at x: Float) -> Float {
        let textWidth = Float(Interface.theme.textWidth(of: item.text, size: fontSize))
        lines.append(Line(item: item, x: x, width: textWidth))
        return textWidth
    }

    /// Draws the strip in `bounds`, and nothing past them.
    func draw(in bounds: Rectangle) {
        let clip = Interface.scale.pixels(under: bounds)
        BeginScissorMode(Int(clip.x), Int(clip.y), Int(clip.width), Int(clip.height))
        defer { EndScissorMode() }
        let textY = Int(bounds.y + (bounds.height - Float(fontSize)) / 2)
        for line in lines {
            let color = Self.color(of: line.item)
            Interface.theme.drawText(line.item.text, x: Int(bounds.x + line.x), y: textY, size: fontSize, color: color)
            if line.item.link != nil {
                DrawRectangleV(Vector2(x: bounds.x + line.x, y: Float(textY + fontSize)), Vector2(x: line.width, y: 1), color)
            }
        }
    }

    /// The line under `point` that opens something when clicked, on a strip drawn in `bounds`.
    func link(at point: Vector2, in bounds: Rectangle) -> NewsItem? {
        guard CheckCollisionPointRec(point, bounds) else { return nil }
        let x = point.x - bounds.x
        return lines.first { $0.item.link != nil && x >= $0.x && x < $0.x + $0.width }?.item
    }

    static func color(of item: NewsItem) -> Color {
        if item.link != nil, item.kind != .disaster { return Palette.newsLink }
        return switch item.kind {
        case .disaster: Palette.newsDisaster
        case .advisory: Palette.newsAdvisory
        case .notice, .tip: Palette.newsNotice
        case .headline, .ordinance, .neighbour, .advisor: Palette.newsHeadline
        }
    }
}
