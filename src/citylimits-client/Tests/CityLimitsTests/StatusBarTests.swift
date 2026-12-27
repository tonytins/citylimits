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
        let panels = try ["timePanel", "namePanel", "fundsPanel", "demand", "populationPanel", "help"].map { try #require(bar.bounds(named: $0, at: .zero)) }
        for (left, right) in zip(panels, panels.dropFirst()) { #expect(left.x + left.width <= right.x) }
        #expect(panels[0].x >= 0 && panels[5].x + panels[5].width <= 800)
        // The demand meter is between the last tool and the four buttons at the screen's edge.
        let last = try #require(tools.bounds(named: "buildings", at: .zero))
        #expect(last.x + last.width <= panels[3].x && panels[3].x + panels[3].width <= 800 - 10 - 30 - 3 * 38)
    }
}
