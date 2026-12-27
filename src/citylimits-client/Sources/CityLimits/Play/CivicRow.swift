import CityLimitsCore
import Raylib

/// The buildings a mod puts up for sale, by the public service they're part of, in the order the
/// definitions have them. Those of no service come last.
struct CivicGroup {
    /// Nil for the buildings of no service.
    let service: PublicServiceSpec?
    let buildings: [BuildingSpec]

    static func all(in definitions: CityDefinitions) -> [CivicGroup] {
        let sold = definitions.buildings.filter { definitions.isForSale($0) && !$0.isPowerSource }
        let services: [PublicServiceSpec?] = definitions.publicServices.map { $0 } + [nil]
        return services.map { service in CivicGroup(service: service, buildings: sold.filter { $0.provides?.service == service?.id }) }
            .filter { !$0.buildings.isEmpty }
    }
}

/// Where everything in the Civic row goes, from the top-left corner of its contents: each group's
/// heading over its buildings, side by side, and on another line when there's no more room. It needs
/// no window, so it can be tested without one.
struct CivicLayout {
    struct Group {
        /// The heading, or a space with no height when there are no headings.
        var heading: Rectangle
        var buildings: [Rectangle]
    }

    static let headingHeight: Float = 18
    static let gap: Float = 2
    /// Between two groups, where a line divides them.
    static let groupGap: Float = 18
    private static let buildingsPerLine = 8

    private(set) var groups: [Group] = []
    private(set) var size = Vector2(x: 0, y: 0)

    /// Lays groups out in `room`, each given by how many buildings it has and how wide its heading
    /// is. Too many to fit go more to a line, and then smaller.
    init(_ groups: [(count: Int, heading: Float)], hasHeadings: Bool, in room: Vector2) {
        var scale: Float = 1
        while true {
            let side = (Float(ZoneArtLayout.cellPixels) * scale).rounded()
            let most = max(1, Int((room.x + Self.gap) / (side + Self.gap)))
            for perLine in Set([min(Self.buildingsPerLine, most), most]).sorted() {
                place(groups, side: side, perLine: perLine, hasHeadings: hasHeadings, width: room.x)
                if size.y <= room.y { return }
            }
            if scale <= 0.25 { return }
            scale -= 0.125
        }
    }

    private mutating func place(_ wanted: [(count: Int, heading: Float)], side: Float, perLine: Int, hasHeadings: Bool, width: Float) {
        (groups, size) = ([], Vector2(x: 0, y: 0))
        let step = side + Self.gap, headingHeight = hasHeadings ? Self.headingHeight : 0
        var x: Float = 0, y: Float = 0, lineHeight: Float = 0
        for group in wanted {
            let columns = min(group.count, perLine), rows = (group.count + perLine - 1) / perLine
            let groupWidth = max(Float(columns) * step - Self.gap, hasHeadings ? min(group.heading, width) : 0)
            if x > 0, x + groupWidth > width { (x, y, lineHeight) = (0, y + lineHeight + Self.gap, 0) }
            groups.append(Group(
                heading: Rectangle(x: x, y: y, width: groupWidth, height: headingHeight),
                buildings: (0..<group.count).map { index in
                    Rectangle(x: x + Float(index % perLine) * step, y: y + headingHeight + Float(index / perLine) * step, width: side, height: side)
                }))
            lineHeight = max(lineHeight, headingHeight + Float(rows) * step - Self.gap)
            size = Vector2(x: max(size.x, x + groupWidth), y: max(size.y, y + lineHeight))
            x += groupWidth + Self.groupGap
        }
    }

    /// Where the lines between groups go: between two that are side by side.
    var dividers: [Rectangle] {
        zip(groups, groups.dropFirst()).compactMap { left, right in
            guard left.heading.y == right.heading.y else { return nil }
            let bottom = max(left.buildings.last.map { $0.y + $0.height } ?? 0, right.buildings.last.map { $0.y + $0.height } ?? 0)
            return Rectangle(x: right.heading.x - Self.groupGap / 2, y: left.heading.y, width: 1, height: bottom - left.heading.y)
        }
    }
}
