import CityLimitsCore
import Foundation

/// A folder of art, each file named by its hash: what a player has fetched from the regions
/// they've joined, or what a region keeps for itself. Nothing is believed for being there: a file
/// that isn't what its name says counts as missing.
public struct ArtCache: Sendable {
    /// The most a player's computer keeps of what it fetched, enough for several regions.
    public static let maxFetchedBytes = 64 * 1024 * 1024

    public let folder: URL
    private let maxBytes: Int?

    /// With `maxBytes`, adding a file makes room by removing those that went unused the longest.
    public init(folder: URL, maxBytes: Int? = nil) { (self.folder, self.maxBytes) = (folder, maxBytes) }

    /// The art a region keeps in its folder.
    public init(ofRegion folder: URL) { self.init(folder: folder.appendingPathComponent(RegionRules.artFolderName)) }

    private func file(_ name: String) -> URL { folder.appendingPathComponent(name) }

    /// The file of a name, if it's here and is still what it was.
    public func read(_ name: String) -> Data? {
        guard RulesFile.isArtName(name), let data = try? RegionRules.read(file(name).path), Self.isUsable(data, as: name) else { return nil }
        if maxBytes != nil { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file(name).path) }
        return data
    }

    /// Keeps a file that came in, if it's what its name says and nothing in it is out of bounds.
    /// False if it isn't, or couldn't be written.
    func keep(_ data: Data, as name: String) -> Bool {
        guard RulesFile.isArtName(name), Self.isUsable(data, as: name) else { return false }
        do throws(FormatError) { try CityFiles.replace(file(name), with: Array(data)) } catch { return false }
        makeRoom()
        return true
    }

    private static func isUsable(_ data: Data, as name: String) -> Bool {
        guard RegionRules.name(of: data) == name else { return false }
        return (try? RegionRules.check(data, as: nil)) != nil
    }

    private func makeRoom() {
        guard let maxBytes else { return }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? [])
            .filter { RulesFile.isArtName($0.lastPathComponent) }
            .compactMap { file in (try? file.resourceValues(forKeys: keys)).map { (file: file, bytes: $0.fileSize ?? 0, used: $0.contentModificationDate ?? .distantPast) } }
            .sorted { $0.used < $1.used }
        var total = files.reduce(0) { $0 + $1.bytes }
        for old in files where total > maxBytes {
            try? FileManager.default.removeItem(at: old.file)
            total -= old.bytes
        }
    }
}
