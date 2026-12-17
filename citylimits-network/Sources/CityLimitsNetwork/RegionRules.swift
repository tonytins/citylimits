import CityLimitsCore
import Crypto
import Foundation

/// What a region runs on, taken out of the folders it was installed in: the rules file, and the
/// art it names, each by its hash. A region keeps it in its own folder, so a mod changed or
/// removed later doesn't change the region.
public struct RegionRules: Sendable {
    public static let fileName = "rules.xml"
    public static let artFolderName = "art"
    /// The most one art file may be, and all of a region's together, as every player fetches them.
    public static let maxArtFileBytes = 1024 * 1024
    public static let maxArtBytes = 16 * 1024 * 1024
    static let maxIconPixels = 512

    public let text: String
    public let art: [String: Data]

    /// Takes the rules out of definitions. Art that's missing or can't be used is left out, and
    /// `warn` hears which.
    public init(of definitions: CityDefinitions, warn: (String) -> Void) {
        var art: [String: Data] = [:]
        var names: [String: String] = [:]
        var bytes = 0
        for type in definitions.zoneTypes.values.sorted(by: { $0.id < $1.id }) {
            for path in type.artFiles where names[path] == nil {
                do throws(FormatError) {
                    let data = try Self.read(path)
                    try Self.check(data, as: path == type.drawings ? ZoneArtLayout(type) : nil)
                    let name = Self.name(of: data)
                    if art[name] == nil {
                        guard bytes + data.count <= Self.maxArtBytes else {
                            throw FormatError("a region has room for \(Self.maxArtBytes / (1024 * 1024)) MB of art")
                        }
                        bytes += data.count
                        art[name] = data
                    }
                    names[path] = name
                } catch {
                    warn("\(type.name) goes without \(path): \(error.message).")
                }
            }
        }
        text = definitions.rules { names[$0] }
        self.art = art
    }

    /// The rules a region keeps in `folder`, or nil when it has none yet.
    public static func kept(in folder: URL) throws(FormatError) -> (text: String, definitions: CityDefinitions)? {
        let file = folder.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do throws(FormatError) {
            let text = try SpecFolders.readBounded(file)
            return (text, try CityDefinitions(rules: text, art: folder.appendingPathComponent(artFolderName)))
        } catch {
            throw FormatError("\(file.path) can't be read: \(error.message) Put back a copy of it, or move it away for the region to take the mods installed here.")
        }
    }

    /// The definitions these rules are, as a region that keeps them in `folder` runs on them.
    public func definitions(in folder: URL) throws(FormatError) -> CityDefinitions {
        try CityDefinitions(rules: text, art: folder.appendingPathComponent(Self.artFolderName))
    }

    /// Writes the rules into a region's folder, in place of any there. The art is written first, so
    /// stopping partway leaves the old rules whole.
    public func keep(in folder: URL) throws(FormatError) {
        let artFolder = folder.appendingPathComponent(Self.artFolderName)
        for (name, data) in art { try CityFiles.replace(artFolder.appendingPathComponent(name), with: Array(data)) }
        try CityFiles.replace(folder.appendingPathComponent(Self.fileName), with: Array(text.utf8))
        // Art the old rules used does no harm if it's left.
        for name in (try? FileManager.default.contentsOfDirectory(atPath: artFolder.path)) ?? [] where RulesFile.isArtName(name) && art[name] == nil {
            try? FileManager.default.removeItem(at: artFolder.appendingPathComponent(name))
        }
    }

    // MARK: Art

    /// What an art file is called by: its hash.
    static func name(of data: Data) -> String {
        SHA256.hash(data: data).map { byte in (byte < 16 ? "0" : "") + String(byte, radix: 16) }.joined() + "." + RulesFile.artExtension
    }

    static func read(_ path: String) throws(FormatError) -> Data {
        guard let file = FileHandle(forReadingAtPath: path) else { throw FormatError("it's missing") }
        defer { try? file.close() }
        guard let data = try? file.read(upToCount: maxArtFileBytes + 1), !data.isEmpty else { throw FormatError("it can't be read") }
        return data
    }

    /// Checks that a file is a PNG of a size that's right, from its first bytes alone, before
    /// anything decodes it. Drawings have a layout to fit, and an icon has only a most.
    static func check(_ data: Data, as layout: ZoneArtLayout?) throws(FormatError) {
        guard data.count <= maxArtFileBytes else { throw FormatError("it's bigger than \(maxArtFileBytes / 1024) KB") }
        // The signature, then the header chunk: its length, its name, and the width and height.
        let start: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13] + Array("IHDR".utf8)
        let head = Array(data.prefix(start.count + 8))
        guard head.count == start.count + 8, head.starts(with: start) else { throw FormatError("it isn't a PNG") }
        let sizes = head[start.count...]
        let width = sizes.prefix(4).reduce(0) { $0 << 8 | Int($1) }, height = sizes.suffix(4).reduce(0) { $0 << 8 | Int($1) }
        if let layout {
            if let wrong = layout.check(width: width, height: height) { throw FormatError("it \(wrong)") }
        } else if !(1...maxIconPixels).contains(width) || !(1...maxIconPixels).contains(height) {
            throw FormatError("it is \(width) by \(height) pixels, and an icon is at most \(maxIconPixels) by \(maxIconPixels)")
        }
    }
}
