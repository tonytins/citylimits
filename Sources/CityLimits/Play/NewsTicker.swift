import CityLimitsCore
import CityLimitsText
import Raylib

/// The news ticker, after Tony Bark's mock-up in `docs/design`: a strip of news that scrolls from
/// right to left and never stops. Lines posted to it wait their turn in a `NewsQueue`, disasters
/// and advisories ahead of headlines, and when nothing is waiting a filler line keeps it running.
/// Each line is drawn in its kind's colour; an ordinance's or a neighbour's, in blue, can be
/// clicked.
@MainActor
final class NewsTicker {
    static let gameFontSize = 14

    // Pixels a second: slow enough to read a line as it passes.
    private static let speed: Float = 90
    // The space between one line and the next, with a dot in the middle of it.
    private static let spacing: Float = 48
    private static let dotRadius: Float = 2
    // More lines than can ever fit across a screen at once, so the list never grows.
    private static let mostShowing = 32

    private var queue = NewsQueue()
    /// Gives a line whenever nothing is waiting. Without one, the strip waits for news.
    var filler: (() -> NewsItem?)?
    private var showing: [(item: NewsItem, x: Float, width: Float)] = []
    private let fontSize: Int

    /// A ticker with text of the given size; the loading screen's is bigger than the game's.
    init(fontSize: Int = NewsTicker.gameFontSize) {
        self.fontSize = fontSize
        showing.reserveCapacity(Self.mostShowing)
    }

    func post(_ item: NewsItem) { queue.post(item) }

    /// Queues a line from the game, such as a save or a warning, in yellow.
    func advise(_ text: String) { queue.post(NewsItem(text, kind: .advisory)) }

    /// Moves the lines on by the time a frame took, across a strip `width` wide, and brings on the
    /// next line once the last is clear of the right edge. An empty ticker starts its first line
    /// at `startShare` of the width, so the strip isn't bare.
    func update(_ elapsed: Float, width: Float, startShare: Float = 1) {
        // A long frame moves the lines on at most a screen, so a stall doesn't skip the news.
        let step = min(Self.speed * max(0, elapsed.isNaN ? 0 : elapsed), width)
        for index in showing.indices { showing[index].x -= step }
        showing.removeAll { $0.x + $0.width < 0 }

        while showing.count < Self.mostShowing {
            let x: Float
            if let last = showing.last {
                x = last.x + last.width + Self.spacing
                if x > width { break }
            } else {
                x = width * min(max(startShare, 0), 1)
            }
            guard let item = queue.next() ?? filler?() else { break }
            showing.append((item, x, Float(Interface.theme.textWidth(of: item.text, size: fontSize))))
        }
    }

    /// Draws the strip in `bounds`, which runs the screen's width.
    func draw(in bounds: Rectangle) {
        let textY = Int(bounds.y + (bounds.height - Float(fontSize)) / 2)
        let middle = bounds.y + bounds.height / 2
        for line in showing {
            Interface.theme.drawText(line.item.text, x: Int(bounds.x + line.x), y: textY, size: fontSize, color: Self.color(of: line.item.kind))
            if line.item.link != nil {
                DrawRectangleV(Vector2(x: bounds.x + line.x, y: Float(textY + fontSize)), Vector2(x: line.width, y: 1), Self.color(of: line.item.kind))
            }
            DrawCircleV(Vector2(x: bounds.x + line.x + line.width + Self.spacing / 2, y: middle), Self.dotRadius, Palette.newsDot)
        }
    }

    /// The line under `point` that opens something when clicked, on a strip drawn in `bounds`.
    func link(at point: Vector2, in bounds: Rectangle) -> NewsItem? {
        guard CheckCollisionPointRec(point, bounds) else { return nil }
        let x = point.x - bounds.x
        return showing.first { $0.item.link != nil && x >= $0.x && x < $0.x + $0.width }?.item
    }

    private static func color(of kind: NewsKind) -> Color {
        switch kind {
        case .disaster: Palette.newsDisaster
        case .ordinance, .neighbour: Palette.newsOrdinance
        case .advisory: Palette.newsAdvisory
        case .headline: Palette.newsHeadline
        }
    }
}

/// What the ticker says about the city's ordinances and its neighbours.
enum CityNews {
    static func ordinance(_ news: OrdinanceNews, city: String) -> NewsItem {
        let name = news.ordinance.name
        let text = switch news.kind {
        case .petition: gameText.string(NewsText.petition, city, name)
        case .enacted: gameText.string(NewsText.enacted, name, city)
        case .repealed: gameText.string(NewsText.repealed, name, city)
        }
        return NewsItem(text, kind: .ordinance, link: news.ordinance.id)
    }

    static func neighbour(_ news: NeighbourNews, city: String) -> NewsItem {
        let name = news.neighbour.name
        let (power, money) = (Figures.count(news.power), Figures.money(news.money))
        let text = switch (news.kind, news.deal) {
        case (.offer, .cityBuys): gameText.string(NewsText.offerToSell, name, city, power, money)
        case (.offer, .citySells): gameText.string(NewsText.offerToBuy, name, power, city, money)
        case (.accepted, _): gameText.string(NewsText.dealSigned, city, name)
        case (.declined, _): gameText.string(NewsText.dealDeclined, city, name)
        case (.lapsed, _): gameText.string(NewsText.offerLapsed, name)
        case (.ended, _): gameText.string(NewsText.dealEnded, city, name)
        case (.broken, _): gameText.string(NewsText.dealBroken, city, name)
        }
        return NewsItem(text, kind: .neighbour, link: news.neighbour.side.name)
    }
}
