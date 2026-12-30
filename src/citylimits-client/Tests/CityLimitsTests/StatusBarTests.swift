import CityLimitsCore
import Raylib
import Testing

@testable import CityLimits

@MainActor
struct StatusBarTests {
    @Test func theFaceFollowsTheRating() {
        let moods: [(Int, Mood)] = [
            (100, .delighted), (50, .delighted), (49, .pleased), (10, .pleased), (9, .indifferent), (0, .indifferent),
            (-9, .indifferent), (-10, .displeased), (-49, .displeased), (-50, .angry), (-100, .angry),
        ]
        for (rating, mood) in moods { #expect(Mood(rating: rating) == mood, "\(rating)") }
    }

    // In the smallest window, which the document is laid out for.
    @Test func nothingOnTheBarOverlaps() throws {
        let bar = Interface.view("status", fallbackSize: Vector2(x: 0, y: 0)), tools = Interface.view("tools", fallbackSize: Vector2(x: 0, y: 0))
        let rows = [["ticker", "pause", "play", "demand", "help"], ["rating", "cityName", "population", "funds", "balance", "date", "speeds", "demand", "help"]]
        for row in rows {
            let places = try row.map { try #require(bar.bounds(named: $0, at: .zero)) }
            for (left, right) in zip(places, places.dropFirst()) { #expect(left.x + left.width <= right.x) }
            #expect(places[0].x >= 0 && places[places.count - 1].x + places[places.count - 1].width <= 800)
        }
        let (news, info) = (try #require(bar.bounds(named: "ticker", at: .zero)), try #require(bar.bounds(named: "infoPanel", at: .zero)))
        #expect(news.y + news.height <= info.y && info.y + info.height <= StatusBar.height)
        // The tools straddle the bar's top edge.
        let tool = try #require(tools.bounds(named: "query", at: .zero))
        #expect(tool.height / 2 <= news.y)
        // The camera is on the bar, over Help and beside the demand meter.
        let (camera, help, demand) = (try #require(tools.bounds(named: "camera", at: .zero)), try #require(bar.bounds(named: "help", at: .zero)), try #require(bar.bounds(named: "demand", at: .zero)))
        let rise = ToolStrip.rise
        #expect(camera.x == help.x && camera.y - rise >= news.y && camera.y - rise + camera.height <= help.y && demand.x + demand.width <= camera.x)
    }
}
