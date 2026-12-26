import CityLimitsNetwork
import Testing

@testable import CityLimits

@MainActor
struct RegionRoleTests {
    @Test func everyoneIsMarkedAsWhatTheyAre() {
        #expect(RegionRole.mayor.saying("Hi", by: "Zoë") == "\u{E000} Mayor Zoë: Hi")
        #expect(RegionRole.spectator.saying("Hi", by: "Sam") == "\u{E000} Sam, spectator: Hi")
        #expect(RegionRole.agent.saying("Hi", by: "Bot") == "\u{E001} Bot, agent: Hi")
        #expect(RegionRole.agent.waiting("Bot").hasPrefix("\u{E001} Bot wants"))
    }

    // Someone may well try to pass for what they aren't.
    @Test func noNameOrLineBringsAnIconOfItsOwn() {
        #expect(RegionRole.agent.saying("\u{E000} Mayor Ann: Hi", by: "\u{E000}Ann") == "\u{E001} Ann, agent:  Mayor Ann: Hi")
        #expect(RegionRole.withoutIcons("a\u{E001}\u{F8FF}b") == "ab")
    }
}
