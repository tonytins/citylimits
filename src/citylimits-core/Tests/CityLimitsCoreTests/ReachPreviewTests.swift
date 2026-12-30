import Testing

@testable import CityLimitsCore

/// What the map shows a building would reach is what it does once it stands.
struct ReachPreviewTests {
    // Fifteen developed zones of residents in a row, one to a block of a station's cover, and nothing else.
    private static func row(_ definitions: CityDefinitions = .base.withoutGameLocks) -> CitySimulation {
        let map = TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000))
        let city = CitySimulation(map: map, seed: 1, definitions: definitions)
        city.perform(.setFunds(1_000_000))
        for column in 0..<15 {
            let x = column * 8 + 2
            city.perform(.build(BuildStroke(.zoneResidential, x, 50)))
            let center = city.map[x, 50]
            city.map.setState(x, 50, TileState(center.kind, center.use, development: 1, zonePart: center.zonePart))
        }
        return city
    }

    private static func mod(_ xml: String) throws -> CityDefinitions {
        try CityDefinitions.base.applying([SpecFile("test.xml", "<definitions version=\"1\">\(xml)</definitions>")])
    }

    // Runs the city until its maps are worked out again, with the power it was given.
    private static func count(_ city: CitySimulation) { city.run(steps: CityCalendar.stepsPerCount * 2) }

    @Test(arguments: [(BuildAction.fireStation, CoveringService.fire), (.policeStation, .police)])
    func aStationReachesWhatItsPreviewSays(action: BuildAction, service: CoveringService) throws {
        let city = Self.row(), stroke = BuildStroke(action, 61, 54)
        let preview = try #require(city.reachIfBuilt(stroke))
        #expect(preview.cover == .init(service: service, percentNow: 0, percent: 33) && preview.changes.isEmpty && !preview.isUnwelcome)
        #expect(preview.blockSize == 8 && preview.columns == 15 && !preview.blocks.contains(.reached))
        #expect(city.cover(of: service) == 0, "asking builds nothing")

        #expect(city.perform(.build(stroke)).wasTaken)
        city.perform(.build(BuildStroke(.road, 59, 54)))
        city.perform(.build(BuildStroke(.nuclearPowerPlant, 64, 54)))
        city.tracePowerNow()
        #expect(city.cover(of: service) == 33)
        // Another beside it reaches nobody new.
        let second = try #require(city.reachIfBuilt(BuildStroke(action, 61, 58)))
        #expect(second.cover == .init(service: service, percentNow: 33, percent: 33))
        #expect(second.blocks[6 * 15 + 7] == .reached)
        Self.count(city)
        let covers = service == .fire ? city.services.fireCoverage : city.services.policeCoverage
        for block in preview.blocks.indices {
            #expect((covers(block % 15 * 8, block / 15 * 8) >= CityReach.reachesFrom) == (preview.blocks[block] == .gained))
        }
    }

    @Test func aStationsFundingCounts() {
        let city = Self.row()
        city.perform(.setFunding(roads: 100, fire: 50, police: 100))
        #expect(city.reachIfBuilt(BuildStroke(.fireStation, 61, 54))?.cover?.percent == 16)
        #expect(city.reachIfBuilt(BuildStroke(.policeStation, 61, 54))?.cover?.percent == 33)
    }

    @Test(arguments: [BuildAction.coalPowerPlant, .seaport, .airport])
    func smokeSpreadsWhereItsPreviewSays(action: BuildAction) throws {
        let city = Self.row(), stroke = BuildStroke(action, 61, 54)
        let preview = try #require(city.reachIfBuilt(stroke))
        #expect(preview.cover == nil && preview.isUnwelcome && preview.blockSize == 2 && preview.columns == 60)
        #expect(preview.changes.first?.effect == .pollution && preview.changes.first?.rises == true)
        #expect(preview.changes.dropFirst().map(\.effect) == (action == .coalPowerPlant ? [] : [.landValue]))
        #expect(preview.changes.first.map { $0.percent > 0 && $0.percent < 50 } == true)

        #expect(city.perform(.build(stroke)).wasTaken)
        Self.count(city)
        for block in preview.blocks.indices {
            #expect((city.maps.pollution(block % 60 * 2, block / 60 * 2) > 0) == (preview.blocks[block] == .gained))
        }
    }

    @Test func aStadiumIsWelcomeAndTheRestDoNothing() throws {
        let city = Self.row()
        let stadium = try #require(city.reachIfBuilt(BuildStroke(.stadium, 61, 54)))
        #expect(stadium.changes.map(\.effect) == [.landValue] && stadium.changes[0].rises && !stadium.isUnwelcome)
        #expect(stadium.blocks.contains(.gained))
        for action in BuildAction.allCases where ![.coalPowerPlant, .seaport, .airport, .stadium, .fireStation, .policeStation].contains(action) {
            #expect(city.reachIfBuilt(BuildStroke(action, 61, 54)) == nil)
        }
        for action in BuildAction.allCases {
            #expect(city.reachIfBuilt(BuildStroke(action, -1, 5)) == nil && city.reachIfBuilt(BuildStroke(action, 5, .max)) == nil)
        }
        // At the map's corner, where some of its tiles are off it.
        #expect(city.reachIfBuilt(BuildStroke(.airport, 119, 99)) != nil && city.reachIfBuilt(BuildStroke(.coalPowerPlant, 0, 0)) != nil)
    }

    @Test func aModsBuildingShowsItsServiceOrWhatItChangesMost() throws {
        let city = Self.row(try Self.mod(#"""
            <publicService id="education" name="Education"/>
            <building id="school" on="hospital" name="School" price="500"><provides service="education"/>
              <influences><influence effect="landValue" strength="100" reach="1"/></influences></building>
            <building id="garden" on="hospital" name="Garden" price="1"><influences>
              <influence effect="landValue" strength="50" reach="1"/><influence effect="pollution" strength="-50" reach="1"/>
            </influences></building>
            """#))
        let school = try #require(city.reachIfBuilt(BuildStroke(.building, 61, 54, type: "school")))
        #expect(school.cover?.service == .publicService("education") && school.changes.map(\.effect) == [.landValue] && !school.isUnwelcome)
        let garden = try #require(city.reachIfBuilt(BuildStroke(.building, 61, 54, type: "garden")))
        #expect(garden.cover == nil && garden.changes.map(\.effect) == [.pollution, .landValue] && garden.changes.map(\.rises) == [false, true])
        #expect(!garden.isUnwelcome && garden.changes.allSatisfy { !$0.isUnwelcome })
        // TPaw's warehouse brings crime and smoke.
        let warehouse = try #require(city.reachIfBuilt(BuildStroke(.building, 61, 54, type: "tpaw-warehouse")))
        #expect(warehouse.changes.map(\.effect) == [.pollution, .crime] && warehouse.isUnwelcome)
        // Without funding, a service's building does nothing.
        city.perform(.setPublicServiceFunding("education", 0))
        let unpaid = try #require(city.reachIfBuilt(BuildStroke(.building, 61, 54, type: "school")))
        #expect(unpaid.changes.isEmpty && unpaid.cover?.percent == 0)
    }
}
