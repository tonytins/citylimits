/// The kind of a field in a box. A box writes its fields in their order, and the JSON mirror writes
/// the same ones by name.
///
/// In a box, whole numbers are zigzag varints (seven bits a byte), a yes or no a byte, text its
/// UTF-8 length then its bytes (-1 for none), a list its count then its items, a group the length of
/// its fields then the fields (-1 for none), and a number that may be missing a byte saying it's
/// there (1) or missing (0) then the number.
public indirect enum Shape: Sendable {
    case int32
    case int64
    case bool
    case double
    /// Text, which may be missing (null).
    case string
    /// Whole numbers; a missing list is written as an empty one.
    case ints
    case list(Shape)
    /// Fields of their own, which may be missing. `sameBy` names the fields that tell whether it's
    /// still the same one, whose newer fields are kept: in a list, which deal it is, for example.
    case group([(String, Shape)], sameBy: [String] = [])
    /// A number or yes-or-no that may be missing.
    case optional(Shape)
    /// A field added to a box or a group since it was first written, always after the fields before
    /// it, with what a file without it is read as having.
    case added(Shape, default: JSON)

    /// A group whose newer fields are kept only while everything in it is as it was.
    static func fixed(_ fields: [(String, Shape)]) -> Shape { .group(fields, sameBy: fields.map(\.0)) }
}

/// What one type of box holds: its fields in order. A box and the groups in it can gain fields, each
/// `added` at the end.
public struct BoxShape: Sendable {
    public let type: String
    /// The box's name in the JSON mirror and in messages.
    public let name: String
    public let isCritical: Bool
    public let fields: [(String, Shape)]

    public init(_ type: String, _ name: String, isCritical: Bool = false, fields: [(String, Shape)]) {
        self.type = type
        self.name = name
        self.isCritical = isCritical
        self.fields = fields
    }

    /// A box as it was read: its fields, and what a newer version added to it.
    public struct Contents {
        public let value: JSON
        public let newer: NewerFields?
    }

    /// The box with these fields, which must be ones its shape has, and with the `newer` ones of the
    /// box it was read from. `path` names them in messages.
    public func box(_ value: JSON, keeping newer: NewerFields? = nil, at path: String? = nil) throws(FormatError) -> CityContainer.Box {
        try SectionCodec.check(value, .group(fields), at: path ?? name)
        return try CityContainer.Box(
            type: type, flags: isCritical ? CityContainer.Box.criticalFlag : 0,
            contents: SectionCodec.encode(value, fields, keeping: newer?.value ?? .null))
    }

    /// A box's fields, with the added ones it doesn't have filled in.
    public func read(_ box: CityContainer.Box) throws(FormatError) -> Contents {
        let value = try SectionCodec.decode(box.contents[...], fields, box: type)
        guard NewerFields.isIn(value) else { return Contents(value: value, newer: nil) }
        return Contents(value: NewerFields.without(value), newer: NewerFields(value: value))
    }
}

/// What a newer version added to the end of a box and the groups in it, kept so it's there when the
/// box is written again. It's the box's fields as they were read, with the bytes after the last one
/// this version knows beside them, so a group in a list can be found again by its `sameBy` fields.
public struct NewerFields: Equatable, Sendable {
    let value: JSON

    // No field has such a name, as one is a word.
    static let key = "+"

    static func isIn(_ value: JSON) -> Bool {
        switch value {
        case .object(let fields): fields.contains { $0.key == key || isIn($0.value) }
        case .array(let items): items.contains(where: isIn)
        default: false
        }
    }

    static func without(_ value: JSON) -> JSON {
        switch value {
        case .object(let fields): .object(fields.filter { $0.key != key }.map { ($0.key, without($0.value)) })
        case .array(let items): .array(items.map(without))
        default: value
        }
    }
}

/// Writes and reads a section's fields as bytes, by its shape.
enum SectionCodec {
    static func encode(_ value: JSON, _ shape: [(String, Shape)], keeping old: JSON = .null) -> [UInt8] {
        var bytes: [UInt8] = []
        writeFields(value, shape, keeping: old, into: &bytes)
        return bytes
    }

    /// Reads a section, whose bytes are all of it. Any after its last field are beside its fields
    /// under `NewerFields.key`.
    static func decode(_ bytes: ArraySlice<UInt8>, _ shape: [(String, Shape)], box: String) throws(FormatError) -> JSON {
        var reader = Reader(bytes: bytes, box: box)
        return try reader.section(shape)
    }

    /// Refuses a value its shape can't hold, saying where, for values from outside: `encode`
    /// takes them as they are, and writes a wrong one as 0 or as missing.
    static func check(_ value: JSON, _ shape: Shape, at path: String) throws(FormatError) {
        switch shape {
        case .int32:
            try JSONFields.check(JSONFields.int(value, at: path), in: Int(Int32.min)...Int(Int32.max), at: path)
        case .int64:
            _ = try JSONFields.int(value, at: path)
        case .bool:
            guard case .bool = value else { throw FormatError("\(path): needs true or false.") }
        case .double:
            guard case .number(let text) = value, let number = Double(text), number.isFinite else { throw FormatError("\(path): needs a number.") }
        case .string:
            if value == .null { return }
            guard case .string = value else { throw FormatError("\(path): needs text.") }
        case .ints:
            try check(value, .list(.int32), at: path)
        case .list(let item):
            guard case .array(let items) = value else { throw FormatError("\(path): needs a list.") }
            for (index, each) in items.enumerated() { try check(each, item, at: "\(path)[\(index)]") }
        case .group(let shapes, _):
            if value == .null { return }
            var fields = try JSONFields(value, at: path)
            for (name, kind) in shapes {
                // A missing field and one that is null aren't the same, so null is checked as a value.
                guard fields.keys.contains(name) else {
                    if case .added = kind { continue }
                    throw FormatError("\(path).\(name): is required.")
                }
                try check(fields.value(name) ?? .null, kind, at: "\(path).\(name)")
            }
            try fields.finish(noun: "the box has")
        case .optional(let inner):
            if value != .null { try check(value, inner, at: path) }
        case .added(let inner, _):
            try check(value, inner, at: path)
        }
    }

    // `old` is the group these fields were in when they were read, with the newer ones it had.
    private static func writeFields(_ value: JSON, _ shape: [(String, Shape)], keeping old: JSON, into bytes: inout [UInt8]) {
        guard case .object(let fields) = value else { return }
        for (name, kind) in shape {
            let value = fields.first { $0.key == name }?.value
            if case .added(let inner, let absent) = kind {
                write(value ?? absent, inner, keeping: old.field(name), into: &bytes)
            } else {
                write(value ?? .null, kind, keeping: old.field(name), into: &bytes)
            }
        }
        if case .array(let newer) = old.field(NewerFields.key) { bytes += newer.map { UInt8(truncatingIfNeeded: number($0)) } }
    }

    private static func write(_ value: JSON, _ shape: Shape, keeping old: JSON, into bytes: inout [UInt8]) {
        switch shape {
        case .int32, .int64:
            writeVarint(number(value), into: &bytes)
        case .bool:
            bytes.append(value == .bool(true) ? 1 : 0)
        case .double:
            var double = 0.0
            if case .number(let text) = value { double = Double(text) ?? 0 }
            writeVarint(Int64(bitPattern: double.bitPattern), into: &bytes)
        case .string:
            guard case .string(let text) = value else {
                writeVarint(-1, into: &bytes)
                return
            }
            let utf8 = Array(text.utf8)
            writeVarint(Int64(utf8.count), into: &bytes)
            bytes.append(contentsOf: utf8)
        case .ints:
            write(value, .list(.int32), keeping: .null, into: &bytes)
        case .list(let item):
            let items: [JSON] = if case .array(let items) = value { items } else { [] }
            writeVarint(Int64(items.count), into: &bytes)
            // Each goes with the first of the old ones that's the same and hasn't gone with another.
            var left: [JSON] = if case .array(let items) = old { items } else { [] }
            for each in items {
                let index = left.firstIndex { isSame(each, $0, item) }
                write(each, item, keeping: index.map { left.remove(at: $0) } ?? .null, into: &bytes)
            }
        case .group(let fields, _):
            guard case .object = value else {
                writeVarint(-1, into: &bytes)
                return
            }
            let contents = encode(value, fields, keeping: isSame(value, old, shape) ? old : .null)
            writeVarint(Int64(contents.count), into: &bytes)
            bytes += contents
        case .optional(let inner):
            guard value != .null else {
                bytes.append(0)
                return
            }
            bytes.append(1)
            write(value, inner, keeping: old, into: &bytes)
        case .added(let inner, _):
            write(value, inner, keeping: old, into: &bytes)
        }
    }

    // Whether two groups are the same one, by the fields that tell.
    private static func isSame(_ value: JSON, _ old: JSON, _ shape: Shape) -> Bool {
        guard case .group(_, let names) = shape, case .object = old else { return false }
        return names.allSatisfy { value.field($0) == NewerFields.without(old.field($0)) }
    }

    private static func number(_ value: JSON) -> Int64 {
        if case .number(let text) = value, let number = Int64(text) { return number }
        return 0
    }

    private static func writeVarint(_ value: Int64, into bytes: inout [UInt8]) {
        var zigzag = UInt64(bitPattern: (value << 1) ^ (value >> 63))
        while zigzag >= 0x80 {
            bytes.append(UInt8(truncatingIfNeeded: zigzag) | 0x80)
            zigzag >>= 7
        }
        bytes.append(UInt8(zigzag))
    }
}

/// Reads the fields of a box, or of one group in it, from its bytes.
private struct Reader {
    let bytes: ArraySlice<UInt8>
    let box: String
    var position: Int

    init(bytes: ArraySlice<UInt8>, box: String) {
        self.bytes = bytes
        self.box = box
        position = bytes.startIndex
    }

    func damaged(_ what: String) -> FormatError { FormatError("\(box): is damaged: \(what).") }

    // Every field, to the end of the bytes. They may end before an added field, and nowhere else.
    mutating func section(_ shape: [(String, Shape)]) throws(FormatError) -> JSON {
        var fields: [(key: String, value: JSON)] = []
        for (name, kind) in shape {
            if case .added(let inner, let absent) = kind {
                fields.append((name, position == bytes.endIndex ? absent : try value(inner)))
            } else {
                fields.append((name, try value(kind)))
            }
        }
        if position < bytes.endIndex { fields.append((NewerFields.key, .array(bytes[position...].map { .int(Int($0)) }))) }
        return .object(fields)
    }

    mutating func value(_ shape: Shape) throws(FormatError) -> JSON {
        switch shape {
        case .int32:
            let number = try varint()
            guard number >= Int64(Int32.min), number <= Int64(Int32.max) else { throw damaged("a number out of range") }
            return .number(String(number))
        case .int64:
            return .number(String(try varint()))
        case .bool:
            switch try byte() {
            case 0: return .bool(false)
            case 1: return .bool(true)
            default: throw damaged("a yes or no that is neither")
            }
        case .double:
            let double = Double(bitPattern: UInt64(bitPattern: try varint()))
            guard double.isFinite else { throw damaged("a number that isn't finite") }
            return .number(String(double))
        case .string:
            guard let text = try slice("text") else { return .null }
            return .string(String(decoding: text, as: UTF8.self))
        case .ints:
            return try value(.list(.int32))
        case .list(let item):
            // Every item takes a byte at least, so a count beyond what's left is damage, not a
            // reason to allocate.
            let count = try varint()
            guard count >= 0, count <= Int64(bytes.endIndex - position) else { throw damaged("a list longer than the box") }
            var items: [JSON] = []
            items.reserveCapacity(Int(count))
            for _ in 0..<Int(count) { items.append(try value(item)) }
            return .array(items)
        case .group(let fields, _):
            guard let group = try slice("a group") else { return .null }
            var reader = Reader(bytes: group, box: box)
            return try reader.section(fields)
        case .optional(let inner):
            switch try byte() {
            case 0: return .null
            case 1: return try value(inner)
            default: throw damaged("a value that is neither there nor missing")
            }
        case .added(let inner, _):
            return try value(inner)
        }
    }

    // The bytes of something written with its length first, or nil for -1.
    private mutating func slice(_ what: String) throws(FormatError) -> ArraySlice<UInt8>? {
        let length = try varint()
        if length == -1 { return nil }
        guard length >= 0, length <= Int64(bytes.endIndex - position) else { throw damaged("\(what) longer than the box") }
        defer { position += Int(length) }
        return bytes[position..<(position + Int(length))]
    }

    private mutating func byte() throws(FormatError) -> UInt8 {
        guard position < bytes.endIndex else { throw damaged("it ends too soon") }
        defer { position += 1 }
        return bytes[position]
    }

    private mutating func varint() throws(FormatError) -> Int64 {
        var zigzag: UInt64 = 0
        var shift: UInt64 = 0
        while shift < 64 {
            let next = try byte()
            zigzag |= UInt64(next & 0x7F) << shift
            if next & 0x80 == 0 {
                return Int64(bitPattern: zigzag >> 1) ^ -Int64(bitPattern: zigzag & 1)
            }
            shift += 7
        }
        throw damaged("a number too long")
    }
}
