import Foundation
import Testing

import CityLimitsFiles
@testable import CityLimitsConverter

/// Turning one kind of file into another, by its files and on the command line.
struct FileConversionTests {
    // A city built in Micropolis, which the files' own tests keep.
    private static func body() throws -> MicropolisBody {
        let file = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../citylimits-files/Tests/CityLimitsFilesTests/Fixtures/Bridgeport.cty").standardized
        return try MicropolisBody([UInt8](Data(contentsOf: file))[...])
    }

    private static func inFolder(_ body: ((String) -> URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-converter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body { folder.appendingPathComponent($0) }
    }

    // A city as the game writes one, as far as this package can tell, with a part nobody knows.
    private static func city(founded: JSON = .int(1900)) throws -> CityContainer {
        let name = JSON.object([("name", .string("Hakone")), ("seed", .int(-7)), ("founded", founded), ("id", .null), ("mods", .array([]))])
        return try CityContainer(.city, body: Self.body(), boxes: [
            CityBoxes.city.box(name), CityContainer.Box(type: "WTHR", flags: 0b1000_0000, contents: [1, 2, 3]),
        ])
    }

    private static func challenge() throws -> CityContainer {
        try CityContainer(.challenge, body: Self.body(), boxes: [CityBoxes.scenario.box(.object([("xml", .string("<scenario/>"))]))])
    }

    @Test(arguments: CityContainer.Kind.allCases)
    func aFileGoesToJSONAndBackAndOutToMicropolis(kind: CityContainer.Kind) throws {
        try Self.inFolder { at in
            let (original, type) = (try kind == .city ? Self.city() : Self.challenge(), kind.rawValue)
            let bytes = Data(original.encoded())
            try bytes.write(to: at("a.\(type)"))
            try FileConversion.convert(at("a.\(type)"), to: at("a.ctyf"))
            try FileConversion.convert(at("a.ctyf"), to: at("b.\(type)"))
            #expect(try Data(contentsOf: at("b.\(type)")) == bytes)
            for source in ["a.\(type)", "a.ctyf"] {
                try FileConversion.convert(at(source), to: at("a.cty"))
                #expect(try Data(contentsOf: at("a.cty")) == bytes.prefix(MicropolisBody.bytes))
            }
        }
    }

    // Each is refused, and nothing is written.
    @Test func whatCantBeConvertedSaysWhy() throws {
        try Self.inFolder { at in
            try Data(Self.city().encoded()).write(to: at("a.ctyx"))
            try Data(Self.challenge().encoded()).write(to: at("a.scn"))
            try Data(Self.body().encoded()).write(to: at("a.cty"))
            try Data("CLCITY".utf8 + Array(repeating: 0, count: 40_000)).write(to: at("early.ctyx"))
            let older = CityContainer.older.message
            let wrong = [
                ("a.scn", "b.ctyx", "a.scn is a challenge, not a city."),
                ("a.ctyx", "b.scn", "a.ctyx is a city, not a challenge."),
                ("a.ctyx", "b.json", "b.json: a file can be made a .ctyx, a .scn, a .ctyf, or a .cty."),
                ("a.cty", "b.ctyx", "a.cty is a Micropolis city, which the game makes its own. Open it there and save it."),
                ("a.xml", "b.scn", "a.xml isn't a .ctyx, a .scn, or a .ctyf."),
                ("a.cl", "b.ctyx", "a.cl: \(older)"), ("a.fcl", "b.ctyx", "a.fcl: \(older)"), ("early.ctyx", "b.ctyx", "early.ctyx: \(older)"),
            ]
            for (source, file, message) in wrong {
                #expect(throws: FormatError(message)) { try FileConversion.convert(at(source), to: at(file)) }
                #expect(!FileManager.default.fileExists(atPath: at(file).path))
            }
        }
    }

    // A known box given as bytes isn't checked as its fields are read, so it's checked before it's
    // written as a city, and a challenge has to say what it is.
    @Test func jsonChangedByHandHasToHoldWhatItSays() throws {
        try Self.inFolder { at in
            func json(_ file: CityContainer) throws -> String { try CityMirror.json(file, shapes: []).text() }
            let damaged = try CityContainer(.city, body: Self.body(), boxes: [CityContainer.Box(type: "CITY", flags: 0, contents: [200])])
            try json(damaged).write(to: at("a.ctyf"), atomically: true, encoding: .utf8)
            #expect(throws: FormatError.self) { try FileConversion.convert(at("a.ctyf"), to: at("a.ctyx")) }
            try json(CityContainer(.challenge, body: Self.body(), boxes: [])).write(to: at("b.ctyf"), atomically: true, encoding: .utf8)
            #expect(throws: FormatError("The file is missing its SCEN part, which says what the challenge is.")) {
                try FileConversion.convert(at("b.ctyf"), to: at("b.scn"))
            }
            #expect(!FileManager.default.fileExists(atPath: at("a.ctyx").path) && !FileManager.default.fileExists(atPath: at("b.scn").path))
        }
    }

    // MARK: The command line

    private func run(_ arguments: [String]) -> (code: Int32, output: [String], error: [String]) {
        var output: [String] = [], error: [String] = []
        let code = ConverterRunner(output: { output.append($0) }, error: { error.append($0) }).run(arguments)
        return (code, output, error)
    }

    @Test func aFileIsReplacedOnlyWhenTold() throws {
        try Self.inFolder { at in
            try Data(Self.city().encoded()).write(to: at("a.ctyx"))
            let (source, file) = (at("a.ctyx").path, at("a.ctyf").path)
            #expect(run([source, file]) == (0, ["Wrote \(file)"], []))
            try Data("mine".utf8).write(to: at("a.ctyf"))
            #expect(run([source, file]) == (1, [], ["error: \(file) is already there; --replace writes over it."]))
            #expect(try Data(contentsOf: at("a.ctyf")) == Data("mine".utf8))
            #expect(run([source, file, "--replace"]).code == 0)
            #expect(try Data(contentsOf: at("a.ctyf")) != Data("mine".utf8))
        }
    }

    @Test func theExitCodeSaysHowItWent() {
        #expect(run(["--version"]) == (0, ["CityLimits Converter \(GitVersion.version)"], []))
        #expect(run(["--help"]).code == 0 && !run(["--help"]).output.isEmpty)
        for wrong in [[], ["a.ctyx"], ["--frobnicate"], ["a", "b", "c"]] { #expect(run(wrong).code == 2 && !run(wrong).error.isEmpty) }
        #expect(run(["/no/such.ctyx", "/no/b.cty"]) == (1, [], ["error: There's no city at /no/such.ctyx."]))
    }
}
