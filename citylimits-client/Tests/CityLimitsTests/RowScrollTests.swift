import Testing

@testable import CityLimits

struct RowScrollTests {
    // A heading and nine rows, as tall as the Disasters page's.
    private static let rows: [ClosedRange<Float>] = [14...28] + (0..<9).map { 40 + Float($0) * 52...81 + Float($0) * 52 }

    @Test func aPageThatFitsDoesNotScroll() {
        var scroll = RowScroll(rows: Self.rows, room: 520)
        scroll.scroll(to: 3)
        #expect(scroll.first == 0 && scroll.last == 0)
        #expect(Self.rows.indices.allSatisfy(scroll.shows))
    }

    @Test func aLongPageScrollsToItsEndAndNoFurther() {
        var scroll = RowScroll(rows: Self.rows, room: 372)
        #expect(scroll.shows(0) && !scroll.shows(9))
        scroll.scroll(to: 100)
        #expect(scroll.first == scroll.last && scroll.shows(9) && !scroll.shows(0))
        scroll.scroll(to: -100)
        #expect(scroll.first == 0)
    }

    @Test func noRowIsEverCutOff() {
        var scroll = RowScroll(rows: Self.rows, room: 372)
        for first in 0...scroll.last {
            scroll.scroll(to: first)
            for (index, row) in Self.rows.enumerated() where scroll.shows(index) {
                #expect(row.lowerBound - scroll.offset >= Self.rows[0].lowerBound && row.upperBound - scroll.offset <= 372)
            }
        }
    }

    // One that couldn't be read has no rows, and a row too tall for the room is still reached.
    @Test func aPageWithNoRowsOrTooLittleRoomIsLeftAlone() {
        var empty = RowScroll(rows: [], room: 0)
        empty.scroll(to: 1)
        #expect(empty.first == 0 && empty.offset == 0)
        var cramped = RowScroll(rows: Self.rows, room: 0)
        cramped.scroll(to: 100)
        #expect(cramped.first == 9)
    }
}
