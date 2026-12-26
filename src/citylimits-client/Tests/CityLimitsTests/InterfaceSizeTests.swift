import CityLimitsCore
import Testing

@testable import CityLimits

struct InterfaceSizeTests {
    // A window with no room for the size chosen has the largest it does have room for.
    @Test(arguments: [
        (100, 3840, 2160, 100), (125, 1280, 720, 125), (150, 1280, 720, 125), (200, 1280, 720, 125),
        (150, 1200, 864, 150), (150, 1199, 864, 125), (150, 1200, 863, 125), (200, 1600, 1152, 200),
        (200, 800, 600, 100), (200, 640, 480, 100),
    ])
    func theLargestSizeWithRoomIsUsed(chosen: Int, width: Int, height: Int, expected: Int) {
        #expect(Interface.size(for: chosen, onScreen: width, height) == expected)
    }

    // The settings file can be edited by hand, and may hold a size the settings don't offer.
    @Test func aSizeThatIsntOfferedIsTheOneBelow() {
        #expect(Interface.size(for: 130, onScreen: 3840, 2160) == 125)
        #expect(Interface.size(for: 0, onScreen: 3840, 2160) == 100)
    }

    @Test func everySizeOfferedCanBeKept() {
        #expect(Interface.sizes.allSatisfy(GameSettings.interfaceSizes.contains))
    }
}
