import CityLimitsFiles
import Foundation

/// A note of the autosave with changes the player hasn't saved, kept beside the settings from the
/// time it's written until they save the city or leave it. One that's still there when the game
/// starts is from a game that closed before they could.
public struct UnsavedNote: Sendable {
    private static let autosaveName = "Autosave"
    // More than a note comes to, so a bigger file isn't read.
    private static let maxBytes = 64 * 1024

    public let file: URL

    public init(file: URL) { self.file = file }

    /// Notes an autosave, in place of any other.
    public func write(_ autosave: URL) throws(FormatError) {
        try DiskFile.replace(file, with: Array(JSON.object([(Self.autosaveName, .string(autosave.lastPathComponent))]).text().utf8))
    }

    /// The autosave's file name, or nil when there's no note. Throws for a note that isn't one, such
    /// as one naming a file anywhere but among the cities.
    public func read() throws(FormatError) -> String? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let text = String(decoding: try DiskFile.read(file, limit: Self.maxBytes), as: UTF8.self)
        guard case .object(let fields) = try JSON.parse(text), case .string(let name)? = fields.first(where: { $0.key == Self.autosaveName })?.value,
            !name.contains("/"), Autosave.isAutosave(URL(fileURLWithPath: "/" + name))
        else { throw FormatError("\(file.lastPathComponent) doesn't name an autosave.") }
        return name
    }

    public func remove() throws(FormatError) {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            throw FormatError("\(file.path) couldn't be deleted: \(error.localizedDescription)")
        }
    }
}
