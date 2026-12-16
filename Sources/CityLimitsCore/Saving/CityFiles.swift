import Foundation
import Logging

/// A saved city as the Load Game list shows it, read without loading the city.
public struct SavedCitySummary: Hashable, Sendable {
    public var file: URL
    public var name: String
    public var date: GameDate
    public var population: Int
    public var funds: Int
    public var saved: Date
}

/// The city files, by extension. `.ctyx` is the city file, a Micropolis city with CityLimits'
/// parts after it, and the one the game saves. `.cty` is the Micropolis city alone. The 2.0 saves
/// of 0.5 and earlier 0.6 are read too: a `.ctyx` or a `.cl` that starts with `CLCITY`, and the
/// same as JSON in a `.ctyf` or a `.fcl`.
public enum CityFiles {
    public static let flatExtension = "ctyf"
    public static let binaryExtension = "ctyx"
    /// The extensions before, still read but never written.
    public static let oldFlatExtension = "fcl"
    public static let oldBinaryExtension = "cl"
    public static let maxListed = 200
    /// The folder beside a city's file that keeps a 2.0 save when the city is saved over it. Load
    /// Game doesn't look in it.
    public static let oldSavesFolder = "Old saves"

    /// Whether a file is named as a flat city, under the new extension or the old.
    public static func isFlat(_ file: URL) -> Bool { [flatExtension, oldFlatExtension].contains(file.pathExtension.lowercased()) }

    /// Whether a file is named as a binary city, under the new extension or the old.
    public static func isBinary(_ file: URL) -> Bool { [binaryExtension, oldBinaryExtension].contains(file.pathExtension.lowercased()) }

    private static let magic = Array("CLCITY".utf8)
    private static let chunkOverhead = 12

    // MARK: Writing

    /// The city as its file. Throws when the file can't hold it, as for a map of another size,
    /// and during a disaster.
    public static func bytes(_ city: CitySimulation) throws(FormatError) -> [UInt8] { try city.file().encoded() }

    /// The city as Micropolis opens it, and as `.cty` files hold it.
    public static func micropolisBytes(_ city: CitySimulation) throws(FormatError) -> [UInt8] { try CityBody.body(of: city).encoded() }

    /// The city as a flat 2.0 save, at any size. The scenario editor saves its cities as one, and
    /// it's what tells whether a city has changed.
    public static func flatText(_ city: CitySimulation) -> String { city.capture().text() }

    /// The city as a binary 2.0 save, which the game no longer writes.
    public static func binaryBytes(_ city: CitySimulation) -> [UInt8] {
        let save = city.capture()
        func section(_ name: String) -> JSON {
            guard case .object(let fields) = save else { return .null }
            return fields.first { $0.key == name }?.value ?? .null
        }
        var bytes = magic
        MapRows.appendUInt16(CitySaveFormat.version.major, to: &bytes)
        var minor: [UInt8] = []
        MapRows.appendUInt16(CitySaveFormat.version.minor, to: &minor)
        appendChunk("VERS", minor, to: &bytes)
        var names: [String] = []
        if case .array(let listed) = section("features") {
            for case .string(let name) in listed { names.append(name) }
        }
        let features = names.flatMap { name in
            SaveShapes.features.filter { $0.feature == name }.map { JSON.object([("name", .string(name)), ("chunk", .string($0.chunk))]) }
        }
        appendChunk("FEAT", SectionCodec.encode(.object([("features", .array(features))]), SaveShapes.featureList), to: &bytes)
        appendChunk("CITY", SectionCodec.encode(save, SaveShapes.city), to: &bytes)
        appendChunk("MODS", SectionCodec.encode(save, SaveShapes.mods), to: &bytes)
        appendChunk("MAP ", MapRows.encodeWords(city.map, city.hazards), to: &bytes)
        for part in SaveShapes.core {
            appendChunk(part.chunk, SectionCodec.encode(section(part.name), part.shape), to: &bytes)
        }
        for part in SaveShapes.features where section(part.name) != .null {
            appendChunk(part.chunk, SectionCodec.encode(section(part.name), part.shape), to: &bytes)
        }
        return bytes
    }

    private static func appendChunk(_ tag: String, _ payload: [UInt8], to bytes: inout [UInt8]) {
        let tagBytes = Array(tag.utf8)
        bytes += tagBytes
        appendUInt32(UInt32(payload.count), to: &bytes)
        bytes += payload
        appendUInt32(CRC32.compute(payload, continuing: CRC32.compute(tagBytes)), to: &bytes)
    }

    static func appendUInt32(_ value: UInt32, to bytes: inout [UInt8]) {
        for shift in stride(from: 24, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: value >> UInt32(shift))) }
    }

    static func readUInt32(_ bytes: [UInt8], _ at: Int) -> UInt32 {
        bytes[at..<(at + 4)].reduce(0) { $0 << 8 | UInt32($1) }
    }

    // MARK: Reading

    /// Reads a flat 2.0 save.
    public static func read(flat text: String, definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        guard !text.trimmingWhitespace.isEmpty else { throw FormatError("The file is empty.") }
        guard text.utf8.count <= CitySaveFormat.maxBytes else { throw tooBig }
        let value: JSON
        do throws(FormatError) {
            value = try JSON.parse(text)
        } catch {
            throw FormatError("The file isn't a city CityLimits can read: \(error.message)")
        }
        guard !CityMirror.isMirror(value) else {
            throw FormatError("The file is a city file as JSON, for looking into. 'citylimits convert' makes it a city again.")
        }
        return try CitySimulation.restore(value, definitions: definitions)
    }

    static var tooBig: FormatError {
        FormatError("The file is bigger than \(CitySaveFormat.maxBytes / (1024 * 1024)) MB, so it isn't a city CityLimits saved.")
    }

    /// Reads a city from its file, or from a binary 2.0 save, telling them apart by how they
    /// start. `fileName` is the city's name if the file holds none.
    public static func read(binary bytes: [UInt8], fileName: String = "", definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        guard isOldSave(bytes) else {
            return try CitySimulation.open(CityContainer.read(bytes, as: .city), fileName: fileName, definitions: definitions)
        }
        let (save, notes) = try sections(binary: bytes)
        let loaded = try CitySimulation.restore(save, definitions: definitions)
        return LoadedCity(city: loaded.city, notes: notes + loaded.notes)
    }

    /// Whether these are a binary 2.0 save's bytes, or their start.
    static func isOldSave(_ bytes: [UInt8]) -> Bool { bytes.starts(with: magic) }

    // The binary file's chunks as a save model, with a note for each chunk it left out.
    private static func sections(binary bytes: [UInt8]) throws(FormatError) -> (JSON, [String]) {
        guard bytes.count <= CitySaveFormat.maxBytes else { throw tooBig }
        guard isOldSave(bytes), bytes.count >= magic.count + 2 else { throw FormatError("The file ends too soon.") }
        let major = MapRows.readUInt16(bytes[...], magic.count)
        guard major == CitySaveFormat.version.major else {
            throw FormatError("format: this is format \(major).x; this version of CityLimits reads \(CitySaveFormat.version.major).x. A city from 0.4 or before can be opened in 0.5 and saved again there.")
        }

        var chunks: [String: ArraySlice<UInt8>] = [:]
        var unknown: [String] = []
        var position = magic.count + 2
        while position < bytes.count {
            guard bytes.count - position >= chunkOverhead else {
                throw FormatError("The file ends partway through a chunk, at byte \(position).")
            }
            let tagBytes = bytes[position..<(position + 4)]
            let tag = String(decoding: tagBytes, as: UTF8.self)
            let name = tag.trimmingWhitespace
            let length = Int(readUInt32(bytes, position + 4))
            guard length <= bytes.count - position - chunkOverhead else {
                throw FormatError("\(name): says it is \(length) bytes, more than the file has left.")
            }
            let payload = bytes[(position + 8)..<(position + 8 + length)]
            guard CRC32.compute(payload, continuing: CRC32.compute(tagBytes)) == readUInt32(bytes, position + 8 + length) else {
                throw FormatError("\(name): is damaged: its checksum doesn't match.")
            }
            position += chunkOverhead + length
            let known = ["VERS", "FEAT", "CITY", "MODS", "MAP "] + SaveShapes.core.map(\.chunk) + SaveShapes.features.map(\.chunk)
            guard known.contains(tag) else {
                guard !unknown.contains(tag) else { throw FormatError("\(name): the file holds it twice.") }
                unknown.append(tag)
                continue
            }
            guard chunks.updateValue(payload, forKey: tag) == nil else { throw FormatError("\(name): the file holds it twice.") }
        }

        if let version = chunks["VERS"] {
            guard version.count == 2 else { throw FormatError("VERS: needs the minor version as one 16-bit number.") }
        }
        for tag in ["CITY", "MODS", "MAP "] + SaveShapes.core.map(\.chunk) where chunks[tag] == nil {
            throw FormatError("\(tag.trimmingWhitespace): the file is missing it.")
        }

        // An unknown chunk is a newer version's feature, named in the features list if it's there.
        var notes: [String] = []
        if !unknown.isEmpty {
            var names: [String: String] = [:]
            if let list = chunks["FEAT"], case .object(let fields) = try SectionCodec.decode(list, SaveShapes.featureList, chunk: "FEAT"),
                case .array(let entries)? = fields.first?.value
            {
                for case .object(let entry) in entries {
                    if case .string(let feature)? = entry.first(where: { $0.key == "name" })?.value,
                        case .string(let chunk)? = entry.first(where: { $0.key == "chunk" })?.value
                    {
                        names[chunk] = feature
                    }
                }
            }
            notes.append("A newer CityLimits saved this city with parts this version doesn't use.")
            notes += unknown.map { "Its \(names[$0] ?? $0.trimmingWhitespace) part is left out, and is left out when you save it." }
        }

        guard case .object(let head) = try SectionCodec.decode(chunks["CITY"]!, SaveShapes.city, chunk: "CITY"),
            case .object(let mods) = try SectionCodec.decode(chunks["MODS"]!, SaveShapes.mods, chunk: "MODS")
        else { throw FormatError("CITY: is damaged.") }
        var fields: [(key: String, value: JSON)] = [("format", .string("\(major).0"))]
        fields += head
        fields += mods
        fields.append(("map", try MapRows.decodeWords(chunks["MAP "]!)))
        for part in SaveShapes.core {
            fields.append((part.name, try SectionCodec.decode(chunks[part.chunk]!, part.shape, chunk: part.chunk)))
        }
        for part in SaveShapes.features {
            if let payload = chunks[part.chunk] {
                fields.append((part.name, try SectionCodec.decode(payload, part.shape, chunk: part.chunk)))
            }
        }
        return (.object(fields), notes)
    }

    // MARK: Files

    /// Reads a city from a file, by its extension.
    public static func read(_ file: URL, definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        let bytes = try readBytes(file)
        switch file.pathExtension.lowercased() {
        case binaryExtension, oldBinaryExtension: return try read(binary: bytes, fileName: file.deletingPathExtension().lastPathComponent, definitions: definitions)
        case flatExtension, oldFlatExtension: return try read(flat: String(decoding: bytes, as: UTF8.self), definitions: definitions)
        case MicropolisImport.fileExtension: return try MicropolisImport.read(bytes, name: file.deletingPathExtension().lastPathComponent)
        default: throw FormatError("\(file.lastPathComponent) isn't a city file.")
        }
    }

    /// Writes a city to a file in the format its extension names. It's written to a temporary
    /// file first, which then takes the file's place, so a failure leaves the save before it.
    /// A 2.0 save it takes the place of is first copied to `Old saves`, and the copy returned,
    /// since 0.5 can't open the new one; an autosave's isn't, as the next would replace it anyway.
    @discardableResult
    public static func write(_ city: CitySimulation, to file: URL) throws(FormatError) -> URL? {
        let data: [UInt8]
        switch file.pathExtension.lowercased() {
        case binaryExtension: data = try bytes(city)
        case flatExtension: data = Array(flatText(city).utf8)
        case MicropolisImport.fileExtension: data = try micropolisBytes(city)
        default: throw FormatError("\(file.lastPathComponent) isn't a city file.")
        }
        let kept = file.pathExtension.lowercased() == binaryExtension && !Autosave.isAutosave(file) ? try keepOldSave(file) : nil
        try replace(file, with: data)
        return kept
    }

    // Copies a 2.0 save about to be replaced, under a name no copy there has. A copy that can't
    // be made stops the save, so the old file is never lost.
    private static func keepOldSave(_ file: URL) throws(FormatError) -> URL? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            let handle = try FileHandle(forReadingFrom: file)
            let start = try handle.read(upToCount: magic.count)
            try handle.close()
            guard let start, isOldSave(Array(start)) else { return nil }
            let folder = file.deletingLastPathComponent().appendingPathComponent(oldSavesFolder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let stem = file.deletingPathExtension().lastPathComponent
            var copy = folder.appendingPathComponent(file.lastPathComponent)
            var number = 2
            while FileManager.default.fileExists(atPath: copy.path) {
                copy = folder.appendingPathComponent("\(stem) \(number).\(file.pathExtension)")
                number += 1
            }
            try FileManager.default.copyItem(at: file, to: copy)
            return copy
        } catch {
            throw FormatError("\(file.lastPathComponent) wasn't saved, since the old file couldn't be copied to \(oldSavesFolder): \(error.localizedDescription)")
        }
    }

    /// Writes a city file as another kind, by the extension of each: a `.ctyx`, its JSON mirror as
    /// a `.ctyf`, or a `.cty`. A `.ctyx` or a mirror is converted as it is, with the parts this
    /// version doesn't know; a 2.0 save or a `.cty` is opened and saved. Returns what there is to
    /// say about it. `file` is replaced if it's there, a 2.0 save as `write` replaces one.
    public static func convert(_ source: URL, to file: URL, definitions: CityDefinitions = .base) throws(FormatError) -> [String] {
        let kind = file.pathExtension.lowercased()
        guard [binaryExtension, flatExtension, MicropolisImport.fileExtension].contains(kind) else {
            throw FormatError("\(file.lastPathComponent): a city is converted to a .\(binaryExtension), a .\(flatExtension), or a .\(MicropolisImport.fileExtension).")
        }
        let (container, notes) = try container(source, definitions)
        switch kind {
        case flatExtension:
            try replace(file, with: Array(CityMirror.json(container, shapes: CityBoxes.all).text().utf8))
        case MicropolisImport.fileExtension:
            try replace(file, with: container.body.encoded())
        default:
            // A mirror may have been changed by hand, so it has to open before it's a city again.
            let opened = try CitySimulation.open(container, fileName: "", definitions: definitions)
            let kept = try keepOldSave(file)
            try replace(file, with: container.encoded())
            return (notes.isEmpty ? opened.notes : notes) + (kept.map { ["The old save is kept as \(oldSavesFolder)/\($0.lastPathComponent)."] } ?? [])
        }
        return notes
    }

    // A file as a container, and what opening it said if it had to be opened to make one.
    private static func container(_ source: URL, _ definitions: CityDefinitions) throws(FormatError) -> (CityContainer, notes: [String]) {
        let data = try readBytes(source)
        if isBinary(source), !isOldSave(data) { return (try CityContainer.read(data, as: .city), []) }
        if isFlat(source), let value = try? JSON.parse(String(decoding: data, as: UTF8.self)), CityMirror.isMirror(value) {
            let mirrored = try CityMirror.file(value, shapes: CityBoxes.all)
            guard mirrored.kind == .city else { throw FormatError("\(source.lastPathComponent) is a \(mirrored.kind.name), not a city.") }
            return (mirrored, [])
        }
        let loaded = try read(source, definitions: definitions)
        return (try loaded.city.file(), loaded.notes)
    }

    /// Writes bytes to a temporary file beside `file`, which then takes its place in one step, so
    /// a failure leaves what was there before. The folder is made if it's missing.
    public static func replace(_ file: URL, with bytes: [UInt8]) throws(FormatError) {
        let temporary = file.appendingPathExtension("tmp")
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(bytes).write(to: temporary)
            // rename replaces the file in one step; FileManager's replaceItemAt fails on Linux.
            guard rename(temporary.path, file.path) == 0 else {
                throw FormatError(String(cString: strerror(errno)))
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            let reason = (error as? FormatError)?.message ?? error.localizedDescription
            throw FormatError("\(file.lastPathComponent) couldn't be saved: \(reason)")
        }
    }

    static func readBytes(_ file: URL, limit: Int = CitySaveFormat.maxBytes) throws(FormatError) -> [UInt8] {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            if let size = attributes[.size] as? Int, size > limit {
                throw FormatError("\(file.lastPathComponent) is bigger than \(limit / (1024 * 1024)) MB, so it isn't a city CityLimits saved.")
            }
            return Array(try Data(contentsOf: file))
        } catch let error as FormatError {
            throw error
        } catch {
            guard FileManager.default.fileExists(atPath: file.path) else { throw FormatError("There's no city at \(file.path).") }
            throw FormatError("\(file.path) couldn't be read: \(error.localizedDescription)")
        }
    }

    /// The file a city is saved under: its name, with characters a file name can't hold as
    /// underscores. Returns nil for a name a city can't have.
    public static func fileName(for cityName: String, extension: String = binaryExtension) -> String? {
        guard CitySimulation.isValidName(cityName) else { return nil }
        let invalid = Set("<>:\"/\\|?*")
        var safe = String(cityName.trimmingWhitespace.map { invalid.contains($0) || $0.isASCII && $0.asciiValue! < 0x20 ? "_" : $0 })
        // Windows refuses a name ending in a dot or a space, and a few device names outright.
        while let last = safe.last, last == "." || last == " " { safe.removeLast() }
        let stem = safe.split(separator: ".").first.map { $0.uppercased() } ?? ""
        let reserved = ["CON", "PRN", "AUX", "NUL"].contains(stem)
            || (stem.count == 4 && (stem.hasPrefix("COM") || stem.hasPrefix("LPT")) && stem.last!.isNumber)
        if safe.isEmpty || reserved { safe = "_" + safe }
        return "\(safe).\(`extension`)"
    }

    /// The cities in a folder, newest first, as the Load Game list shows them. A file that can't
    /// be read isn't listed.
    public static func list(_ folder: URL) -> [SavedCitySummary] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return []
        }
        let cities = files
            .filter { isFlat($0) || isBinary($0) || $0.pathExtension.lowercased() == MicropolisImport.fileExtension }
            .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .prefix(maxListed)
        return cities.compactMap { file, saved in summary(file, saved: saved) }
    }

    private static func summary(_ file: URL, saved: Date) -> SavedCitySummary? {
        let bytes: [UInt8]
        do throws(FormatError) {
            bytes = try readBytes(file)
        } catch {
            coreLog.warning("Load Game leaves out \(file.lastPathComponent): \(error.message)")
            return nil
        }
        do throws(FormatError) {
            return try summary(file, bytes, saved: saved)
        } catch {
            coreLog.warning("Load Game leaves out \(file.lastPathComponent): \(error.message)")
            return nil
        }
    }

    private static func summary(_ file: URL, _ bytes: [UInt8], saved: Date) throws(FormatError) -> SavedCitySummary {
        let fileName = file.deletingPathExtension().lastPathComponent
        if file.pathExtension.lowercased() == MicropolisImport.fileExtension {
            // An import is listed by what it would open as, which means importing it.
            let city = try MicropolisImport.read(bytes, name: fileName).city
            return SavedCitySummary(file: file, name: city.name, date: city.date, population: city.census.cityPopulation, funds: city.treasury.funds, saved: saved)
        }
        if isBinary(file), !isOldSave(bytes) {
            let found = try CitySimulation.summary(CityContainer.read(bytes, as: .city), fileName: fileName)
            return SavedCitySummary(file: file, name: found.name, date: CityCalendar.date(at: found.cityTime), population: found.population, funds: found.funds, saved: saved)
        }
        let save = isBinary(file) ? try sections(binary: bytes).0 : try JSON.parse(String(decoding: bytes, as: UTF8.self))
        var fields = try JSONFields(save, at: "")
        let name = try fields.requiredString("name")
        let cityTime = try fields.requiredInt("cityTime", in: 0...Int.max), funds = try fields.requiredInt("funds")
        var census = try fields.object("census")
        var population = 0
        for key in ["residentPopulation", "commercialPopulation", "industrialPopulation"] { population += try census?.int(key, in: 0...CitySaveFormat.int32Max) ?? 0 }
        return SavedCitySummary(file: file, name: name, date: CityCalendar.date(at: cityTime), population: population, funds: funds, saved: saved)
    }
}
