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
              <facility id="seaport"><unlock when="always"/></facility>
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
        let cards = MilestonesDrawer.cards(of: city)
        #expect(cards.first { $0.name == "mint" }?.isPlaced == false && cards.first { $0.name == "college" }?.isPlaced == true)
        let grant = CityNews.granted(1200, city: "Joffburg")
        #expect(grant.text == "Joffburg Awarded $1,200 Grant After Year Of Few Complaints" && grant.link == CityNews.budgetLink)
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

    @Test func whatWasJustEarnedComesFirstAndTheRestThatsEarnedLast() throws {
        let city = try Self.city()
        #expect(city.perform(.unlock("gift")) == .done && city.perform(.unlock("Stadium")) == .done)
        #expect(MilestonesDrawer.cards(of: city).map(\.name) == ["Airport", "tower", "gift", "Stadium"])
        // One that isn't earned, or isn't there, is no news.
        let cards = MilestonesDrawer.cards(of: city, fresh: ["gift", "tower", "gone"])
        #expect(cards.map(\.name) == ["gift", "Airport", "tower", "Stadium"])
        #expect(cards[2].needs.count == 2 && cards[2].met == [false, false] && cards[2].standing.count == 2)
    }

    @Test func anOpenPlateHasRoomForAllItSays() throws {
        let city = try Self.city()
        #expect(city.perform(.unlock("gift")) == .done)
        for var card in MilestonesDrawer.cards(of: city) {
            let closed = card.height
            card.isOpen = true
            #expect(card.height > closed && card.height >= card.picture.y + card.picture.height)
            #expect(card.progress.isEarned || card.height >= card.barTop + 4 && card.barTop >= card.needsTop + 18)
            (card.plateLines, card.canBuild) = (2, true)
            #expect(!card.progress.isEarned || card.height >= card.costTop + 22 + 28)
        }
    }

    @Test func aClosedPlateSaysHowFarAlongTheCityIs() throws {
        let city = try Self.city()
        func summary(_ name: String) throws -> String { gameText.summary(try #require(city.unlockProgress(of: name))) }
        #expect(try summary("Stadium") == "0 of 8,000" && summary("tower") == "0 of 12 months")
    }

    @Test func theDocumentHasEveryPlaceTheDrawerFills() throws {
        let view = Interface.view("milestones", fallbackSize: Vector2(x: 0, y: 0))
        for place in 0..<MilestonesDrawer.places {
            for part in MilestonesDrawer.parts { #expect(view.bounds(named: "\(part)\(place)", at: .zero) != nil, "\(part)\(place)") }
        }
        #expect(view.bounds(named: "page", at: .zero) != nil && view.bounds(named: "board", at: .zero) != nil)
    }

    @Test func aPlatesWordsAreBrokenBetweenThem() {
        func lines(_ words: String) -> Int { MilestonesDrawer.lines(of: words, in: 10) { Float($0.count) } }
        #expect(lines("A Quiet") == 1 && lines("A Quiet Year") == 2 && lines("Extraordinarily") == 1 && lines("") == 1)
    }

    @Test func theSignIsStillOnceItsUp() {
        typealias Motion = TownSign.Motion
        for place in 0..<8 { #expect(Motion.turn(place, at: Motion.end) == 1) }
        for index in 0..<3 { #expect(Motion.drop(index, at: Motion.end) == 1 && Motion.drop(index, at: 0) == 0) }
        #expect(Motion.drive(at: Motion.end) == 1 && Motion.turn(0, at: 0) == 0 && Motion.turn(0, at: .nan) == 1)
    }
}
