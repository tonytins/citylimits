import Foundation
import Testing

@testable import CityLimitsCore

/// The written spec of the city file, `docs/city-file.md`, and its JSON schema, against the fields
/// the code reads and writes. A box or a field added to the code has to be added to both.
struct CitySchemaTests {
    private static let docs = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("docs")
    private static let shapes = CityBoxes.shapes(of: .challenge)

    private static func fields(of box: BoxShape) -> [(String, Shape)] { box.fields + box.added.map { ($0.name, $0.shape) } }

    // MARK: The schema

    @Test func theSchemaHasEveryBoxAndItsFieldsInOrder() throws {
        let schema = try JSON.parse(String(contentsOf: Self.docs.appendingPathComponent("schemas/city-file.v1.schema.json"), encoding: .utf8))
        let parts = schema.field("$defs")
        guard case .object(let names) = parts else { throw FormatError("The schema has no $defs.") }
        #expect(names.map(\.key).filter { $0.hasPrefix("box") } == Self.shapes.map { "box\($0.type)" })
        for shape in Self.shapes {
            let box = parts.field("box\(shape.type)").field("properties")
            #expect(box.field("type").field("const") == .string(shape.type))
            #expect(box.field(shape.name).field("$ref") == .string("#/$defs/\(shape.name)"))
            Self.expect(parts.field(shape.name), describes: .object(Self.fields(of: shape)), at: shape.name, mayBeMissing: false)
        }
    }

    private static func expect(_ schema: JSON, describes shape: Shape, at path: String, mayBeMissing: Bool) {
        func expectType(_ name: String, orNull: Bool = false) {
            let type: JSON = orNull ? .array([.string(name), .string("null")]) : .string(name)
            #expect(schema.field("type") == type, "\(path)")
        }
        switch shape {
        case .int32, .int64: expectType("integer", orNull: mayBeMissing)
        case .bool: expectType("boolean", orNull: mayBeMissing)
        case .double: expectType("number", orNull: mayBeMissing)
        // Text can always be missing in the file, and the schema says which a city may do without.
        case .string: #expect([.string("string"), .array([.string("string"), .string("null")])].contains(schema.field("type")), "\(path)")
        case .ints: expect(schema, describes: .list(.int32), at: path, mayBeMissing: false)
        case .list(let item):
            expectType("array")
            expect(schema.field("items"), describes: item, at: "\(path)[]", mayBeMissing: false)
        case .optional(let inner): expect(schema, describes: inner, at: path, mayBeMissing: true)
        case .object(let fields):
            #expect([.string("object"), .array([.string("object"), .string("null")])].contains(schema.field("type")), "\(path)")
            guard case .object(let properties) = schema.field("properties") else {
                Issue.record("\(path) has no properties")
                return
            }
            #expect(properties.map(\.key) == fields.map(\.0), "\(path)")
            #expect(schema.field("required") == .array(fields.map { .string($0.0) }), "\(path)")
            #expect(schema.field("additionalProperties") == .bool(false), "\(path)")
            for (name, kind) in fields { expect(schema.field("properties").field(name), describes: kind, at: "\(path).\(name)", mayBeMissing: false) }
        }
    }

    // MARK: The page

    @Test(arguments: CityBoxes.shapes(of: .challenge).map(\.type))
    func thePageNamesEveryFieldOfABox(type: String) throws {
        let page = try String(contentsOf: Self.docs.appendingPathComponent("city-file.md"), encoding: .utf8)
        let shape = try #require(Self.shapes.first { $0.type == type })
        let start = try #require(page.range(of: "\n### \(type)\n"), "the page has no section for \(type)")
        let rest = page[start.upperBound...]
        let section = rest[..<(rest.range(of: "\n## ")?.lowerBound ?? rest.endIndex)].components(separatedBy: "\n### ")[0]
        let missing = Self.names(in: .object(Self.fields(of: shape))).filter { !section.contains("`\($0)`") }
        #expect(missing.isEmpty)
        #expect(page.contains("[`\(type)`](#\(type.lowercased()))") && page.contains("`\(shape.name)`"))
    }

    private static func names(in shape: Shape) -> [String] {
        switch shape {
        case .object(let fields): fields.flatMap { [$0.0] + names(in: $0.1) }
        case .list(let item), .optional(let item): names(in: item)
        default: []
        }
    }
}
