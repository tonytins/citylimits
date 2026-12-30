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

    @Test func aPausedCitySaysOnlySoAndTheGamesNotices() {
        let ticker = NewsTicker()
        ticker.filler = { NewsItem("News", kind: .headline) }
        #expect(lines(3, from: ticker, isPaused: false) == ["News", "News", "News"])
        ticker.advise("Autosaved Joffburg")
        ticker.post(NewsItem("Petition", kind: .ordinance, link: "petition"))
        #expect(lines(3, from: ticker, isPaused: true) == ["Autosaved Joffburg", Self.paused, Self.paused])
        // What came up meanwhile is told once it goes on.
        #expect(lines(3, from: ticker, isPaused: false) == ["Petition", "News", "News"])
    }

    // One comes on behind the other, and nothing jumps.
    @Test func whatsOnTheStripRunsItsCourseWhenTheCityIsPaused() {
        let ticker = NewsTicker()
        for text in ["First", "Second"] { ticker.post(NewsItem(text, kind: .ordinance)) }
        // The second is still past the right edge, so it makes way.
        ticker.move(by: 0, width: 10, startShare: 0)
        ticker.move(by: 0, width: 10, isPaused: true)
        #expect(ticker.lines.map(\.text) == ["First"])
        #expect(lines(1, from: ticker, isPaused: true) == [Self.paused])
        ticker.move(by: 0, width: 10, isPaused: false)
        #expect(ticker.lines.map(\.text) == [Self.paused])
        #expect(lines(1, from: ticker, isPaused: false) == ["Second"])
    }

    @Test func aDisasterHasTheStripOnceTheCityGoesOn() {
        let ticker = NewsTicker()
        let fire = [NewsItem("Fire", kind: .disaster)]
        #expect(lines(2, from: ticker, isPaused: false, disasters: fire) == ["Fire", "Fire"])
        #expect(lines(2, from: ticker, isPaused: true, disasters: fire) == [Self.paused, Self.paused])
        #expect(lines(2, from: ticker, isPaused: false, disasters: fire) == ["Fire", "Fire"])
    }

    @Test func aDisasterComesOnBehindTheNewsAndTheNewsBehindIt() {
        let ticker = NewsTicker()
        let fire = [NewsItem("Fire", kind: .disaster)]
        for text in ["First", "Second"] { ticker.post(NewsItem(text, kind: .ordinance)) }
        ticker.move(by: 0, width: 10, startShare: 0)
        ticker.move(by: 0, width: 10, disasters: fire)
        #expect(ticker.lines.map(\.text) == ["First"])
        #expect(lines(2, from: ticker, isPaused: false, disasters: fire) == ["Fire", "Fire"])
        ticker.move(by: 0, width: 10)
        #expect(ticker.lines.map(\.text) == ["Fire"])
        #expect(lines(1, from: ticker, isPaused: false) == ["Second"])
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
