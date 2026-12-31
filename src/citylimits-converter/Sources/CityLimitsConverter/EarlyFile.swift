import CityLimitsFiles

/// A city or a challenge as CityLimits 0.6 and 0.7 wrote it, before version 1 of the file was
/// finished. It has the same fields as a finished one, with some in boxes of their own, and a group
/// begins with a byte saying it's there rather than its length.
enum EarlyFile {
    /// The finished file with everything an early one holds. A part no CityLimits has written is
    /// refused rather than dropped.
    static func finished(_ bytes: [UInt8], as kind: CityContainer.Kind) throws(FormatError) -> CityContainer {
        let early = try CityContainer.readEarly(bytes, as: kind)
        let unknown = try early.unknownBoxes(knowing: Set(boxes.map(\.type)))
        var parts: [String: JSON] = [:]
        for (type, fields) in boxes {
            guard let box = early[type] else { continue }
            var reader = EarlyReader(box)
            parts[type] = .object(try reader.fields(fields))
            guard reader.atEnd else { throw FormatError("\(type): has more in it than any early version wrote.") }
        }
        for (main, others) in [("CITY", ["IDNT", "MODS"]), ("BUDG", ["ORDN"]), ("NBRS", ["NEXT", "MONY", "CTRC"]), ("RSME", ["VHCL"])] where parts[main] == nil {
            if let stray = others.first(where: { parts[$0] != nil }) {
                throw FormatError("\(stray): is there without \(main), where it belongs now, which no City Limits wrote.")
            }
        }

        let values: [(BoxShape, JSON?)] = [
            (CityBoxes.scenario, parts["SCEN"]), (CityBoxes.city, city(parts)), (CityBoxes.budget, try budget(parts)),
            (CityBoxes.neighbours, neighbours(parts)), (CityBoxes.challenge, parts["CHAL"]), (CityBoxes.zoneTypes, parts["ZTYP"]),
            (CityBoxes.resume, resume(parts)),
        ]
        var finished: [CityContainer.Box] = []
        for case (let shape, let value?) in values { finished.append(try shape.box(value)) }
        return try CityContainer(kind, body: early.body, boxes: finished + unknown)
    }

    // MARK: The boxes there were

    private static let boxes: [(type: String, fields: [(String, Shape)])] = [
        ("SCEN", CityBoxes.scenario.fields),
        ("CITY", [("name", .string), ("seed", .int32), ("founded", .int32)]),
        ("IDNT", [("id", .string)]),
        ("MODS", [("mods", .list(.group([("id", .string), ("name", .string), ("version", .string)])))]),
        ("BUDG", [
            ("taxEffect", .int32), ("roadEffect", .int32), ("fireEffect", .int32), ("policeEffect", .int32),
            ("taxFund", .int64), ("roadFund", .int64), ("fireFund", .int64), ("policeFund", .int64), ("cut", .bool),
            ("lastYear", .group(budgetYear)), ("estimated", .group(budgetYear)),
        ]),
        ("ORDN", [("enacted", .list(.string))] + funds),
        ("NBRS", neighbourFields.filter { !["nextDoor", "money", "contracts"].contains($0.0) } + funds),
        ("NEXT", neighbourFields.filter { $0.0 == "nextDoor" }),
        ("MONY", neighbourFields.filter { $0.0 == "money" }),
        ("CTRC", neighbourFields.filter { $0.0 == "contracts" }),
        ("CHAL", CityBoxes.challenge.fields),
        ("VHCL", vehicleFields),
        ("ZTYP", CityBoxes.zoneTypes.fields),
        ("RSME", CityBoxes.resume.fields.filter { $0.0 != "vehicles" }),
    ]
    private static let budgetYear: [(String, Shape)] = [
        ("taxRate", .int32), ("taxIncome", .int32), ("roadRequest", .int32), ("roadFunded", .int32),
        ("fireRequest", .int32), ("fireFunded", .int32), ("policeRequest", .int32), ("policeFunded", .int32), ("cut", .bool),
    ]
    // The ordinances' money and the deals', each with a list of the income and the cost for a year.
    private static let funds: [(String, Shape)] = [("incomeFund", .int64), ("costFund", .int64), ("lastYear", .ints), ("estimated", .ints)]
    private static let neighbourFields = CityBoxes.neighbours.fields
    private static let vehicleFields: [(String, Shape)] = [("plane", .ints), ("helicopter", .ints), ("ship", .ints)]

    // MARK: Where each goes

    private static func adding(_ more: [(key: String, value: JSON)], to value: JSON?) -> JSON? {
        guard case .object(let fields)? = value else { return nil }
        return .object(fields + more)
    }

    private static func city(_ parts: [String: JSON]) -> JSON? {
        adding([("id", parts["IDNT"]?.field("id") ?? .null), ("mods", parts["MODS"]?.field("mods") ?? .array([]))], to: parts["CITY"])
    }

    private static func budget(_ parts: [String: JSON]) throws(FormatError) -> JSON? {
        guard case .object(let fields)? = parts["BUDG"] else { return nil }
        // What a part earned and cost in a year the budget has. One too young to have it has no list.
        func amounts(_ type: String, _ year: String) throws(FormatError) -> (income: JSON, cost: JSON) {
            guard case .array(let amounts)? = parts[type]?.field(year), !amounts.isEmpty else { return (.int(0), .int(0)) }
            guard amounts.count == 2 else { throw FormatError("\(type).\(year): needs the income and the cost.") }
            return (amounts[0], amounts[1])
        }
        var moved: [(key: String, value: JSON)] = []
        for (key, value) in fields {
            guard ["lastYear", "estimated"].contains(key) else {
                moved.append((key, value))
                continue
            }
            let (ordinances, deals) = (try amounts("ORDN", key), try amounts("NBRS", key))
            moved.append((key, adding([
                ("ordinanceIncome", ordinances.income), ("ordinanceCost", ordinances.cost), ("dealIncome", deals.income), ("dealCost", deals.cost),
            ], to: value) ?? .null))
        }
        func fund(_ type: String, _ name: String) -> JSON { parts[type]?.field(name) ?? .int(0) }
        return .object(moved + [
            ("ordinanceIncomeFund", fund("ORDN", "incomeFund")), ("ordinanceCostFund", fund("ORDN", "costFund")),
            ("dealIncomeFund", fund("NBRS", "incomeFund")), ("dealCostFund", fund("NBRS", "costFund")),
            ("ordinances", parts["ORDN"]?.field("enacted") ?? .array([])),
        ])
    }

    private static func neighbours(_ parts: [String: JSON]) -> JSON? {
        guard case .object(let fields)? = parts["NBRS"] else { return nil }
        return .object(fields.filter { field in !funds.contains { $0.0 == field.key } } + [
            ("nextDoor", parts["NEXT"]?.field("nextDoor") ?? .array([])), ("money", parts["MONY"]?.field("money") ?? .array([])),
            ("contracts", parts["CTRC"]?.field("contracts") ?? .array([])),
        ])
    }

    private static func resume(_ parts: [String: JSON]) -> JSON? {
        adding([("vehicles", parts["VHCL"] ?? .object(vehicleFields.map { ($0.0, .array([])) }))], to: parts["RSME"])
    }
}

/// Reads the fields of an early box.
private struct EarlyReader {
    private let type: String
    private let bytes: [UInt8]
    private var position = 0

    init(_ box: CityContainer.Box) {
        (type, bytes) = (box.type, box.contents)
    }

    var atEnd: Bool { position == bytes.count }

    private func damaged(_ what: String) -> FormatError { FormatError("\(type): is damaged: \(what).") }

    /// The fields of a shape in turn, less those added to it since, which an early box hasn't got.
    mutating func fields(_ shape: [(String, Shape)]) throws(FormatError) -> [(key: String, value: JSON)] {
        var fields: [(key: String, value: JSON)] = []
        for (name, kind) in shape {
            if case .added = kind { continue }
            fields.append((name, try value(kind)))
        }
        return fields
    }

    private mutating func value(_ shape: Shape) throws(FormatError) -> JSON {
        switch shape {
        case .int32, .int64, .added: return .number(String(try number()))
        case .bool: return .bool(try flag())
        case .double:
            let double = Double(bitPattern: UInt64(bitPattern: try number()))
            guard double.isFinite else { throw damaged("a number that isn't finite") }
            return .number(String(double))
        case .string:
            let length = try number()
            if length == -1 { return .null }
            guard length >= 0, length <= Int64(bytes.count - position) else { throw damaged("text longer than the box") }
            defer { position += Int(length) }
            return .string(String(decoding: bytes[position..<(position + Int(length))], as: UTF8.self))
        case .ints: return try value(.list(.int32))
        case .list(let item):
            let count = try number()
            guard count >= 0, count <= Int64(bytes.count - position) else { throw damaged("a list longer than the box") }
            var items: [JSON] = []
            for _ in 0..<Int(count) { items.append(try value(item)) }
            return .array(items)
        case .group(let inner, _): return try flag() ? .object(fields(inner)) : .null
        case .optional(let inner): return try flag() ? value(inner) : .null
        }
    }

    private mutating func flag() throws(FormatError) -> Bool {
        switch try byte() {
        case 0: return false
        case 1: return true
        default: throw damaged("a yes or no that is neither")
        }
    }

    private mutating func byte() throws(FormatError) -> UInt8 {
        guard position < bytes.count else { throw damaged("it ends too soon") }
        defer { position += 1 }
        return bytes[position]
    }

    private mutating func number() throws(FormatError) -> Int64 {
        var zigzag: UInt64 = 0
        for shift in stride(from: UInt64(0), to: 64, by: 7) {
            let next = try byte()
            zigzag |= UInt64(next & 0x7F) << shift
            if next & 0x80 == 0 { return Int64(bitPattern: zigzag >> 1) ^ -Int64(bitPattern: zigzag & 1) }
        }
        throw damaged("a number too long")
    }
}
