import CityLimitsCore
import Raylib
import Testing

@testable import CityLimits

struct OrdinanceLevelsTests {
    // As tall as the city panel's, with its ten rows and as many levels as there can be.
    @Test func theLevelsOfAnyRowStayInTheWindow() {
        for row in 0..<10 {
            let button = Rectangle(x: 318, y: Float(21 + 22 * row), width: 156, height: 20)
            for count in 2...SpecFormat.maxOrdinanceLevels {
                let height = Float(count * 38 + 8)
                let top = CityPanelWindow.levelsTop(under: button, height: height, in: 300)
                #expect(top >= 0 && top + height <= 300, "row \(row), \(count) levels")
            }
        }
        #expect(CityPanelWindow.levelsTop(under: Rectangle(x: 0, y: 21, width: 1, height: 20), height: 122, in: 300) == 42)
        #expect(CityPanelWindow.levelsTop(under: Rectangle(x: 0, y: 219, width: 1, height: 20), height: 122, in: 300) == 96)
    }

    @Test func aMoveIsNewsOfTheMayor() {
        let city = CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1)
        var items: [NewsItem] = []
        city.onEvent = { if case .ordinance(let news) = $0 { items.append(CityNews.ordinance(news, mayor: "Mayor Ann")) } }
        city.perform(.setOrdinance("neighbourhoodWatch", enacted: true))
        city.perform(.setOrdinanceLevel("neighbourhoodWatch", "roundTheClock"))
        #expect(items.last?.text == "Mayor Ann Moves Neighbourhood Watch To Round The Clock" && items.last?.link == "neighbourhoodWatch")
    }
}
