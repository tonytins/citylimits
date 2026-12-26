import Foundation

/// Finds the folder of files a target brings, such as the core's `Common`. SwiftPM's own way,
/// `Bundle.module`, stops the program when the folder isn't there, before anyone can be told.
public enum ResourceFolder {
    // The code's own bundle, which is the tests' when they run it.
    private final class Code {}

    /// The folder of a target's files, by the name SwiftPM gives it: its package's and its own, joined by a
    /// `_`. When there's none it's where the folder should be, so reading a file from it fails as for
    /// any file that's missing.
    public static func named(_ name: String) -> URL {
        // An app's are in its resources, and any other program's are beside it.
        find(name, in: [Bundle.main.resourceURL, Bundle(for: Code.self).resourceURL, Bundle.main.bundleURL].compactMap { $0 })
    }

    static func find(_ name: String, in places: [URL]) -> URL {
        // What the folders' names end in on a Mac, and elsewhere.
        for place in places {
            for ending in ["bundle", "resources"] {
                let folder = place.appendingPathComponent("\(name).\(ending)")
                if FileManager.default.fileExists(atPath: folder.path) { return Bundle(url: folder)?.resourceURL ?? folder }
            }
        }
        return (places.last ?? URL(fileURLWithPath: ".")).appendingPathComponent(name)
    }

    /// The core's.
    static let core = named("CityLimitsCore_CityLimitsCore")
}
