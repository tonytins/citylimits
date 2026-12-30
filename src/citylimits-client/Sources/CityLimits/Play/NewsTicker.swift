import CityLimitsCore
import CityLimitsText
import Raylib

/// The news ticker, after Tony Bark's mock-up in `docs/design`: a strip of news that scrolls from
/// right to left and never stops. It decides which line comes next, and its `ScrollingStrip` does
/// the rest. Lines posted to it wait their turn in a `NewsQueue`, disasters and advisories ahead of
/// headlines, and when nothing is waiting a filler line keeps it running.
///
/// A disaster takes the strip over: its lines go round in red until it's over, with only the
/// game's notices between them, and then the news goes on from where it was.
///
/// The strip runs on while the city is paused, and says so among its lines until it isn't.
@MainActor
final class NewsTicker {
    private static let fontSize = 14
    // While the city is paused, one line in this many says so, which keeps one on most screens.
    private static let pausedLineEvery = 3

    private let strip = ScrollingStrip(fontSize: NewsTicker.fontSize)
    private var queue = NewsQueue()
    /// Gives a line whenever nothing is waiting. Without one, the strip waits for news.
    var filler: (() -> NewsItem?)?
    // The lines a disaster took the strip from, where they were, while it lasts.
    private var heldBack: [ScrollingStrip.Line]?
    private var disasterLine = 0
    private var isPaused = false
    private var untilPausedLine = 0

    func post(_ item: NewsItem) { queue.post(item) }

    /// Queues a line from the game, such as a save or a warning, in amber.
    func advise(_ text: String) { queue.post(NewsItem(text, kind: .notice)) }

    /// The lines on the strip now, from left to right, leaving out those still waiting past its
    /// right edge.
    var lines: [NewsItem] { strip.itemsInView }

    /// Moves the lines on by the time a frame took, across a strip `width` wide. An empty ticker
    /// starts its first line at `startShare` of the width, so the strip isn't bare. `disasters` are
    /// the lines of the disasters under way.
    func update(_ elapsed: Float, width: Float, startShare: Float = 1, isPaused: Bool = false, disasters: [NewsItem] = []) {
        move(by: ScrollingStrip.distance(in: elapsed, width: width), width: width, startShare: startShare, isPaused: isPaused, disasters: disasters)
    }

    /// Moves the lines `pixels` to the left, as `update` does by the time.
    func move(by pixels: Float, width: Float, startShare: Float = 1, isPaused: Bool = false, disasters: [NewsItem] = []) {
        strip.move(by: pixels, width: width)
        giveWay(to: disasters)
        tellOfPause(isPaused)
        strip.fill(startShare: startShare) { nextLine(disasters) }
    }

    // A disaster clears the strip of all but red lines; when it's over, the lines it cleared come
    // back on behind the last of them.
    private func giveWay(to disasters: [NewsItem]) {
        if !disasters.isEmpty, heldBack == nil {
            heldBack = strip.remove { $0.kind != .disaster }
            disasterLine = 0
        } else if disasters.isEmpty, let back = heldBack {
            heldBack = nil
            strip.putBack(back)
        }
    }

    // The next line on says the city is paused. Once it goes on, that isn't so, and the lines that
    // say it go, wherever they are.
    private func tellOfPause(_ isPaused: Bool) {
        guard isPaused != self.isPaused else { return }
        self.isPaused = isPaused
        untilPausedLine = 0
        guard !isPaused else { return }
        let pausedLine = Self.pausedLine
        strip.remove { $0 == pausedLine }
        heldBack?.removeAll { $0.item == pausedLine }
    }

    private static var pausedLine: NewsItem { NewsItem(gameText.string(StatusText.simulationPaused), kind: .notice) }

    private func nextLine(_ disasters: [NewsItem]) -> NewsItem? {
        if isPaused {
            if untilPausedLine == 0 {
                untilPausedLine = Self.pausedLineEvery - 1
                return Self.pausedLine
            }
            untilPausedLine -= 1
        }
        guard !disasters.isEmpty else { return queue.next() ?? filler?() }
        if let urgent = queue.nextDuringDisaster() { return urgent }
        defer { disasterLine += 1 }
        return disasters[disasterLine % disasters.count]
    }

    /// Draws the strip in `bounds`, which runs the screen's width.
    func draw(in bounds: Rectangle) { strip.draw(in: bounds) }

    /// The line under `point` that opens something when clicked, on a strip drawn in `bounds`.
    func link(at point: Vector2, in bounds: Rectangle) -> NewsItem? { strip.link(at: point, in: bounds) }
}
