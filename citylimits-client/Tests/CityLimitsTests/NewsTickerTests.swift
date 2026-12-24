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
}
