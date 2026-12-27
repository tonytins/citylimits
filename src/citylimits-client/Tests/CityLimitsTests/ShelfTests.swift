import CityLimitsCore
import Raylib
import Testing

@testable import CityLimits

/// The building shelf: what's on it, under which tab, where it goes, and that it fits.
@MainActor
struct ShelfTests {
    private static let definitions = try! CityDefinitions.base.applying([SpecFile("civic.xml", """
        <definitions version="1">
          <publicService id="education" name="Education"/><publicService id="health" name="Health"/><publicService id="magic" name="Magic"/>
          <building id="statue" on="hospital" name="Statue" price="50"/>
          <building id="clinic" on="hospital" name="Clinic" price="400"><provides service="health"/></building>
          <building id="school" on="hospital" name="School" price="500" money="-100"><provides service="education"/></building>
          <building id="gift" on="hospital" name="Gift"><provides service="magic"/></building>
          <building id="library" on="hospital" name="Library" price="0"><provides service="education"/></building>
          <building id="windmill" on="smallBuilding" name="Windmill" price="90" power="30"/>
          <building id="dynamo" on="hospital" name="Dynamo" power="30"/>
          <building id="bench" on="smallBuilding" name="Bench" price="5"/>
          <building id="arch" on="hospital" name="Arch"><unlock when="population" above="5000" reward="true"/></building>
          <building id="college" on="hospital" name="College"><provides service="education"/><unlock when="population" above="5000" reward="true"/></building>
        </definitions>
        """)])

    private static func tools(under tab: ShelfTab, _ definitions: CityDefinitions = definitions) -> [String]? {
        ShelfTab.all(in: definitions).first { $0.tab == tab }?.tools.map(\.snapshotName)
    }

    @Test func eachBuildingIsUnderItsKind() {
        let tabs = ShelfTab.all(in: Self.definitions)
        // Magic has only a building that comes with a deal, so there's nothing to put under it.
        #expect(tabs.map(\.tab) == [.all, .power, .safety, .service("education"), .service("health"), .leisure, .ports, .landmarks, .other])
        #expect(Self.tools(under: .service("education")) == ["school", "library", "college"] && Self.tools(under: .service("health")) == ["clinic"])
        #expect(Self.tools(under: .landmarks) == ["arch"] && Self.tools(under: .other) == ["statue", "bench"])
        #expect(Self.tools(under: .leisure) == ["park", "stadium"] && Self.tools(under: .ports) == ["seaport", "airport"])
    }

    // Under All and one other, so none is lost or listed twice.
    @Test func everyBuildingIsUnderAllAndOneOther() {
        for definitions in [CityDefinitions.base, Self.definitions] {
            let tabs = ShelfTab.all(in: definitions), every = ToolGroup.buildings.tools(definitions)
            #expect(Set(tabs[0].tools) == Set(every) && tabs[0].tools.count == every.count)
            #expect(tabs.dropFirst().flatMap(\.tools) == tabs[0].tools && tabs.allSatisfy { !$0.tools.isEmpty })
        }
    }

    // The game's own come first, and a small one is placed by dragging.
    @Test func whatMakesPowerIsWithThePowerPlants() throws {
        let power = try #require(ShelfTab.all(in: Self.definitions).first { $0.tab == .power }).tools
        #expect(power.map(\.snapshotName) == ["coalPowerPlant", "nuclearPowerPlant", "solar-panel", "windmill"])
        #expect(power.allSatisfy { $0.group == .buildings } && power.last?.action == .smallBuilding)
        #expect(try PaletteTool(building: #require(Self.definitions.building("school"))).action == .building)
    }

    @Test func whatRunsAcrossTheMapIsWithTheLines() {
        #expect(ToolGroup.lines.tools(.base).map(\.tool) == [.road, .rail, .powerLine])
        let grouped = ToolGroup.allCases.flatMap { $0.tools(.base) }.map(\.tool)
        #expect(Tool.allCases.allSatisfy { grouped.contains($0) || $0 == .query || $0 == .bulldozer })
    }

    @Test func aFarmIsCountedOnceItsBuilt() {
        let one = BuildResult(status: .built, reason: .none, cost: 200, tilesChanged: 4), many = BuildResult(status: .built, reason: .none, cost: 2400, tilesChanged: 48)
        #expect(StrokeText.result(.smallBuilding, one, free: false) == "Built it for $200")
        #expect(StrokeText.result(.smallBuilding, many, free: false) == "Built 12 for $2400")
    }

    @Test func aBuildingForSaleIsNotOneThatWasOffered() throws {
        let school = try #require(Self.definitions.building("school"))
        let (sold, offered) = (PaletteTool(building: school), PaletteTool(offered: school))
        #expect(sold.group == .buildings && sold.offered == nil && sold != offered)
        #expect(offered.group == nil && offered.shelfTab(Self.definitions) == nil && offered.offered == school)
        #expect(sold.price(Self.definitions) != offered.price(Self.definitions))
    }

    // MARK: Layout

    // Between the edge of the smallest window and the mini map.
    private func layout(tabs: [Float] = [40, 60, 60], from first: Int = 0, cards: Int, most: Int? = nil, row: Int = 0, right: Float = 656) -> ShelfLayout {
        ShelfLayout(tabs: tabs, from: first, cards: cards, most: most ?? cards, row: row, left: 8, right: right, middle: (right + 144) / 2, bottom: 460)
    }

    private func isInside(_ inner: Rectangle, _ outer: Rectangle) -> Bool {
        inner.x >= outer.x && inner.y >= outer.y && inner.x + inner.width <= outer.x + outer.width && inner.y + inner.height <= outer.y + outer.height
    }

    @Test func theGamesOwnBuildingsAreAllInViewInTheSmallestWindow() {
        let count = ToolGroup.buildings.tools(.base).count, shelf = layout(cards: count)
        #expect(shelf.rows == 1 && shelf.track == nil && shelf.cards.count == count)
        #expect(shelf.bounds.x >= 8 && shelf.bounds.x + shelf.bounds.width <= 656)
    }

    @Test func theRestOfTheCardsScrollIntoView() {
        let count = 64
        let rows = layout(cards: count).rows
        #expect(rows > 1 && (0..<rows).flatMap { layout(cards: count, row: $0).cards.map(\.index) } == Array(0..<count))
        for row in [-1, 0, 3, rows - 1, rows, 1000] {
            let shelf = layout(cards: count, row: row)
            #expect((0..<rows).contains(shelf.row) && !shelf.cards.isEmpty)
            #expect((shelf.cards.map(\.bounds) + [shelf.close, shelf.thumb!, shelf.track!]).allSatisfy { isInside($0, shelf.bounds) })
        }
    }

    @Test func theScrollBarReachesEveryRow() throws {
        let shelf = layout(cards: 64), track = try #require(shelf.track)
        #expect(shelf.row(at: track.y - 500) == 0 && shelf.row(at: track.y + track.height + 500) == shelf.rows - 1)
        let reached = stride(from: track.y, through: track.y + track.height, by: 1).map(shelf.row)
        #expect(Set(reached) == Set(0..<shelf.rows) && reached == reached.sorted())
    }

    // From one tab to the next, so the pointer finds the tabs where they were.
    @Test func itStaysWhereItIsWhicheverTabIsOpen() {
        let all = layout(cards: 30), power = layout(cards: 3, most: 30)
        #expect(all.bounds.x == power.bounds.x && all.bounds.width == power.bounds.width && all.close.x == power.close.x)
        #expect(zip(all.tabs, power.tabs).allSatisfy { $0.bounds.x == $1.bounds.x })
    }

    @Test func aWiderWindowHoldsMoreWithoutAnyToSpare() {
        let wide = layout(cards: 12, right: 1776)
        #expect(wide.rows == 1 && wide.cards.count == 12 && wide.bounds.width < 1000)
        #expect(wide.bounds.x + wide.bounds.width / 2 == 960)
    }

    // Eight services with long names, and the game's own kinds.
    @Test func tooManyTabsAreBroughtInFromTheSides() throws {
        let widths = [Float](repeating: 150, count: 14)
        var seen: Set<Int> = []
        for first in 0..<20 {
            let shelf = layout(tabs: widths, from: first, cards: 64), arrows = try #require(shelf.arrows)
            seen.formUnion(shelf.tabs.map(\.index))
            let row = [arrows.back] + shelf.tabs.map(\.bounds) + [arrows.forward, shelf.close]
            for (left, right) in zip(row, row.dropFirst()) { #expect(left.x + left.width <= right.x) }
            #expect(row.allSatisfy { isInside($0, shelf.bounds) })
            #expect(first >= 14 || shelf.tabs.contains { $0.index == first }, "the tab asked for is in view")
        }
        #expect(seen == Set(0..<14))
        #expect(!layout(tabs: widths, from: 13, cards: 64).hasMoreTabs && layout(tabs: widths, cards: 64).hasMoreTabs)
        #expect(layout(cards: 9).arrows == nil && !layout(cards: 9).hasMoreTabs)
    }

    // In the smallest window, the first tool is clear of the two buttons at the screen's left end.
    @Test func theStripHasRoomForItsButtons() throws {
        let tools = Interface.view("tools", fallbackSize: Vector2(x: 0, y: 0))
        let names = ["query", "bulldozer"] + ToolGroup.allCases.map(\.rawValue)
        let places = try names.map { try #require(tools.bounds(named: $0, at: .zero)) }
        for (left, right) in zip(places, places.dropFirst()) { #expect(left.x + left.width <= right.x) }
        #expect(places[0].x >= 10 + 38 + 30)
    }
}
