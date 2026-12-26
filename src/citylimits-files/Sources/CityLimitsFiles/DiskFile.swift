import Foundation

/// Reading and writing a whole file, with what went wrong in words a player can use.
public enum DiskFile {
    /// Reads a file no bigger than `limit`.
    public static func read(_ file: URL, limit: Int = CityContainer.maxBytes) throws(FormatError) -> [UInt8] {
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

    /// Writes bytes to a temporary file beside `file`, which then takes its place in one step, so
    /// a failure leaves what was there before, a power cut's included. The folder is made if it's
    /// missing.
    public static func replace(_ file: URL, with bytes: [UInt8]) throws(FormatError) {
        let temporary = file.appendingPathExtension("tmp")
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(bytes).write(to: temporary)
            // On the disk before it takes the file's place, or a power cut could leave it empty.
            let handle = try FileHandle(forUpdating: temporary)
            defer { try? handle.close() }
            try handle.synchronize()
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
}
