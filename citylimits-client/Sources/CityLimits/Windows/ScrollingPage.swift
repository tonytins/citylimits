import Hudini
import Raylib

/// Which rows of a page show, when it's longer than the room it has. It scrolls by whole rows, so
/// none is ever cut off, and as far as the last one.
struct RowScroll: Equatable {
    /// Where each row begins and ends on the whole page, from the top down.
    let rows: [ClosedRange<Float>]
    let room: Float
    private(set) var first = 0

    init(rows: [ClosedRange<Float>], room: Float) {
        (self.rows, self.room) = (rows, room)
    }

    /// The row the page begins with when it's scrolled all the way.
    var last: Int {
        guard let end = rows.last?.upperBound else { return 0 }
        return rows.firstIndex { end - offset(of: $0) <= room } ?? rows.count - 1
    }

    /// How far up the page is moved.
    var offset: Float { rows.isEmpty ? 0 : offset(of: rows[first]) }

    // The first row keeps the space above it, wherever the page is scrolled to.
    private func offset(of row: ClosedRange<Float>) -> Float { row.lowerBound - rows[0].lowerBound }

    func shows(_ row: Int) -> Bool { row >= first && rows[row].upperBound - offset <= room }

    mutating func scroll(to row: Int) { first = max(0, min(last, row)) }
}

/// A page of a window's document that scrolls under the wheel or its bar. The document's `page`
/// region is the room it has, and `scrollBar` where the bar goes. `place` puts its rows where the
/// scroll has them, and is called each time that changes.
@MainActor
final class ScrollingPage {
    private let view: UIView
    private let place: (RowScroll) -> Void
    private var scroll: RowScroll
    private var isDragging = false

    private static func room(of view: UIView) -> Float { view.bounds(named: "page", at: .zero)?.height ?? 0 }

    init(_ view: UIView, place: @escaping (RowScroll) -> Void) {
        (self.view, self.place) = (view, place)
        scroll = RowScroll(rows: [], room: Self.room(of: view))
    }

    /// A page whose every row is in the document, at its place on the whole page. `rows` are the
    /// names of each row's controls, from the top down.
    convenience init(_ view: UIView, rows names: [[String]]) {
        // A document that couldn't be read has none of them.
        let rows = names.map { names in
            names.compactMap { name in view.bounds(named: name, at: .zero).map { (name: name, bounds: $0) } }
        }.filter { !$0.isEmpty }
        self.init(view) { scroll in
            for (index, controls) in rows.enumerated() {
                for (name, bounds) in controls {
                    view.setHidden(!scroll.shows(index), named: name)
                    view.setBounds(Rectangle(x: bounds.x, y: bounds.y - scroll.offset, width: bounds.width, height: bounds.height), named: name)
                }
            }
        }
        setRows(rows.map { controls in
            let top = controls.map(\.bounds.y).min() ?? 0
            return top...(controls.map { $0.bounds.y + $0.bounds.height }.max() ?? top)
        })
    }

    /// Gives it new rows, scrolled as near to where it was as they go.
    func setRows(_ rows: [ClosedRange<Float>]) {
        let first = scroll.first
        scroll = RowScroll(rows: rows, room: Self.room(of: view))
        scroll.scroll(to: first)
        place(scroll)
    }

    func scroll(to row: Int) {
        let before = scroll
        scroll.scroll(to: row)
        if scroll != before { place(scroll) }
    }

    /// Follows the wheel over the page, and the mouse on its bar, with the view's corner at `origin`.
    func update(at origin: Vector2) {
        guard scroll.last > 0, let page = view.bounds(named: "page", at: origin), let bar = view.bounds(named: "scrollBar", at: origin) else { return }
        let pointer = GetMousePosition()
        let wheel = GetMouseWheelMove()
        if wheel != 0, CheckCollisionPointRec(pointer, page) { scroll(to: scroll.first - Int(wheel.rounded(wheel > 0 ? .up : .down))) }

        // A little wider than it's drawn, to be easier to press.
        let pressable = Rectangle(x: bar.x - 4, y: bar.y, width: bar.width + 8, height: bar.height)
        if IsMouseButtonPressed(.left), CheckCollisionPointRec(pointer, pressable) { isDragging = true }
        if !IsMouseButtonDown(.left) { isDragging = false }
        guard isDragging else { return }
        let thumb = thumbHeight(in: bar)
        let along = (pointer.y - bar.y - thumb / 2) / (bar.height - thumb)
        scroll(to: Int((max(0, min(1, along)) * Float(scroll.last)).rounded()))
    }

    private func thumbHeight(in bar: Rectangle) -> Float { bar.height * Float(scroll.rows.count - scroll.last) / Float(scroll.rows.count) }

    /// Draws the bar, if the page is longer than its room.
    func drawBar(in bar: Rectangle) {
        guard scroll.last > 0 else { return }
        let theme = Interface.theme
        let thumb = thumbHeight(in: bar)
        let top = bar.y + (bar.height - thumb) * Float(scroll.first) / Float(scroll.last)
        theme.fillRectangle(bar, theme.inputBackground)
        theme.fillRectangle(Rectangle(x: bar.x, y: top, width: bar.width, height: thumb), theme.secondaryText)
    }
}
