import CityLimitsCore
import CityLimitsText
import Raylib
import Testing

@testable import CityLimits

/// What the player sees of what the city can unlock.
@MainActor
struct MilestoneTests {
    private static func city(people: Int = 0) throws -> CitySimulation {
        let definitions = try CityDefinitions.base.applying([SpecFile("unlocks.xml", """
            <definitions version="1">
              <building id="tower" on="hospital" name="Clock tower" price="400" money="-20"><unlock when="population" above="4999" months="12" plate="A Quiet Year"/></building>
              <building id="gift" on="hospital" name="Gift"><unlock when="population" above="99"/></building>
              <facility id="stadium"><unlock when="population" above="7999"/></facility><facility id="airport"><unlock when="population" above="12000"/></facility>
            </definitions>
            """)])
        return CitySimulation(map: TileMap(width: 20, height: 20, terrain: Array(repeating: .grass, count: 400)), seed: 1, definitions: definitions)
    }

    @Test func whatsUnlockedIsFoundByItsName() throws {
        let definitions = try Self.city().definitions
        for name in definitions.unlockNames { #expect(PaletteTool.unlocked(by: name, definitions)?.unlockName == name, "\(name)") }
        #expect(PaletteTool.unlocked(by: "Road", definitions) == nil && PaletteTool.unlocked(by: "nowhere", definitions) == nil)
        let gift = try #require(definitions.building("gift"))
        #expect(PaletteTool(offered: gift).unlockName == nil && PaletteTool(.road).unlockName == nil && PaletteTool(.query).unlockName == nil)
    }

    @Test func itsCostIsSaidInALine() throws {
        let definitions = try Self.city().definitions
        func costs(_ name: String) -> String? { PaletteTool.unlocked(by: name, definitions)?.costs(definitions) }
        #expect(costs("tower") == "$400 to build, $20 a year" && costs("gift") == "Only in a deal")
        #expect(costs("Airport")?.hasPrefix(Figures.money(definitions.cost(of: .airport)) + " to build") == true)
    }

    @Test func aRewardIsFreeUntilItStands() throws {
        let definitions = try CityDefinitions.base.applying([SpecFile("unlocks.xml", """
            <definitions version="1">
              <building id="college" on="hospital" name="College" price="1200" money="-250"><unlock when="funds" above="0" reward="true"/></building>
              <building id="mint" on="hospital" name="Mint" money="90"><unlock when="funds" above="0" reward="true"/></building>
            </definitions>
            """)])
        let college = try #require(PaletteTool.unlocked(by: "college", definitions)), mint = try #require(PaletteTool.unlocked(by: "mint", definitions))
        #expect(college.costs(definitions) == "Free, $250 a year" && mint.costs(definitions) == "Free, makes $90 a year")
        #expect(college.price(definitions) == gameText.string(ToolText.free) && ToolGroup.buildings.tools(definitions).contains(mint))
        let city = CitySimulation(map: TileMap(width: 20, height: 20, terrain: Array(repeating: .grass, count: 400)), seed: 1, definitions: definitions)
        #expect(city.perform(.unlock("college")) == .done && !city.hasReward("college"))
        #expect(city.perform(.build(BuildStroke(.building, 5, 5, type: "college"))).wasTaken && city.hasReward("college"))
        let cards = MilestonesWindow.cards(of: city)
        #expect(cards.map(\.isPlaced) == [false, true] && cards.map(\.progress.name) == ["mint", "college"])
        #expect(CityNews.grew(to: 2000, money: 500, city: "Joffburg").text == "Joffburg Reaches 2,000 People; City Receives $500")
    }

    @Test func aLockedToolSaysWhatItTakes() throws {
        let city = try Self.city()
        let progress = try #require(city.unlockProgress(of: "tower"))
        #expect(gameText.lockedLines(progress, name: "Clock Tower", in: city.definitions) == [
            "Clock Tower unlocks with:", "5,000 people or more, 0 so far", "For 12 months in a row, 0 so far",
        ])
    }

    @Test func theNextMilestoneIsTheNearestStillLocked() throws {
        let city = try Self.city()
        #expect(city.nextMilestone.map(gameText.milestone) == "Next: Gift, at 100 people")
        #expect(city.perform(.unlock("gift")) == .done && city.perform(.unlock("Stadium")) == .done)
        #expect(city.nextMilestone.map(gameText.milestone) == "Next: Airport, at 12,000 people")
        #expect(city.perform(.unlock("Airport")) == .done && city.nextMilestone == nil)
    }

    @Test func theHeadlineNamesWhatsUnlocked() throws {
        let city = try Self.city()
        let growth = CityNews.unlocked(["Stadium", "Airport"], in: city, reached: 12_000, opensSign: true)
        #expect(growth?.text == "\(city.name) Reaches 12,000 People; Stadium And Airport Approved" && growth?.link == "unlocked:Stadium Airport")
        let other = CityNews.unlocked(["tower"], in: city, reached: nil, opensSign: false)
        #expect(other?.text == "Clock Tower Approved In \(city.name)" && other?.link == nil)
        #expect(CityNews.unlocked(["gone"], in: city, reached: nil, opensSign: true) == nil)
        // The town is empty, so what a cheat unlocks doesn't say it has grown.
        #expect(city.milestone(among: ["Stadium", "tower"]) == nil)
    }

    @Test func cardsPutWhatsEarnedLast() throws {
        let city = try Self.city()
        #expect(city.perform(.unlock("gift")) == .done)
        let cards = MilestonesWindow.cards(of: city)
        #expect(cards.map(\.progress.name) == ["Stadium", "Airport", "tower", "gift"])
        #expect(cards[2].needs.count == 2 && cards[2].met == [false, false] && cards[2].standing.count == 2 && cards[2].height > cards[0].height)
        for card in cards { #expect(card.height >= card.picture.y + card.picture.height) }
    }

    @Test func theDocumentHasEveryPlaceTheWindowFills() throws {
        let view = Interface.view("milestones", fallbackSize: Vector2(x: 0, y: 0))
        for place in 0..<MilestonesWindow.places {
            for part in MilestonesWindow.parts { #expect(view.bounds(named: "\(part)\(place)", at: .zero) != nil, "\(part)\(place)") }
        }
    }

    @Test func platesThatDontFitAreCounted() {
        #expect(SignWindow.plates(["a", "b", "c"]) == ["a", "b", "c"])
        #expect(SignWindow.plates(["a", "b", "c", "d", "e"]) == ["a", "b", "And 3 More"])
    }

    @Test func theSignIsStillOnceItsUp() {
        typealias Motion = TownSign.Motion
        for place in 0..<8 { #expect(Motion.turn(place, at: Motion.end) == 1) }
        for index in 0..<3 { #expect(Motion.drop(index, at: Motion.end) == 1 && Motion.drop(index, at: 0) == 0) }
        #expect(Motion.drive(at: Motion.end) == 1 && Motion.turn(0, at: 0) == 0 && Motion.turn(0, at: .nan) == 1)
    }
}
