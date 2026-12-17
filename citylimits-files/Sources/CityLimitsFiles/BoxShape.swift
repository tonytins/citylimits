/// The shape of a section of a city: its fields in order and the kind of each. A box writes its
/// fields in this order, and the JSON mirror writes the same ones by name.
///
/// In a box, whole numbers are zigzag varints (seven bits a byte), a yes or no a byte, text its
/// UTF-8 length then its bytes (-1 for none), a list its count then its items, a nested section a
/// byte saying it's there (1) or missing (0) then its fields, and a number that may be missing the
/// same byte then the number.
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
    /// A section that may be missing.
    case object([(String, Shape)])
    /// A number or yes-or-no that may be missing.
    case optional(Shape)
}

/// What one type of box holds: its fields in order, by the shapes a save's sections use. Only
/// the box itself can gain fields, at its end, each with the value an older file is read as
/// having; the entries of a list inside it can't, since nothing says where each ends.
public struct BoxShape: Sendable {
    public let type: String
    /// The box's name in the JSON mirror and in messages.
    public let name: String
    public let isCritical: Bool
    public let fields: [(String, Shape)]
    public let added: [(name: String, shape: Shape, default: JSON)]

    public init(
        _ type: String, _ name: String, isCritical: Bool = false, fields: [(String, Shape)],
        added: [(name: String, shape: Shape, default: JSON)] = []
    ) {
        self.type = type
        self.name = name
        self.isCritical = isCritical
        self.fields = fields
        self.added = added
    }

    private var allFields: [(String, Shape)] { fields + added.map { ($0.name, $0.shape) } }

    /// The box with these fields, which must be ones its shape has. `path` names them in messages.
    public func box(_ value: JSON, at path: String? = nil) throws(FormatError) -> CityContainer.Box {
        let filled = fillingIn(value)
        try SectionCodec.check(filled, .object(allFields), at: path ?? name)
        return try CityContainer.Box(
            type: type, flags: isCritical ? CityContainer.Box.criticalFlag : 0, contents: SectionCodec.encode(filled, allFields))
    }

    /// A box's fields, with the ones it doesn't have filled in, and whether it has more after
    /// them, which a newer version added and which are lost if this version writes the box again.
    public func read(_ box: CityContainer.Box) throws(FormatError) -> (value: JSON, hasNewerFields: Bool) {
        let (value, isWhole) = try SectionCodec.decodeStart(box.contents[...], fields, added: added.map { ($0.name, $0.shape) }, chunk: type)
        return (fillingIn(value), !isWhole)
    }

    private func fillingIn(_ value: JSON) -> JSON {
        guard case .object(var found) = value else { return value }
        for field in added where !found.contains(where: { $0.key == field.name }) { found.append((field.name, field.default)) }
        return .object(found)
    }
}

/// Writes and reads a section's fields as bytes, by its shape.
enum SectionCodec {
    static func encode(_ value: JSON, _ shape: [(String, Shape)]) -> [UInt8] {
        var bytes: [UInt8] = []
        writeFields(value, shape, into: &bytes)
        return bytes
    }

    /// Reads a section that may end early, before any of its `added` fields, or go on past the
    /// last of them, and says whether it was read whole.
    static func decodeStart(
        _ bytes: ArraySlice<UInt8>, _ shape: [(String, Shape)], added: [(String, Shape)], chunk: String
    ) throws(FormatError) -> (value: JSON, isWhole: Bool) {
        var reader = Reader(bytes: bytes, chunk: chunk)
        guard case .object(var fields) = try reader.fields(shape) else { return (.null, false) }
        for (name, kind) in added where !reader.atEnd { fields.append((name, try reader.value(kind))) }
        return (.object(fields), reader.atEnd)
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
        case .object(let shapes):
            if value == .null { return }
            var fields = try JSONFields(value, at: path)
            for (name, kind) in shapes {
                // A missing field and one that is null aren't the same, so null is checked as a value.
                guard fields.keys.contains(name) else { throw FormatError("\(path).\(name): is required.") }
                try check(fields.value(name) ?? .null, kind, at: "\(path).\(name)")
            }
            try fields.finish(noun: "the box has")
        case .optional(let inner):
            if value != .null { try check(value, inner, at: path) }
        }
    }

    private static func field(_ value: JSON, _ name: String) -> JSON {
        guard case .object(let fields) = value else { return .null }
        return fields.first { $0.key == name }?.value ?? .null
    }

    private static func writeFields(_ value: JSON, _ shape: [(String, Shape)], into bytes: inout [UInt8]) {
        for (name, kind) in shape { write(field(value, name), kind, into: &bytes) }
    }

    private static func write(_ value: JSON, _ shape: Shape, into bytes: inout [UInt8]) {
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
            write(value, .list(.int32), into: &bytes)
        case .list(let item):
            let items: [JSON] = if case .array(let items) = value { items } else { [] }
            writeVarint(Int64(items.count), into: &bytes)
            for each in items { write(each, item, into: &bytes) }
        case .object(let fields):
            guard case .object = value else {
                bytes.append(0)
                return
            }
            bytes.append(1)
            writeFields(value, fields, into: &bytes)
        case .optional(let inner):
            guard value != .null else {
                bytes.append(0)
                return
            }
            bytes.append(1)
            write(value, inner, into: &bytes)
        }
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

    private struct Reader {
        let bytes: ArraySlice<UInt8>
        let chunk: String
        var position: Int

        init(bytes: ArraySlice<UInt8>, chunk: String) {
            self.bytes = bytes
            self.chunk = chunk
            position = bytes.startIndex
        }

        var atEnd: Bool { position == bytes.endIndex }

        func damaged(_ what: String) -> FormatError { FormatError("\(chunk): is damaged: \(what).") }

        mutating func fields(_ shape: [(String, Shape)]) throws(FormatError) -> JSON {
            var fields: [(key: String, value: JSON)] = []
            for (name, kind) in shape { fields.append((name, try value(kind))) }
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
                let length = try varint()
                if length == -1 { return .null }
                guard length >= 0, length <= Int64(bytes.endIndex - position) else { throw damaged("text longer than the chunk") }
                let end = position + Int(length)
                defer { position = end }
                return .string(String(decoding: bytes[position..<end], as: UTF8.self))
            case .ints:
                return try value(.list(.int32))
            case .list(let item):
                // Every item takes a byte at least, so a count beyond what's left is damage, not a
                // reason to allocate.
                let count = try varint()
                guard count >= 0, count <= Int64(bytes.endIndex - position) else { throw damaged("a list longer than the chunk") }
                var items: [JSON] = []
                items.reserveCapacity(Int(count))
                for _ in 0..<Int(count) { items.append(try value(item)) }
                return .array(items)
            case .object(let fields):
                switch try byte() {
                case 0: return .null
                case 1: return try self.fields(fields)
                default: throw damaged("a section that is neither there nor missing")
                }
            case .optional(let inner):
                switch try byte() {
                case 0: return .null
                case 1: return try value(inner)
                default: throw damaged("a value that is neither there nor missing")
                }
            }
        }

        mutating func byte() throws(FormatError) -> UInt8 {
            guard position < bytes.endIndex else { throw damaged("it ends too soon") }
            defer { position += 1 }
            return bytes[position]
        }

        mutating func varint() throws(FormatError) -> Int64 {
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
}
