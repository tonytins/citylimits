import Foundation

/// The copy of a city kept from before its first loan, beside its own file and apart from its
/// autosaves. One stays until the city has paid off all its loans and borrows again.
public enum LoanBackup {
    /// The most of cities with one name, whichever city's they are.
    static let mostNamed = 50
    private static let marker = " (before loan"

    static func fileName(for cityName: String, slot: Int) -> String? {
        guard let own = CityFiles.fileName(for: cityName) else { return nil }
        return "\(own.dropLast(CityFiles.fileExtension.count + 1))\(marker)\(slot == 1 ? ")" : " \(slot))").\(CityFiles.fileExtension)"
    }

    /// Where a city's backup goes: over its last one, or else to a name that's free. Another city's
    /// is left alone. Throws when no name is left.
    public static func file(in folder: URL, for city: CitySimulation) throws(FormatError) -> URL {
        var free: URL?
        for slot in 1...mostNamed {
            guard let name = fileName(for: city.name, slot: slot) else { continue }
            let file = folder.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: file.path) {
                free = free ?? file
            } else if CityFiles.isCity(city, in: file) {
                return file
            }
        }
        guard let free else { throw FormatError("\(mostNamed) other cities called \(city.name) have backups.") }
        return free
    }

    /// A city's backup, whatever the city was called when it was made, or nil without one.
    public static func find(in folder: URL, for city: CitySimulation) -> URL? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter(isBackup).sorted { $0.path < $1.path }.first { CityFiles.isCity(city, in: $0) }
    }

    public static func isBackup(_ file: URL) -> Bool {
        file.pathExtension.lowercased() == CityFiles.fileExtension && file.deletingPathExtension().lastPathComponent.contains(marker)
    }
}
