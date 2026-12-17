import Foundation

/// A city or challenge file as JSON, and back with nothing lost, for looking into one and for
/// comparing two. It's for people working on CityLimits: the game neither lists nor saves it.
public enum CityMirror {
    /// Whether a file's JSON is a mirror rather than a 2.0 city, whose format is a version.
    public static func isMirror(_ value: JSON) -> Bool {
        CityContainer.Kind.allCases.contains { value.field("format") == .string($0.rawValue) }
    }

    /// The file as JSON. A box in `shapes` is written as its fields; any other, or one its fields
    /// wouldn't bring back exactly, as its bytes in base64.
    public static func json(_ file: CityContainer, shapes: [BoxShape]) throws(FormatError) -> JSON {
        let body = file.body
        let rows = (0..<MicropolisBody.height).map { y in
            JSON.array(body.map[(y * MicropolisBody.width)..<((y + 1) * MicropolisBody.width)].map(JSON.int))
        }
        var boxes: [JSON] = []
        for box in file.boxes {
            var fields: [(key: String, value: JSON)] = [("type", .string(box.type)), ("flags", .int(Int(box.flags)))]
            if let shape = shapes.first(where: { $0.type == box.type }), case (let value, false) = try shape.read(box),
                // An older file's box would gain the fields added since.
                try shape.box(value).contents == box.contents
            {
                fields.append((shape.name, value))
            } else {
                fields.append(("data", .string(Data(box.contents).base64EncodedString())))
            }
            boxes.append(.object(fields))
        }
        return .object([
            ("format", .string(file.kind.rawValue)), ("version", .int(file.kind.version)),
            ("histories", .object(zip(MicropolisBody.histories, body.histories).map { ($0, .array($1.map(JSON.int))) })),
            ("settings", .array(body.settings.map(JSON.int))), ("map", .array(rows)), ("boxes", .array(boxes)),
        ])
    }

    /// The file a mirror describes. It's checked as it's read, since it may have been changed by hand.
    public static func file(_ value: JSON, shapes: [BoxShape]) throws(FormatError) -> CityContainer {
        var fields = try JSONFields(value, at: "")
        let format = try fields.requiredString("format")
        guard let kind = CityContainer.Kind(rawValue: format) else {
            let kinds = CityContainer.Kind.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: " or ")
            throw FormatError("format: needs \(kinds), not \"\(format)\".")
        }
        let version = try fields.requiredInt("version")
        guard version == kind.version else { throw FormatError("version: needs \(kind.version), not \(version).") }

        guard var named = try fields.object("histories") else { throw FormatError("histories: is required.") }
        var histories: [[Int]] = []
        for name in MicropolisBody.histories { histories.append(try named.ints(name) ?? []) }
        try named.finish(noun: "the histories have")
        var map: [Int] = []
        let rows = try fields.requiredArray("map")
        guard rows.count == MicropolisBody.height else { throw FormatError("map: needs \(MicropolisBody.height) rows, not \(rows.count).") }
        for (y, row) in rows.enumerated() {
            guard case .array(let tiles) = row, tiles.count == MicropolisBody.width else {
                throw FormatError("map[\(y)]: needs \(MicropolisBody.width) numbers.")
            }
            for (x, tile) in tiles.enumerated() { map.append(try JSONFields.int(tile, at: "map[\(y)][\(x)]")) }
        }
        let body = try MicropolisBody(histories: histories, settings: fields.ints("settings") ?? [], map: map)

        var boxes: [CityContainer.Box] = []
        for (index, item) in try fields.requiredArray("boxes").enumerated() { boxes.append(try box(item, at: "boxes[\(index)]", shapes)) }
        try fields.finish()
        return try CityContainer(kind, body: body, boxes: boxes)
    }

    private static func box(_ value: JSON, at path: String, _ shapes: [BoxShape]) throws(FormatError) -> CityContainer.Box {
        var entry = try JSONFields(value, at: path)
        let type = try entry.requiredString("type")
        let flags = UInt8(try entry.requiredInt("flags", in: 0...255))
        let contents: [UInt8]
        if let text = try entry.string("data") {
            guard let data = Data(base64Encoded: text) else { throw FormatError("\(path).data: isn't base64.") }
            contents = Array(data)
        } else {
            guard let shape = shapes.first(where: { $0.type == type }) else {
                throw FormatError("\(path): needs data, since this CityLimits doesn't know the fields of a \(type) box.")
            }
            contents = try shape.box(entry.required(shape.name), at: entry.at(shape.name)).contents
        }
        try entry.finish(noun: "a box has")
        return try CityContainer.Box(type: type, flags: flags, contents: contents)
    }
}
