import Raylib
import Testing

@testable import CityLimits

/// Where hover text goes: near what it's about, and on the screen.
struct HoverTextTests {
    private static let size = Vector2(x: 100, y: 24)
    private let placing = HoverText.Placing(screenWidth: 800)

    @Test func itsBelowThePointerUnlessAnEdgeIsNear() {
        let middle = placing.beside(Vector2(x: 300, y: 200), size: Self.size, bottom: 500)
        #expect(middle.x == 316 && middle.y == 216)
        let corner = placing.beside(Vector2(x: 790, y: 490), size: Self.size, bottom: 500)
        #expect(corner.x + Self.size.x < 790 && corner.y + Self.size.y < 490)
    }

    @Test(arguments: [Float(0), 400, 770])
    func itsOverAControlAndOnTheScreen(x: Float) {
        let place = placing.over(Rectangle(x: x, y: 516, width: 30, height: 30), size: Self.size, top: 512)
        #expect(place.x >= 0 && place.x + Self.size.x <= 800)
        #expect(place.y + Self.size.y < 512)
        if x == 400 { #expect(place.x + Self.size.x / 2 == 415) }
    }
}
