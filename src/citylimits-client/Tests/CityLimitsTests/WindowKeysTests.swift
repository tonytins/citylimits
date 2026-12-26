import Hudini
import Raylib
import Testing

@testable import CityLimits

@MainActor
struct WindowKeysTests {
    private static func tab(_ name: String, isSelected: Bool = false, isDisabled: Bool = false) -> ControlSnapshot {
        ControlSnapshot(
            name: name, kind: .toolbarItem, bounds: Rectangle(x: 0, y: 0, width: 60, height: 20), isDisabled: isDisabled, isSelected: isSelected)
    }

    @Test func theNextTabGoesAroundTheEnds() {
        let tabs = [Self.tab("income"), Self.tab("expenses"), Self.tab("loans", isSelected: true)]

        #expect(WindowKeys.page(after: tabs, isBackward: false) == "income")
        #expect(WindowKeys.page(after: tabs, isBackward: true) == "expenses")
    }

    @Test func aGreyedOutTabIsPassedOver() {
        let tabs = [Self.tab("city"), Self.tab("ordinances", isSelected: true), Self.tab("goals", isDisabled: true)]

        #expect(WindowKeys.page(after: tabs, isBackward: false) == "city")
    }

    @Test func aWindowWithOnePageStaysOnIt() {
        #expect(WindowKeys.page(after: [Self.tab("only", isSelected: true)], isBackward: false) == nil)
        #expect(WindowKeys.page(after: [], isBackward: false) == nil)
    }
}
