import Foundation
import Testing

@testable import CityLimitsFiles

enum Fixtures {
    static func url(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name)")
    }
}

/// The file cities and challenges are kept in from Hakone, and its JSON mirror. The boxes here are
/// made up, since the container doesn't care what is in them.
struct CityContainerTests {
    static let cityShape = BoxShape("CITY", "city", isCritical: true, fields: [("name", .string), ("seed", .int32)])
    static let dealsShape = BoxShape("DEAL", "deals", fields: [("deals", .list(.object([("side", .string), ("power", .int64)]))), ("tax", .double)])
    static let shapes = [cityShape, dealsShape]
    static let city = JSON.object([("name", .string("Hakone")), ("seed", .int(-7))])
    static let deals = JSON.object([("deals", .array([.object([("side", .string("north")), ("power", .int(300))])])), ("tax", .number("1.5"))])

    static func body() throws -> MicropolisBody {
        try MicropolisBody([UInt8](Data(contentsOf: Fixtures.url("Bridgeport.cty")))[...])
    }

    static func file(_ kind: CityContainer.Kind = .city, adding boxes: [CityContainer.Box] = []) throws -> CityContainer {
        try CityContainer(kind, body: body(), boxes: [cityShape.box(city), dealsShape.box(deals)] + boxes)
    }

    static func box(_ type: String, critical: Bool = false, _ contents: [UInt8] = [1, 2, 3]) throws -> CityContainer.Box {
        try CityContainer.Box(type: type, flags: critical ? 1 : 0, contents: contents)
    }

    // The bytes with a right checksum, so what is wrong with them is what is found.
    static func sealed(_ bytes: [UInt8]) -> [UInt8] {
        var bytes = Array(bytes.dropLast(4))
        BigEndian.append32(CRC32.compute(bytes), to: &bytes)
        return bytes
    }

    // MARK: The container

    @Test func theBodyIsTheMicropolisCityByteForByte() throws {
        let original = [UInt8](try Data(contentsOf: Fixtures.url("Bridgeport.cty")))
        #expect(original.count == MicropolisBody.bytes)
        #expect(MicropolisBody.bytes == 27120)
        #expect(try MicropolisBody(original[...]).encoded() == original)
        #expect(Array(try Self.file().encoded().prefix(MicropolisBody.bytes)) == original)
    }

    // The layout, byte by byte, so a change to it can't go unnoticed.
    @Test func theTrailerIsLaidOutAsDocumented() throws {
        let bytes = try CityContainer(.city, body: Self.body(), boxes: [Self.box("ABC1", critical: true)]).encoded()
        let trailer = Array(bytes[MicropolisBody.bytes...])
        #expect(Array(trailer.dropLast(4)) == [
            0x89, 0x43, 0x54, 0x59, 0x58, 0x0D, 0x0A, 0x1A, 0x0A, // the signature, CTYX
            0, 1, // the version
            0x41, 0x42, 0x43, 0x31, 1, 0, 0, 0, 3, 1, 2, 3, // a critical box of three bytes
        ])
        // CRC-32's published check value.
        #expect(CRC32.compute(Array("123456789".utf8)) == 0xCBF4_3926)
        #expect(Array(trailer.suffix(4)) == withUnsafeBytes(of: CRC32.compute(bytes.dropLast(4)).bigEndian, Array.init))
        let challenge = try CityContainer(.challenge, body: Self.body(), boxes: []).encoded()
        #expect(Array(challenge[MicropolisBody.bytes...].prefix(9)) == [0x89, 0x53, 0x43, 0x4E, 0x58, 0x0D, 0x0A, 0x1A, 0x0A])
    }

    @Test(arguments: CityContainer.Kind.allCases)
    func aFileComesBackAsItWas(kind: CityContainer.Kind) throws {
        let file = try Self.file(kind, adding: [Self.box("EMTY", [])])
        let read = try CityContainer.read(file.encoded(), as: kind)
        #expect(read == file)
        #expect(read["DEAL"]?.contents == file.boxes[1].contents)
        #expect(read["NONE"] == nil)
    }

    // An older version takes what it knows and writes the rest back byte for byte, flags and all.
    @Test func anUnknownBoxIsKeptByteForByte() throws {
        let weather = try CityContainer.Box(type: "WTHR", flags: 0b1000_0010, contents: Array(0...255))
        let newer = try Self.file(adding: [weather])
        let read = try CityContainer.read(newer.encoded(), as: .city)
        let kept = try read.unknownBoxes(knowing: ["CITY", "DEAL"])
        #expect(kept == [weather])
        let again = try CityContainer(.city, body: read.body, boxes: [Self.cityShape.box(Self.city), Self.dealsShape.box(Self.deals)] + kept)
        #expect(again.encoded() == newer.encoded())
    }

    @Test func anUnknownCriticalBoxIsRefusedByName() throws {
        let newer = try Self.file(adding: [Self.box("WTHR"), Self.box("DPTH", critical: true)])
        let read = try CityContainer.read(newer.encoded(), as: .city)
        #expect(throws: FormatError("DPTH: a newer CityLimits saved this city with a part it can't be opened without. Open it in that version.")) {
            try read.unknownBoxes(knowing: ["CITY", "DEAL"])
        }
        // One that is known is no trouble.
        #expect(try read.unknownBoxes(knowing: ["CITY", "DEAL", "DPTH"]).map(\.type) == ["WTHR"])
    }

    @Test func anotherKindOfFileIsRefused() throws {
        #expect(throws: FormatError("The file is a CityLimits challenge, not a city.")) { try CityContainer.read(Self.file(.challenge).encoded(), as: .city) }
        #expect(throws: FormatError("The file is a CityLimits city, not a challenge.")) { try CityContainer.read(Self.file().encoded(), as: .challenge) }
        #expect(throws: FormatError("The file is a plain Micropolis city, with nothing of CityLimits' in it.")) {
            try CityContainer.read(Self.body().encoded(), as: .city)
        }
        for bytes in [[], Array("FORM SCDH".utf8)] {
            #expect(throws: FormatError("The file isn't a CityLimits city, or it's damaged.")) { try CityContainer.read(bytes, as: .city) }
        }
        // A save from before version 1 is known by its start.
        #expect(throws: CityContainer.older) { try CityContainer.read(Array("CLCITY".utf8) + Array(repeating: 0, count: 40_000), as: .city) }
    }

    @Test func aLaterVersionIsRefusedBeforeItsChecksum() throws {
        var bytes = try Self.file().encoded()
        bytes[MicropolisBody.bytes + 10] = 2
        #expect(throws: FormatError("The file is a version 2 city; this CityLimits reads up to version 1. Open it in a newer one.")) {
            try CityContainer.read(bytes, as: .city)
        }
        bytes[MicropolisBody.bytes + 10] = 0
        #expect(throws: FormatError("The file is damaged: there is no version 0.")) { try CityContainer.read(bytes, as: .city) }
    }

    // Any byte changed, and the file cut short anywhere in its trailer, is refused, not crashed on.
    @Test func damageAnywhereIsRefused() throws {
        let bytes = try CityContainer(.city, body: Self.body(), boxes: [Self.cityShape.box(Self.city), Self.dealsShape.box(Self.deals)]).encoded()
        for index in Array(stride(from: 0, to: MicropolisBody.bytes, by: 997)) + Array(MicropolisBody.bytes..<bytes.count) {
            var damaged = bytes
            damaged[index] ^= 0x10
            #expect(throws: FormatError.self, "byte \(index) changed") { try CityContainer.read(damaged, as: .city) }
        }
        for count in (MicropolisBody.bytes - 1)..<bytes.count {
            #expect(throws: FormatError.self, "cut to \(count) bytes") { try CityContainer.read(Array(bytes.prefix(count)), as: .city) }
        }
    }

    // Wrong in a way the checksum doesn't show, as from a program that writes the format badly.
    static let wrongBoxes: [(bytes: [UInt8], message: String)] = [
        ([0x41], "The file ends partway through a box, at byte 27131."),
        (Array("ab c".utf8) + [0, 0, 0, 0, 0], "The file has something that isn't a box, at byte 27131."),
        (Array("ABCD".utf8) + [0, 0xFF, 0xFF, 0xFF, 0xFF], "ABCD: says it is 4294967295 bytes, more than the file has left."),
        (Array("ABCD".utf8) + [0, 0, 0, 0, 1], "ABCD: says it is 1 bytes, more than the file has left."),
        (Array("ABCD".utf8) + [0, 0, 0, 0, 0] + Array("ABCD".utf8) + [0, 0, 0, 0, 0], "ABCD: the file holds it twice."),
    ]

    @Test(arguments: wrongBoxes)
    func badlyMadeBoxesAreRefused(bytes: [UInt8], message: String) throws {
        let empty = try CityContainer(.city, body: Self.body(), boxes: []).encoded()
        #expect(throws: FormatError(message)) { try CityContainer.read(Self.sealed(empty.dropLast(4) + bytes + [0, 0, 0, 0]), as: .city) }
    }

    // MARK: A box's fields

    // The same box as a version that added a field to it has it.
    static let newerCityShape = BoxShape(
        "CITY", "city", isCritical: true, fields: cityShape.fields, added: [(name: "motto", shape: .string, default: .string("None yet"))])

    @Test func aFieldAddedLaterHasADefaultInAnOlderFile() throws {
        let (value, hasNewerFields) = try Self.newerCityShape.read(Self.cityShape.box(Self.city))
        #expect(value == .object([("name", .string("Hakone")), ("seed", .int(-7)), ("motto", .string("None yet"))]))
        #expect(!hasNewerFields)
    }

    @Test func anOlderVersionReadsTheFieldsItKnowsAndSaysThereAreMore() throws {
        let newer = try Self.newerCityShape.box(.object([("name", .string("Hakone")), ("seed", .int(-7)), ("motto", .string("Hot springs"))]))
        let (value, hasNewerFields) = try Self.cityShape.read(newer)
        #expect(value == Self.city)
        #expect(hasNewerFields)
    }

    @Test func aBoxThatEndsInsideItsFieldsIsRefused() throws {
        let short = try CityContainer.Box(type: "CITY", flags: 1, contents: Self.cityShape.box(Self.city).contents.dropLast())
        #expect(throws: FormatError("CITY: is damaged: it ends too soon.")) { try Self.cityShape.read(short) }
    }

    // MARK: The mirror

    @Test(arguments: CityContainer.Kind.allCases)
    func theMirrorComesBackAsTheSameFile(kind: CityContainer.Kind) throws {
        let newerCity = try CityContainer.Box(type: "WTHR", flags: 0b10, contents: Array(0...255))
        let file = try Self.file(kind, adding: [newerCity])
        let text = try CityMirror.json(file, shapes: Self.shapes).text()
        #expect(text.contains(#""name": "Hakone""#))
        let again = try CityMirror.file(JSON.parse(text), shapes: Self.shapes)
        #expect(again == file)
        #expect(again.encoded() == file.encoded())
        // Even to a version that knows none of its boxes.
        #expect(try CityMirror.file(JSON.parse(CityMirror.json(file, shapes: []).text()), shapes: []) == file)
    }

    // A box with a newer version's fields, or an older one's without some, is kept exactly.
    @Test func theMirrorLosesNoFieldsFromAnotherVersion() throws {
        let older = try Self.file()
        let newer = try CityContainer(.city, body: Self.body(), boxes: [Self.newerCityShape.box(Self.city)])
        #expect(try CityMirror.file(CityMirror.json(older, shapes: [Self.newerCityShape]), shapes: [Self.newerCityShape]) == older)
        #expect(try CityMirror.file(CityMirror.json(newer, shapes: Self.shapes), shapes: Self.shapes) == newer)
    }

    static let wrongMirrors: [(find: String, replace: String, message: String)] = [
        (#""format": "ctyx""#, #""format": "cty""#, #"format: needs "ctyx" or "scn", not "cty"."#),
        (#""version": 1"#, #""version": 2"#, "version: needs 1, not 2."),
        (#""seed": -7"#, #""seed": "seven""#, "boxes[0].city.seed: needs a whole number."),
        (#""seed": -7"#, #""seed": 3000000000"#, "boxes[0].city.seed: needs a number from -2147483648 to 2147483647, not 3000000000."),
        (#""seed": -7"#, #""seeds": -7"#, "boxes[0].city.seed: is required."),
        (#""seed": -7"#, #""seed": -7, "x": 1"#, "boxes[0].city.x: is not a field the box has."),
        (#""power": 300"#, #""power": null"#, "boxes[1].deals.deals[0].power: needs a whole number."),
        (#""type": "DEAL""#, #""type": "CITY""#, "boxes[1].city: is required."),
        (#""type": "DEAL""#, #""type": "WTHR""#, "boxes[1]: needs data, since this CityLimits doesn't know the fields of a WTHR box."),
        (#""flags": 1"#, #""flags": 256"#, "boxes[0].flags: needs a number from 0 to 255, not 256."),
        (#""crime": [ "#, #""crime": [ 70000, "#, "histories.crime: needs 240 numbers, not 241."),
        (#""settings": [ "#, #""settings": [ 1, "#, "settings: needs 120 numbers, not 121."),
        (#""boxes": ["#, #""cheats": true, "boxes": ["#, "cheats: is not a field this file has."),
    ]

    @Test(arguments: wrongMirrors)
    func aWrongMirrorIsRefusedSayingWhere(find: String, replace: String, message: String) throws {
        let text = try CityMirror.json(Self.file(), shapes: Self.shapes).text()
        let range = try #require(text.range(of: find))
        let changed = try JSON.parse(text.replacingCharacters(in: range, with: replace))
        #expect(throws: FormatError(message)) { try CityMirror.file(changed, shapes: Self.shapes) }
    }
}
