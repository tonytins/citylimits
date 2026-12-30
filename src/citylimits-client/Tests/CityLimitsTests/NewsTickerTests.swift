import CityLimitsCore
import CityLimitsText
import Testing

@testable import CityLimits

@MainActor
struct NewsTickerTests {
    private static let paused = gameText.string(StatusText.simulationPaused)

    // Moves the ticker on until `count` more lines have come on, and gives them.
    private func lines(_ count: Int, from ticker: NewsTicker, isPaused: Bool, disasters: [NewsItem] = []) -> [String] {
        var texts: [String] = []
        for _ in 0..<count {
            // A screen's width at a time, on a strip too narrow for a second line.
            ticker.move(by: 10_000, width: 10, isPaused: isPaused, disasters: disasters)
            ticker.move(by: 1, width: 10, isPaused: isPaused, disasters: disasters)
            texts += ticker.lines.map(\.text)
        }
        return texts
    }

    @Test func theNewsRunsOnWhilePausedAndSaysSo() {
        let ticker = NewsTicker()
        ticker.filler = { NewsItem("News", kind: .headline) }
        #expect(lines(3, from: ticker, isPaused: false) == ["News", "News", "News"])
        ticker.advise("Autosaved Joffburg")
        #expect(lines(4, from: ticker, isPaused: true) == [Self.paused, "Autosaved Joffburg", "News", Self.paused])
        ticker.move(by: 0, width: 10, isPaused: false)
        #expect(!ticker.lines.map(\.text).contains(Self.paused))
        #expect(lines(4, from: ticker, isPaused: false) == ["News", "News", "News", "News"])
    }

    @Test func aDisasterKeepsTheStripWhilePaused() {
        let ticker = NewsTicker()
        ticker.filler = { NewsItem("News", kind: .headline) }
        let fire = [NewsItem("Fire", kind: .disaster)]
        #expect(lines(4, from: ticker, isPaused: true, disasters: fire) == [Self.paused, "Fire", "Fire", Self.paused])
    }

    @Test func theNewsADisasterClearedComesBackAfterIt() {
        let ticker = NewsTicker()
        ticker.post(NewsItem("News", kind: .headline))
        ticker.move(by: 0, width: 10, startShare: 0)
        #expect(ticker.lines.map(\.text) == ["News"])
        ticker.move(by: 0, width: 10, startShare: 0, disasters: [NewsItem("Fire", kind: .disaster)])
        #expect(ticker.lines.map(\.text) == ["Fire"])
        #expect(lines(1, from: ticker, isPaused: false) == ["News"])
    }

    @Test func aDisasterWithAPlaceCanBeClickedAndStaysRed() {
        let words = gameText.ticker()
        let fire = CityNews.disaster(.fireReported, words, hasPlace: true)
        #expect(fire.link.flatMap(CityMessage.init(rawValue:)) == .fireReported)
        #expect(CityNews.disaster(.fireReported, words, hasPlace: false).link == nil)
        let (red, blue) = (ScrollingStrip.color(of: fire), ScrollingStrip.color(of: NewsItem("Deal", kind: .neighbour, link: "deal")))
        #expect(red.r == Palette.newsDisaster.r && red.b == Palette.newsDisaster.b)
        #expect(blue.r == Palette.newsLink.r && blue.b == Palette.newsLink.b)
    }

    @Test func aBadYearAgainIsNewsThatOpensTheBudget() {
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 100)
        var year = city.budgetOutlook().yearEnd
        #expect(CityNews.budget(year, city: "Joffburg") == nil)
        (year.taxIncome, year.roadFunded) = (100, 400)
        let overspent = CityNews.budget(year, city: "Joffburg")
        #expect(overspent?.link == CityNews.budgetLink && overspent?.text.contains("$300") == true)
        // A missed payment has news of its own.
        year.loanMissed = 10
        #expect(CityNews.budget(year, city: "Joffburg") == nil)
        year.cut = true
        #expect(CityNews.budget(year, city: "Joffburg")?.text.contains("Joffburg") == true)
    }
}
