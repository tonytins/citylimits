import CityLimitsCore
import CityLimitsText
import Raylib

/// The news ticker, after Tony Bark's mock-up in `docs/design`: a strip of news that scrolls from
/// right to left and never stops. It decides which line comes next, and its `ScrollingStrip` does
/// the rest. Lines posted to it wait their turn in a `NewsQueue`, disasters and advisories ahead of
/// headlines, and when nothing is waiting a filler line keeps it running.
///
/// A disaster takes the strip over: its lines go round in red until it's over, with only the
/// game's notices between them.
///
/// While the city is paused, that's all it says, but for the game's own notices, and the news waits.
/// One comes on behind the other, at the strip's one pace: what's happening changes what the ticker
/// says and never how fast it goes, since it runs on the player's time.
@MainActor
final class NewsTicker {
    private static let fontSize = 14

    private enum Holder { case news, disaster, pause }

    private let strip = ScrollingStrip(fontSize: NewsTicker.fontSize)
    private var queue = NewsQueue()
    /// Gives a line whenever nothing is waiting. Without one, the strip waits for news.
    var filler: (() -> NewsItem?)?
    private var disasterLine = 0
    // Whose the strip was at the last move.
    private var holder = Holder.news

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
        // A disaster has the strip once the city goes on.
        let now: Holder = isPaused ? .pause : disasters.isEmpty ? .news : .disaster
        if now != holder {
            holder = now
            disasterLine = 0
            changeOver()
        }
        strip.fill(startShare: startShare) { nextLine(disasters) }
    }

    // What's on the strip runs its course, and what was about to come on makes way. It's told later,
    // unless it's only so for now.
    private func changeOver() {
        let pausedLine = Self.pausedLine
        for item in strip.removeWaiting() where item != pausedLine && item.kind != .disaster { queue.post(item) }
    }

    private static var pausedLine: NewsItem { NewsItem(gameText.string(StatusText.simulationPaused), kind: .notice) }

    private func nextLine(_ disasters: [NewsItem]) -> NewsItem? {
        switch holder {
        case .pause: return queue.nextNotice() ?? Self.pausedLine
        case .news: return queue.next() ?? filler?()
        case .disaster:
            if let urgent = queue.nextDuringDisaster() { return urgent }
            defer { disasterLine += 1 }
            return disasters[disasterLine % disasters.count]
        }
    }

    /// Draws the strip in `bounds`.
    func draw(in bounds: Rectangle) { strip.draw(in: bounds) }

    /// The line under `point` that opens something when clicked, on a strip drawn in `bounds`.
    func link(at point: Vector2, in bounds: Rectangle) -> NewsItem? { strip.link(at: point, in: bounds) }
}
