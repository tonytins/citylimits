import Raylib

/// Where everything on the building shelf goes: tabs along its top, and a row of cards under them, as many as
/// there's room for. The rest of the cards are in rows that scroll into its place. It needs no window, so it can
/// be tested without one.
struct ShelfLayout {
    static let card = Vector2(x: 66, y: 72)
    static let height: Float = 108
    static let tabHeight: Float = 20
    private static let gap: Float = 4
    private static let padding: Float = 8
    private static let top: Float = 4
    // For the scroll bar, right of the cards.
    private static let barRoom: Float = 6
    private static let barWidth: Float = 4
    private static let closeSize: Float = 20
    private static let arrowWidth: Float = 16

    let bounds: Rectangle
    let close: Rectangle
    /// The tabs in view, by their places among them all.
    private(set) var tabs: [(index: Int, bounds: Rectangle)] = []
    /// What brings the tabs before those in view back, and those after them, when there are too many for the shelf.
    private(set) var arrows: (back: Rectangle, forward: Rectangle)?
    /// The first tab in view.
    private(set) var firstTab = 0
    /// Whether there are tabs past the last one in view.
    var hasMoreTabs: Bool { (tabs.last?.index).map { $0 < tabCount - 1 } ?? false }
    private let tabCount: Int

    let columns: Int
    /// How many rows the cards take, and the one in view.
    let rows: Int
    let row: Int
    /// The cards in view, by their places among them all.
    let cards: [(index: Int, bounds: Rectangle)]
    /// Where the scroll bar runs, or nil when every card is in view.
    let track: Rectangle?

    /// Lays the shelf out between `left` and `right`, with its middle as near `middle` as fits. It's as wide as
    /// the most cards a tab has need, whichever is open, so it stays where it is from one tab to the next.
    init(tabs widths: [Float], from wantedTab: Int, cards count: Int, most: Int, row wantedRow: Int, left: Float, right: Float, middle: Float, bottom: Float) {
        let padding = Self.padding, step = Self.card.x + Self.gap
        let tabsWidth = widths.reduce(-Self.gap) { $0 + $1 + Self.gap }
        let wanted = max(tabsWidth + Self.gap + Self.closeSize, Float(most) * step - Self.gap + Self.barRoom) + padding * 2
        let width = min(wanted, right - left)
        let x = min(max(middle - width / 2, left), right - width).rounded(.down)
        bounds = Rectangle(x: x, y: bottom - Self.height, width: width, height: Self.height)
        close = Rectangle(x: x + width - padding - Self.closeSize, y: bounds.y + Self.top, width: Self.closeSize, height: Self.closeSize)
        tabCount = widths.count

        columns = max(1, Int((width - padding * 2 - Self.barRoom + Self.gap) / step))
        rows = max(1, (count + columns - 1) / columns)
        row = min(max(wantedRow, 0), rows - 1)
        let cardsTop = bounds.y + Self.top + Self.tabHeight + Self.gap
        cards = (row * columns..<max(row * columns, min((row + 1) * columns, count))).map { [row, columns] index in
            (index, Rectangle(x: x + padding + Float(index - row * columns) * step, y: cardsTop, width: Self.card.x, height: Self.card.y))
        }
        track = rows > 1 ? Rectangle(x: x + width - padding - Self.barWidth, y: cardsTop, width: Self.barWidth, height: Self.card.y) : nil
        placeTabs(widths, from: wantedTab, in: close.x - Self.gap - x - padding)
    }

    private mutating func placeTabs(_ widths: [Float], from wanted: Int, in room: Float) {
        var x = bounds.x + Self.padding, room = room
        let y = bounds.y + Self.top
        if widths.reduce(-Self.gap, { $0 + $1 + Self.gap }) > room {
            arrows = (
                Rectangle(x: x, y: y, width: Self.arrowWidth, height: Self.tabHeight),
                Rectangle(x: x + room - Self.arrowWidth, y: y, width: Self.arrowWidth, height: Self.tabHeight))
            x += Self.arrowWidth + Self.gap
            room -= (Self.arrowWidth + Self.gap) * 2
            // No further on than brings the last tab into view.
            var last = widths.count - 1, used = widths[last]
            while last > 0, used + Self.gap + widths[last - 1] <= room {
                last -= 1
                used += Self.gap + widths[last]
            }
            firstTab = min(max(wanted, 0), last)
        }
        let end = x + room
        for index in firstTab..<widths.count {
            guard x + widths[index] <= end || tabs.isEmpty else { return }
            tabs.append((index, Rectangle(x: x, y: y, width: min(widths[index], end - x), height: Self.tabHeight)))
            x += widths[index] + Self.gap
        }
    }

    /// The part of the scroll bar that stands for the row in view.
    var thumb: Rectangle? {
        track.map { track in
            let height = max(12, (track.height / Float(rows)).rounded())
            let top = track.y + (track.height - height) * Float(row) / Float(max(rows - 1, 1))
            return Rectangle(x: track.x, y: top.rounded(), width: track.width, height: height)
        }
    }

    /// Where the scroll bar takes a press, a little past where it's drawn.
    var grip: Rectangle? { track.map { Rectangle(x: $0.x - 3, y: $0.y, width: $0.width + 10, height: $0.height) } }

    /// The row the scroll bar brings into view when it's pulled to a height on the screen.
    func row(at y: Float) -> Int {
        guard let track else { return 0 }
        return min(max(Int((y - track.y) / track.height * Float(rows)), 0), rows - 1)
    }
}
