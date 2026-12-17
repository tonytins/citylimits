import Raylib
import Testing

@testable import CityLimits

struct MainMenuTests {
    private static let plan = SkylineRow.Plan(seed: 5, width: 1500, heights: 74...136, widths: 70...150, lit: 0.5, dark: 62)

    // A gap would show the sky through the city, and one past the end would jump as it repeats.
    @Test func aRowOfBuildingsFillsItsWidthAndNoMore() {
        let row = SkylineRow(Self.plan)
        var end = 0
        for building in row.buildings {
            #expect(building.x == end)
            #expect(Self.plan.heights.contains(building.height))
            end = building.x + building.width
        }
        #expect(end == row.width)
    }

    @Test func aSeedGivesTheSameRowEachTime() {
        #expect(SkylineRow(Self.plan).buildings == SkylineRow(Self.plan).buildings)
    }

    @Test func theFootOfEveryBuildingIsClearOfWindows() {
        for building in SkylineRow(Self.plan).buildings {
            for window in building.windows { #expect(building.height - window.y > Self.plan.dark) }
        }
    }

    // The smallest window the game allows, the one it opens with, 4K, a wide one, and a tall one.
    @Test(arguments: [(800, 600), (1280, 720), (3840, 2160), (2560, 620), (800, 1400)])
    func theMenuFitsItsWindow(width: Int, height: Int) {
        let layout = MainMenuLayout(width: Float(width), height: Float(height))
        let last = layout.optionBounds(6, textWidth: 140)
        #expect(last.y + last.height < Float(height))
        let tower = layout.tower(shape: 784.0 / 2000)
        #expect(tower.x > last.x + last.width)
        #expect(tower.x + tower.width < Float(width))
        #expect(tower.y > 0 && tower.y + tower.height > Float(height))
    }

    @Test func onePlaceIsOnlyEverOneOption() {
        let layout = MainMenuLayout(width: 1280, height: 720)
        let (first, second) = (layout.optionBounds(0, textWidth: 100), layout.optionBounds(1, textWidth: 100))
        #expect(first.y + first.height <= second.y)
    }
}
