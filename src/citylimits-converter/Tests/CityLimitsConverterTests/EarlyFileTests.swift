import Foundation
import Testing

@testable import CityLimitsFiles
@testable import CityLimitsConverter

/// Files 0.7 wrote, made finished ones. Between them they have every early box but `MODS`: a city
/// from a region, a port with a ship about, one played as a challenge with a mod's zones, and a
/// challenge.
struct EarlyFileTests {
    private static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

    private static func early(_ name: String) throws -> [UInt8] { try DiskFile.read(fixtures.appendingPathComponent(name)) }

    private static func kind(_ name: String) -> CityContainer.Kind { name.hasSuffix(".scn") ? .challenge : .city }

    // The size and the checksum of what 1.1 writes of the same city. A file's checksum covers all of it.
    @Test(arguments: [
        ("region.ctyx", 57_912, 0xF0BB481D),
        ("hotels.ctyx", 57_854, 0x6A176CCA),
        ("port.ctyx", 57_698, 0x2743F3CF),
        ("aftershock.scn", 59_597, 0xF01A2BF3),
    ])
    func itComesOutAsTheGameWouldWriteIt(name: String, size: Int, checksum: UInt32) throws {
        let bytes = try Self.early(name)
        #expect(CityContainer.isEarly(bytes))
        let finished = try EarlyFile.finished(bytes, as: Self.kind(name)).encoded()
        #expect(finished.count == size && BigEndian.read32(finished, size - 4) == checksum)
        #expect(Array(finished.prefix(MicropolisBody.bytes)) == Array(bytes.prefix(MicropolisBody.bytes)))
        #expect(!CityContainer.isEarly(finished))
        _ = try CityBoxes.read(CityContainer.read(finished, as: Self.kind(name)))
    }

    // MARK: Boxes made up here

    private static let name: [UInt8] = [4, 0x48, 0x69, 13, 0xD8, 0x1D] // "Hi", -7, 1900

    private static func file(_ boxes: [(type: String, contents: [UInt8])], critical: Bool = false) throws -> [UInt8] {
        let body = try MicropolisBody(Self.early("port.ctyx")[..<MicropolisBody.bytes])
        let finished = try CityContainer(.city, body: body, boxes: boxes.map { try .init(type: $0.type, flags: critical ? 1 : 0, contents: $0.contents) }).encoded()
        let spare = MicropolisBody.bytes + 11
        var bytes = Array(finished[..<spare] + finished[(spare + 5)...].dropLast(4))
        BigEndian.append32(CRC32.compute(bytes), to: &bytes)
        return bytes
    }

    @Test func theModsAndTheIDGoWithTheName() throws {
        // One mod, "a" called "A", with no version.
        let finished = try EarlyFile.finished(Self.file([("CITY", Self.name), ("IDNT", [4, 0x75, 0x31]), ("MODS", [2, 1, 2, 0x61, 2, 0x41, 1])]), as: .city)
        #expect(finished.boxes.map(\.type) == ["CITY"])
        #expect(try CityBoxes.city.read(finished.boxes[0]).value == .object([
            ("name", .string("Hi")), ("seed", .int(-7)), ("founded", .int(1900)), ("id", .string("u1")),
            ("mods", .array([.object([("id", .string("a")), ("name", .string("A")), ("version", .null)])])), ("mayor", .null),
        ]))
        // One from before ids, with none.
        let older = try EarlyFile.finished(Self.file([("CITY", Self.name)]), as: .city)
        let value = try CityBoxes.city.read(older.boxes[0]).value
        #expect(value.field("id") == .null && value.field("mods") == .array([]))
    }

    @Test func aCityWithNoBoxesOrOnesNobodyKnowsKeepsThem() throws {
        #expect(try EarlyFile.finished(Self.file([]), as: .city).boxes.isEmpty)
        #expect(try EarlyFile.finished(Self.file([("WTHR", [1, 2])]), as: .city).boxes.map(\.contents) == [[1, 2]])
        #expect(throws: FormatError.self) { try EarlyFile.finished(Self.file([("WTHR", [1, 2])], critical: true), as: .city) }
    }

    @Test(arguments: [
        ([("MODS", [0])], "MODS: is there without CITY, where it belongs now, which no City Limits wrote."),
        ([("VHCL", [0, 0, 0])], "VHCL: is there without RSME, where it belongs now, which no City Limits wrote."),
        ([("CITY", name + [1])], "CITY: has more in it than any early version wrote."),
        ([("CITY", name.dropLast())], "CITY: is damaged: it ends too soon."),
        ([("CITY", [40])], "CITY: is damaged: text longer than the box."),
        ([("CITY", name), ("MODS", [2, 7])], "MODS: is damaged: a yes or no that is neither."),
    ] as [([(String, [UInt8])], String)])
    func whatNoVersionWroteIsRefused(boxes: [(String, [UInt8])], message: String) throws {
        #expect(throws: FormatError(message)) { try EarlyFile.finished(Self.file(boxes.map { (type: $0.0, contents: $0.1) }), as: .city) }
    }

    @Test func aDamagedFileIsRefused() throws {
        let bytes = try Self.early("region.ctyx")
        for at in stride(from: 0, to: bytes.count, by: 1499) {
            var damaged = bytes
            damaged[at] ^= 0x10
            #expect(throws: FormatError.self, "byte \(at)") { try EarlyFile.finished(damaged, as: .city) }
        }
    }

    // MARK: Files and folders

    private static func inFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-converter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private static func run(_ arguments: URL..., replacing: Bool = false) -> (code: Int32, output: [String], error: [String]) {
        var output: [String] = [], error: [String] = []
        let code = ConverterRunner(output: { output.append($0) }, error: { error.append($0) }).run(arguments.map(\.path) + (replacing ? ["--replace"] : []))
        return (code, output, error)
    }

    @Test func anEarlyFileBecomesAnyKindAndIsLeftAsItWas() throws {
        try Self.inFolder { folder in
            let early = folder.appendingPathComponent("early.ctyx"), bytes = Data(try Self.early("region.ctyx"))
            try bytes.write(to: early)
            let finished = try EarlyFile.finished(Array(bytes), as: .city)
            let city = folder.appendingPathComponent("new.ctyx"), json = folder.appendingPathComponent("new.ctyf")
            #expect(Self.run(early, city).code == 0 && Self.run(early, json).code == 0)
            #expect(try DiskFile.read(city) == finished.encoded())
            #expect(try CityMirror.file(JSON.parse(String(contentsOf: json, encoding: .utf8)), shapes: CityBoxes.shapes(of: .city)) == finished)
            // Not even when told to replace it.
            #expect(Self.run(early, early, replacing: true).error == ["error: \(early.path) is the file to read; give another name."])
            #expect(try Data(contentsOf: early) == bytes)
        }
    }

    // As a region's folder, or a player's whole CityLimits folder, is moved.
    @Test func aFolderIsCopiedWithEveryEarlyFileInItFinished() throws {
        try Self.inFolder { folder in
            let old = folder.appendingPathComponent("Old"), new = folder.appendingPathComponent("New")
            func put(_ path: String, _ bytes: [UInt8]) throws { try DiskFile.replace(old.appendingPathComponent(path), with: bytes) }
            let city = try Self.early("region.ctyx"), finished = try EarlyFile.finished(city, as: .city).encoded()
            try put("cities/northwest/3.ctyx", city)
            try put("cities/northwest/3.log", Array("log".utf8))
            try put("identity.json", Array("{}".utf8))
            try put("Aftershock.scn", Self.early("aftershock.scn"))
            try put("Done.ctyx", finished)
            let saved = Date(timeIntervalSince1970: 1_700_000_000)
            for (path, attributes) in [("cities/northwest/3.ctyx", [.modificationDate: saved]), ("Done.ctyx", [.modificationDate: saved]), ("identity.json", [.posixPermissions: 0o600])] as [(String, [FileAttributeKey: Any])] {
                try FileManager.default.setAttributes(attributes, ofItemAtPath: old.appendingPathComponent(path).path)
            }

            #expect(Self.run(old, new) == (0, ["Wrote \(new.path), with 2 early files made finished ones"], []))
            #expect(try FileManager.default.subpathsOfDirectory(atPath: new.path).sorted() == FileManager.default.subpathsOfDirectory(atPath: old.path).sorted())
            let moved = new.appendingPathComponent("cities/northwest/3.ctyx")
            #expect(try DiskFile.read(moved) == finished && DiskFile.read(new.appendingPathComponent("Done.ctyx")) == finished)
            #expect(try DiskFile.read(old.appendingPathComponent("cities/northwest/3.ctyx")) == city)
            #expect(try DiskFile.read(new.appendingPathComponent("cities/northwest/3.log")) == Array("log".utf8))
            for file in [moved, new.appendingPathComponent("Done.ctyx")] {
                #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date == saved)
            }
            #expect(try FileManager.default.attributesOfItem(atPath: new.appendingPathComponent("identity.json").path)[.posixPermissions] as? Int == 0o600)

            // It isn't written over or into itself, and nothing is left behind.
            #expect(Self.run(old, new, replacing: true).error == ["error: \(new.path) is already there, and a folder isn't written over."])
            let inside = old.appendingPathComponent("In")
            #expect(Self.run(old, inside).error == ["error: \(inside.path) is inside the folder it would be a copy of."])
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["New", "Old"])
        }
    }

    // The rest are still moved, and it says which wasn't.
    @Test func aFileThatCantBeReadIsCopiedAsItIsAndSaidSo() throws {
        try Self.inFolder { folder in
            let old = folder.appendingPathComponent("Old"), new = folder.appendingPathComponent("New")
            try DiskFile.replace(old.appendingPathComponent("a.ctyx"), with: Self.early("port.ctyx"))
            try DiskFile.replace(old.appendingPathComponent("b.ctyx"), with: [1, 2, 3])
            #expect(Self.run(old, new) == (
                1, ["Wrote \(new.path), with 1 early file made a finished one"], ["error: b.ctyx: The file isn't a City Limits city, or it's damaged."]))
            #expect(try DiskFile.read(new.appendingPathComponent("b.ctyx")) == [1, 2, 3])
            #expect(try !CityContainer.isEarly(DiskFile.read(new.appendingPathComponent("a.ctyx"))))
        }
    }
}
