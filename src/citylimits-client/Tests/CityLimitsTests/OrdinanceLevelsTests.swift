import CityLimitsCore
import Testing

@testable import CityLimits

struct OrdinanceLevelsTests {
    @Test func aMoveIsNewsOfTheMayor() {
        let city = CitySimulation(map: TileMap(width: 16, height: 16, terrain: Array(repeating: .grass, count: 256)), seed: 1)
        var items: [NewsItem] = []
        city.onEvent = { if case .ordinance(let news) = $0 { items.append(CityNews.ordinance(news, mayor: "Mayor Ann")) } }
        city.perform(.setOrdinance("neighbourhoodWatch", enacted: true))
        city.perform(.setOrdinanceLevel("neighbourhoodWatch", "roundTheClock"))
        #expect(items.last?.text == "Mayor Ann Moves Neighbourhood Watch To Round The Clock" && items.last?.link == "neighbourhoodWatch")
    }
}
