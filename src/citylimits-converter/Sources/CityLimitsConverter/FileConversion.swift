import CityLimitsFiles
import Foundation

/// Turns a city or a challenge file into another kind, by the extension of each: a `.ctyx` or a
/// `.scn`, either's JSON as a `.ctyf`, or a Micropolis `.cty`. It only moves what a file holds, so
/// parts and fields this version doesn't know come through as they are. An early file comes out as a
/// finished one, whatever it's made.
enum FileConversion {
    /// Writes `source` as `file`, replacing it if it's there.
    static func convert(_ source: URL, to file: URL) throws(FormatError) {
        let container = try read(source)
        switch file.pathExtension.lowercased() {
        case CityMirror.fileExtension:
            try DiskFile.replace(file, with: Array(CityMirror.json(container, shapes: shapes).text().utf8))
        case MicropolisBody.fileExtension:
            try DiskFile.replace(file, with: container.body.encoded())
        case let type:
            guard let kind = CityContainer.Kind(rawValue: type) else {
                throw FormatError("\(file.lastPathComponent): a file can be made a .ctyx, a .scn, a .ctyf, or a .cty.")
            }
            guard container.kind == kind else { throw FormatError("\(source.lastPathComponent) is a \(container.kind.name), not a \(kind.name).") }
            try check(container)
            try DiskFile.replace(file, with: container.encoded())
        }
    }

    private static let shapes = CityBoxes.shapes(of: .challenge)

    private static func read(_ source: URL) throws(FormatError) -> CityContainer {
        let name = source.lastPathComponent, type = source.pathExtension.lowercased()
        guard !CityContainer.olderExtensions.contains(type) else { throw FormatError("\(name): \(CityContainer.older.message)") }
        guard type != MicropolisBody.fileExtension else {
            throw FormatError("\(name) is a Micropolis city, which the game makes its own. Open it there and save it.")
        }
        let kind = CityContainer.Kind(rawValue: type)
        guard kind != nil || type == CityMirror.fileExtension else { throw FormatError("\(name) isn't a .ctyx, a .scn, or a .ctyf.") }
        let bytes = try DiskFile.read(source)
        do throws(FormatError) {
            if let kind { return CityContainer.isEarly(bytes) ? try EarlyFile.finished(bytes, as: kind) : try CityContainer.read(bytes, as: kind) }
            return try CityMirror.file(JSON.parse(String(decoding: bytes, as: UTF8.self)), shapes: shapes)
        } catch {
            throw FormatError("\(name): \(error.message)")
        }
    }

    // JSON may have been changed by hand, so every box this version knows has to read. What a box
    // says is for the game to judge, which refuses a wrong one when it opens the file.
    private static func check(_ container: CityContainer) throws(FormatError) {
        _ = try CityBoxes.read(container)
        guard container.kind == .challenge else { return }
        guard let box = container[CityBoxes.scenario.type] else {
            throw FormatError("The file is missing its \(CityBoxes.scenario.type) part, which says what the challenge is.")
        }
        _ = try CityBoxes.scenario.read(box)
    }
}
