import CityLimitsCore
import Testing

@testable import CityLimits

@MainActor
struct ScrollingStripTests {
    private static func item(_ text: String) -> NewsItem { NewsItem(text, kind: .headline) }

    @Test func linesFillTheStripAndDropOffItsLeftEdge() {
        let strip = ScrollingStrip(fontSize: 14)
        var next = 0
        func fill() { strip.fill(startShare: 0.5) { next += 1; return Self.item("\(next)") } }
        strip.move(by: 0, width: 100)
        fill()
        #expect(strip.itemsInView.first?.text == "1" && next < 10)
        strip.move(by: 10_000, width: 100)
        #expect(strip.isEmpty)
        fill()
        #expect(!strip.itemsInView.isEmpty)
    }

    @Test func aLinePutOnWaitsPastTheRightEdge() {
        let strip = ScrollingStrip(fontSize: 14)
        strip.move(by: 0, width: 100)
        #expect(strip.add(Self.item("Tow")) >= 100 && strip.itemsInView.isEmpty)
        strip.move(by: 1, width: 100)
        #expect(strip.itemsInView.map(\.text) == ["Tow"])
    }

    @Test func linesTakenOffComeBackBehindTheRest() {
        let strip = ScrollingStrip(fontSize: 14)
        strip.move(by: 0, width: 100)
        for text in ["A", "B", "C"] { _ = strip.add(Self.item(text)) }
        let taken = strip.remove { $0.text != "B" }
        #expect(taken.map(\.item.text) == ["A", "C"])
        strip.putBack(taken)
        strip.move(by: 0, width: 10_000)
        #expect(strip.itemsInView.map(\.text) == ["B", "A", "C"])
    }

    @Test func aStallMovesLinesAStripAtMostAndABadTimeNotAtAll() {
        #expect(ScrollingStrip.distance(in: 1, width: 800) == ScrollingStrip.speed)
        #expect(ScrollingStrip.distance(in: 60, width: 800) == 800)
        #expect(ScrollingStrip.distance(in: .nan, width: 800) == 0 && ScrollingStrip.distance(in: -1, width: 800) == 0)
    }
}
