import CityLimitsFiles
import Foundation

/// Copies a folder, such as a player's cities or a region's, with every early city and challenge in
/// it, however deep, made a finished one. Everything else is copied as it is.
enum FolderConversion {
    struct Report {
        /// How many files were made finished ones.
        var moved = 0
        /// The files that were copied but couldn't be read, with why.
        var problems: [String] = []
    }

    /// Copies `source` to `folder`, which can't be there yet. The copy is made beside it and takes
    /// its name once it's whole.
    static func convert(_ source: URL, to folder: URL) throws(FormatError) -> Report {
        let (source, folder) = (source.resolvingSymlinksInPath().standardizedFileURL, folder.standardizedFileURL)
        guard !FileManager.default.fileExists(atPath: folder.path) else {
            throw FormatError("\(folder.path) is already there, and a folder isn't written over.")
        }
        guard !(folder.deletingLastPathComponent().resolvingSymlinksInPath().path + "/").hasPrefix(source.path + "/") else {
            throw FormatError("\(folder.path) is inside the folder it would be a copy of.")
        }
        let unfinished = folder.deletingLastPathComponent().appendingPathComponent(".\(folder.lastPathComponent).\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: unfinished)
            let report = try moveFiles(in: unfinished, copiedFrom: source)
            try FileManager.default.moveItem(at: unfinished, to: folder)
            return report
        } catch {
            try? FileManager.default.removeItem(at: unfinished)
            throw FormatError((error as? FormatError)?.message ?? "\(source.path) couldn't be copied: \(error.localizedDescription)")
        }
    }

    private static func moveFiles(in folder: URL, copiedFrom source: URL) throws -> Report {
        var report = Report()
        for path in try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted() {
            let file = folder.appendingPathComponent(path)
            guard let kind = CityContainer.Kind(rawValue: file.pathExtension.lowercased()) else { continue }
            // A link's file is somewhere else, and not a copy.
            let attributes = try FileManager.default.attributesOfItem(atPath: source.appendingPathComponent(path).path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { continue }
            // The game lists cities by when they were saved, which a copy forgets on Linux.
            let kept = attributes.filter { [.modificationDate, .posixPermissions].contains($0.key) }
            defer { try? FileManager.default.setAttributes(kept, ofItemAtPath: file.path) }
            let moved: [UInt8]
            do throws(FormatError) {
                let bytes = try DiskFile.read(file)
                guard CityContainer.isEarly(bytes) else {
                    _ = try CityContainer.read(bytes, as: kind)
                    continue
                }
                moved = try EarlyFile.finished(bytes, as: kind).encoded()
            } catch {
                report.problems.append("\(path): \(error.message)")
                continue
            }
            try DiskFile.replace(file, with: moved)
            report.moved += 1
        }
        return report
    }
}
