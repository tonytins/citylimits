import CityLimitsCore
import Raylib
import Testing

@testable import CityLimits

/// The Civic group: what's in it, where it goes, and that it fits.
@MainActor
struct CivicRowTests {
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
        </definitions>
        """)])

    @Test func itHasWhatsForSaleByService() {
        let groups = CivicGroup.all(in: Self.definitions)
        #expect(groups.map(\.service?.id) == ["education", "health", nil])
        #expect(groups.map { $0.buildings.map(\.id) } == [["school", "library"], ["clinic"], ["statue", "bench"]])
        #expect(ToolGroup.civic.tools(Self.definitions).map(\.type) == ["school", "library", "clinic", "statue", "bench"])
        // The game itself has nothing for sale but power, so it has no such group.
        #expect(CivicGroup.all(in: .base).isEmpty)
    }

    // What makes power is with the power plants, the game's own first, and a small one is placed by dragging.
    @Test func whatMakesPowerIsWithThePowerPlants() throws {
        let power = ToolGroup.power.tools(Self.definitions)
        #expect(power.map(\.tool).prefix(3) == [.powerLine, .coalPowerPlant, .nuclearPowerPlant] && power.dropFirst(3).map(\.type) == ["solar-panel", "windmill"])
        #expect(power.allSatisfy { $0.group == .power } && power.last?.action == .smallBuilding)
        #expect(try PaletteTool(building: #require(Self.definitions.building("school"))).action == .building)
        #expect(ToolGroup.power.tools(.base).last?.name == "Solar Panel")
    }

    @Test func aFarmIsCountedOnceItsBuilt() {
        let one = BuildResult(status: .built, reason: .none, cost: 200, tilesChanged: 4), many = BuildResult(status: .built, reason: .none, cost: 2400, tilesChanged: 48)
        #expect(StrokeText.result(.smallBuilding, one, free: false) == "Built it for $200")
        #expect(StrokeText.result(.smallBuilding, many, free: false) == "Built 12 for $2400")
    }

    @Test func aBuildingForSaleIsNotOneThatWasOffered() throws {
        let school = try #require(Self.definitions.building("school"))
        let (sold, offered) = (PaletteTool(building: school), PaletteTool(offered: school))
        #expect(sold.group == .civic && sold.offered == nil && sold != offered)
        #expect(offered.group == nil && offered.offered == school && sold.price(Self.definitions) != offered.price(Self.definitions))
    }

    @Test func groupsSitSideBySideThenOnAnotherLine() {
        let wide = CivicLayout([(3, 60), (2, 60)], hasHeadings: true, in: Vector2(x: 768, y: 400))
        #expect(wide.groups[0].buildings.map(\.x) == [0, 50, 100] && wide.groups[1].heading.x == 148 + CivicLayout.groupGap)
        #expect(wide.size.y == CivicLayout.headingHeight + 48 && wide.dividers.count == 1)
        let narrow = CivicLayout([(3, 60), (2, 60)], hasHeadings: true, in: Vector2(x: 200, y: 400))
        #expect(narrow.groups[1].heading.x == 0 && narrow.groups[1].heading.y > 48 && narrow.dividers.isEmpty)
        // A long name widens its group rather than running into the next.
        #expect(CivicLayout([(1, 160), (1, 60)], hasHeadings: true, in: Vector2(x: 768, y: 400)).groups[1].heading.x == 160 + CivicLayout.groupGap)
        #expect(CivicLayout([(2, 60)], hasHeadings: false, in: Vector2(x: 768, y: 400)).size == Vector2(x: 98, y: 48))
    }

    // The most services and buildings there can be, over the smallest window's tools.
    @Test(arguments: [[64], [1, 1, 1, 1, 1, 1, 1, 1, 56], [8, 8, 8, 8, 8, 8, 8, 8], [57, 1, 1, 1, 1, 1, 1, 1]])
    func asManyAsThereCanBeFit(counts: [Int]) {
        let room = Vector2(x: 768, y: 440)
        let layout = CivicLayout(counts.map { ($0, 200) }, hasHeadings: true, in: room)
        let places = layout.groups.flatMap(\.buildings)
        #expect(places.count == 64 && layout.size.x <= room.x && layout.size.y <= room.y)
        #expect(places.allSatisfy { $0.x >= 0 && $0.x + $0.width <= room.x && $0.y + $0.height <= room.y && $0.width >= 24 })
        for (index, place) in places.enumerated() {
            #expect(!places[(index + 1)...].contains { CheckCollisionRecs(place, $0) })
        }
    }

    // In the smallest window, the first tool is clear of the two buttons at the screen's left end.
    @Test func theStripHasRoomForIt() throws {
        let tools = Interface.view("tools", fallbackSize: Vector2(x: 0, y: 0))
        let names = ["query", "bulldozer"] + ToolGroup.allCases.map(\.rawValue)
        let places = try names.map { try #require(tools.bounds(named: $0, at: .zero)) }
        for (left, right) in zip(places, places.dropFirst()) { #expect(left.x + left.width <= right.x) }
        #expect(places[0].x >= 10 + 38 + 30)
    }
}
