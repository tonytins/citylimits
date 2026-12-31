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
        let last = layout.optionBounds(7, textWidth: 160)
        #expect(last.y + last.height < Float(height))
        let tower = layout.tower(shape: 784.0 / 2000)
        #expect(tower.x > last.x + last.width)
        #expect(tower.x + tower.width < Float(width))
        #expect(tower.y > 0 && tower.y + tower.height > Float(height))
    }

    // The smallest window's tow, and a 4K one's.
    @Test(arguments: [Float(1100), 4300])
    func theTowStartsAtThePhrasesPaceAndEndsInPlace(distance: Float) {
        var tow = Tow(distance: distance)
        #expect(tow.offset == distance)
        let first = tow.advance(1.0 / 60)
        #expect(abs(first - ScrollingStrip.speed / 60) < 1)
        var moved = first
        for _ in 0..<200 {
            let step = tow.advance(1.0 / 60)
            // Never back the way it came, but for rounding.
            #expect(step > -0.01)
            moved += step
        }
        #expect(tow.isDone && tow.offset == 0)
        #expect(abs(moved - distance) < 1)
    }

    @Test func aTowCutShortIsInPlaceAtOnce() {
        var tow = Tow(distance: 1500)
        let moved = tow.advance(0.1) + tow.advance(.nan)
        #expect(abs(moved + tow.finish() - 1500) < 0.01)
        #expect(tow.isDone && tow.offset == 0)
    }

    @Test func theWholeMenuIsTowedInTogether() {
        let (place, onTheWay) = (MainMenuLayout(width: 1280, height: 720), MainMenuLayout(width: 1280, height: 720, offset: 900))
        #expect(onTheWay.left - place.left == 900)
        #expect(abs(onTheWay.tower(shape: 0.4).x - place.tower(shape: 0.4).x - 900) < 0.01)
    }

    @Test func onePlaceIsOnlyEverOneOption() {
        let layout = MainMenuLayout(width: 1280, height: 720)
        let (first, second) = (layout.optionBounds(0, textWidth: 100), layout.optionBounds(1, textWidth: 100))
        #expect(first.y + first.height <= second.y)
    }

    // The arrows pass over what there's nothing for, and go around the ends.
    @Test func theArrowsGoToTheNextItemThatOpens() {
        func after(_ item: MainMenu.Item?, isBackward: Bool = false, open: Set<MainMenu.Item> = Set(MainMenu.Item.allCases).subtracting([.loadGame])) -> MainMenu.Item? {
            MainMenu.item(after: item, isBackward: isBackward) { open.contains($0) }
        }
        #expect(after(nil) == .newGame)
        #expect(after(nil, isBackward: true) == .quit)
        #expect(after(.newGame) == .scenarios)
        #expect(after(.scenarios, isBackward: true) == .newGame)
        #expect(after(.quit) == .newGame)
        #expect(after(.newGame, isBackward: true) == .quit)
        #expect(after(.quit, open: [.quit]) == .quit)
        #expect(after(.quit, open: []) == nil)
    }

    // The name is about 293 pixels wide at its larger size, and 220 at its smaller.
    private static let windows = [(800, 600, 220), (1280, 720, 293), (3840, 2160, 293), (2560, 620, 220), (800, 1400, 220)]

    @Test(arguments: windows)
    func theOptionsAreBetweenThePostsAndUnderTheSign(width: Int, height: Int, titleWidth: Int) {
        let layout = MainMenuLayout(width: Float(width), height: Float(height))
        let board = layout.board(titleWidth: Float(titleWidth)), posts = layout.sign.posts(of: board)
        #expect(board.y > 0)
        // Photo Album is the widest, about 136 pixels at the larger size and 113 at the smaller.
        let option = layout.optionBounds(0, textWidth: layout.isRoomy ? 136 : 113)
        #expect(option.y >= board.y + board.height)
        #expect(option.x >= posts[0] + layout.sign.postWidth / 2)
        #expect(option.x + option.width <= posts[1] - layout.sign.postWidth / 2)
    }

    // It's as tall as its room at most, so the options are clear of it whatever its shape.
    @Test(arguments: windows)
    func aModsSignHangsBetweenTheNameAndTheOptions(width: Int, height: Int, titleWidth: Int) {
        let layout = MainMenuLayout(width: Float(width), height: Float(height), hasModSign: true)
        let board = layout.board(titleWidth: Float(titleWidth))
        #expect(board.y > 0 && layout.titleTop > board.y)
        for shape: Float in [1, 3.4, 10] {
            let sign = layout.modSign(under: board, shape: shape)
            #expect(sign.y > board.y + board.height && layout.optionBounds(0, textWidth: 100).y >= sign.y + sign.height)
            #expect(sign.x >= board.x && sign.x + sign.width <= board.x + board.width)
            #expect(abs(sign.width / sign.height - shape) < 0.01)
        }
        // The phrases go by along the bottom, 52 pixels of it.
        let (last, one) = (layout.optionBounds(7, textWidth: 100), layout.optionBounds(6, textWidth: 100))
        #expect(last.y + last.height < Float(height) - 52 && one.y + one.height <= last.y)
    }

    // As in the mock-up: the game's sign and one hung under it are about as tall as each other.
    @Test func twoSignsAreAMatch() {
        for (width, height, titleWidth) in Self.windows {
            let layout = MainMenuLayout(width: Float(width), height: Float(height), hasModSign: true)
            let board = layout.board(titleWidth: Float(titleWidth)), sign = layout.modSign(under: board, shape: 3.4)
            #expect(abs(board.height - sign.height) <= 3 && abs(board.width - sign.width) <= 20)
        }
    }

    @Test func aSignIsWiderThanItsTallAndNotHuge() {
        #expect(MainMenu.isSignSize(1020, 300) && MainMenu.isSignSize(2048, 2048) && MainMenu.isSignSize(100, 10))
        for (width, height) in [(0, 0), (100, 0), (100, 101), (101, 10), (2049, 300), (-1, -1)] { #expect(!MainMenu.isSignSize(width, height)) }
    }

    @Test(arguments: windows)
    func theHelicopterNeverCrossesTheSign(width: Int, height: Int, titleWidth: Int) {
        let layout = MainMenuLayout(width: Float(width), height: Float(height))
        let sign = layout.board(titleWidth: Float(titleWidth))
        for step in 0...200 {
            let pose = NewsHelicopter.pose(at: Float(step) / 200, over: layout, signWidth: sign.width)
            // The rotor reaches further ahead than the nose does, and less than half the drawing's width.
            #expect(pose.position.x - pose.width / 2 > sign.x + sign.width)
        }
    }

    @Test func aFlightStartsOutOfSightAndIsNearestAtTheTower() {
        let layout = MainMenuLayout(width: 1280, height: 720)
        func pose(_ progress: Float) -> NewsHelicopter.Pose { NewsHelicopter.pose(at: progress, over: layout, signWidth: 362) }
        #expect(pose(0).position.x - pose(0).width / 2 > 1280)
        #expect(abs(pose(0.5).position.x - layout.tower(shape: 0).x) < 1)
        #expect((0...100).allSatisfy { pose(Float($0) / 100).width <= pose(0.5).width })
        #expect(pose(1).opacity == 0)
        // The two halves meet, with no jump between them.
        #expect(abs(pose(0.4999).position.x - pose(0.5).position.x) < 1)
    }

    @Test func flightsComeAgainAfterAWait() {
        var helicopter = NewsHelicopter()
        var (flown, flights, wasFlying) = (0, 0, false)
        for _ in 0..<(60 * 60) {
            helicopter.update(1.0 / 60)
            let isFlying = helicopter.progress != nil
            if isFlying { flown += 1 }
            if isFlying, !wasFlying { flights += 1 }
            wasFlying = isFlying
            #expect((0...1).contains(helicopter.progress ?? 0))
        }
        // In a minute: 4 seconds, a flight of 10, a wait of 20, another flight, and most of a wait.
        #expect(flights == 2)
        #expect(abs(flown - 1200) < 10)
        helicopter.update(.nan)
    }
}
