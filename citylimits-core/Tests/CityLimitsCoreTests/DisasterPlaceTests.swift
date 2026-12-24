import Testing

@testable import CityLimitsCore

/// Where a disaster is, for its line on the news ticker to go to.
struct DisasterPlaceTests {
    // Strikes a town, and gives each message of a disaster with the place told of just before it.
    private static func strike(_ disaster: Disaster, _ city: CitySimulation) -> [(message: CityMessage, place: (x: Int, y: Int)?)] {
        var heard: [(message: CityMessage, place: (x: Int, y: Int)?)] = []
        var struck: (CityMessage, Int, Int)?
        city.onEvent = {
            switch $0 {
            case .struck(let message, let x, let y): struck = (message, x, y)
            case .message(let message) where message.isDisaster:
                heard.append((message, struck.flatMap { $0.0 == message ? ($0.1, $0.2) : nil }))
                struck = nil
            default: break
            }
        }
        city.strike(disaster)
        city.onEvent = nil
        return heard
    }

    private static func town() -> CitySimulation {
        let city = SimulationParityTests.scriptedPort()
        city.run(steps: CityCalendar.stepsPerYear)
        return city
    }

    @Test(arguments: Disaster.allCases)
    func whatStrikesHasAPlaceOnTheMap(disaster: Disaster) {
        let city = Self.town()
        for (message, struck) in Self.strike(disaster, city) {
            let place = city.place(of: message, struckAt: struck)
            #expect(place.map { city.map.contains($0.x, $0.y) } == true, "\(message)")
        }
    }

    @Test func aFireIsTheOneBurningNearestToWhereItStruck() throws {
        let city = Self.town()
        let struck = try #require(Self.strike(.fire, city).first?.place)
        #expect(city.hazards.fires.isOn(struck.x, struck.y))
        #expect(try #require(city.place(of: .fireReported, struckAt: struck)) == struck)
        // Every other tile burning is as far or further from a corner, whatever set it.
        let nearest = try #require(city.place(of: .fireReported, struckAt: (0, 0)))
        for y in 0..<city.map.height {
            for x in 0..<city.map.width where city.hazards.fires.isOn(x, y) {
                #expect(x * x + y * y >= nearest.x * nearest.x + nearest.y * nearest.y)
            }
        }
    }

    @Test func aMonsterIsWhereItHasGotTo() throws {
        let city = Self.town()
        city.strike(.monster)
        let monster = try #require(city.menaces.monster)
        let place = try #require(city.place(of: .monsterReported, struckAt: nil))
        #expect(place == (min(max(monster.x / 16, 0), city.map.width - 1), min(max(monster.y / 16, 0), city.map.height - 1)))
    }

    @Test func oneThatIsOverIsWhereItStruck() {
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 5, funds: 100)
        #expect(city.place(of: .fireReported, struckAt: (3, 4)).map { $0 == (3, 4) } == true)
        #expect(city.place(of: .tornadoReported, struckAt: (3, 4)).map { $0 == (3, 4) } == true)
        #expect(city.place(of: .earthquakeReported, struckAt: nil) == nil)
    }
}
