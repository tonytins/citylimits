import CityLimitsText
import Testing

@testable import CityLimits

struct TipTests {
    // The topics go by the tips' order, so a tip put in or taken out needs its topic to be too.
    @Test func everyTipOfTheGamesHasItsTopic() {
        let tips = GameText.english.lines(HeadlineText.tip)
        #expect(tips.count == TipTopic.ofTips.count)
        // A tip is known by its words, so none has a place for the city's.
        #expect(tips.allSatisfy { !$0.contains("{") } && Set(tips).count == tips.count)
        for (word, topic) in [
            ("wheel", TipTopic.map), ("Space", .time), ("Query", .query), ("RCI", .zones), ("bulldozer", .bulldozer), ("funds", .budget),
            ("ordinances", .ordinances), ("underlined news", .news), ("traffic", .maps), ("woods", .land), ("station with", .stations),
            ("Power plants", .power), ("seaport", .ports), ("title bar", .windows), ("F1", .help),
        ] {
            let tip = tips.first { $0.contains(word) }
            #expect(tip.flatMap { TipTopic(of: $0) } == topic, "\(word)")
        }
    }

    @Test func aModsTipHasNoTopic() {
        #expect(TipTopic(of: "Hotels want a road beside them.") == nil)
    }
}
