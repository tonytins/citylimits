import CityLimitsFiles
import Foundation

public typealias PhotoDetails = CityLimitsFiles.PhotoDetails
public typealias PhotoFile = CityLimitsFiles.PhotoFile

/// The photos of one city, oldest first by the city's date.
public struct PhotoAlbum: Equatable, Sendable {
    public struct Photo: Equatable, Sendable {
        public let file: URL
        /// What it says of its city, or nil when it says nothing, as after another program saved it.
        public var details: PhotoDetails?
    }

    /// The city's id, or nil for the album of the photos that don't say whose they are.
    public let cityID: UUID?
    /// The city's name in its last photo, or nil for that album.
    public var name: String? { photos.last?.details?.city }
    /// Never empty.
    public var photos: [Photo]
}

/// The photos of cities, in a folder for each city inside the photos folder.
public enum CityPhotos {
    /// The most cities of one name with a folder each, and the most photos of a city from one month.
    private static let most = 1000

    /// How a city stands now, for a photo of it. `mayor` is who the player knows its mayor as.
    public static func details(of city: CitySimulation, mayor: String?) -> PhotoDetails {
        let date = city.date
        return PhotoDetails(
            cityID: city.id, city: city.name, mayor: mayor, year: date.year, month: date.month, people: city.census.cityPopulation, funds: city.treasury.funds)
    }

    /// Saves a picture of a city, a PNG, with its details in it, and says where. A photo never
    /// takes another's place.
    public static func save(_ png: [UInt8], _ details: PhotoDetails, in photosFolder: URL) throws(FormatError) -> URL {
        let bytes = try PhotoFile.adding(details, to: png)
        let file = try nextFile(for: details, in: photosFolder)
        try DiskFile.replace(file, with: bytes)
        return file
    }

    /// Where a city's next photo goes: its folder, and the first free name for the month.
    static func nextFile(for details: PhotoDetails, in photosFolder: URL) throws(FormatError) -> URL {
        let folder = try folder(for: details, in: photosFolder)
        let month = "\(details.year)-\(details.month < 10 ? "0" : "")\(details.month)"
        for number in 1...most {
            let name = "\(folder.lastPathComponent) \(month)\(number == 1 ? "" : " (\(number))").\(PhotoFile.fileExtension)"
            let file = folder.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: file.path) { return file }
        }
        throw FormatError("\(details.city) already has \(most) photos from \(month).")
    }

    // The folder with the city's name, or numbered when another city has that one.
    private static func folder(for details: PhotoDetails, in photosFolder: URL) throws(FormatError) -> URL {
        guard let file = CityFiles.fileName(for: details.city, extension: PhotoFile.fileExtension) else {
            throw FormatError("\(details.city) can't be used as a folder's name.")
        }
        let name = String(file.dropLast(PhotoFile.fileExtension.count + 1))
        for number in 1...most {
            let folder = photosFolder.appendingPathComponent(number == 1 ? name : "\(name) (\(number))")
            guard let owner = owner(of: folder) else { return folder }
            if owner == details.cityID { return folder }
        }
        throw FormatError("\(most) other cities called \(details.city) have photos.")
    }

    // Whose photos a folder has, by the first that says, or nil when none does.
    private static func owner(of folder: URL) -> UUID? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.lazy.filter { $0.pathExtension.lowercased() == PhotoFile.fileExtension }.sorted { $0.path < $1.path }.lazy
            .compactMap { (try? PhotoFile.details(of: $0))??.cityID }.first
    }

    // MARK: Looking through them

    /// The most photos that are looked through.
    static let mostListed = 20_000

    /// The album of each city, by name, and then one of the photos that don't say whose they are.
    /// Reads the start of every photo in the folder and in the folders inside it.
    public static func albums(in photosFolder: URL) -> [PhotoAlbum] {
        var found: [UUID?: [(photo: PhotoAlbum.Photo, taken: Date)]] = [:]
        for file in files(in: photosFolder).prefix(mostListed) {
            let details = (try? PhotoFile.details(of: file)) ?? nil
            let taken = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            found[details?.cityID, default: []].append((PhotoAlbum.Photo(file: file, details: details), taken))
        }
        let albums = found.map { id, photos in
            // Two from one month go by when they were taken, and then by name, so the order always comes out the same.
            PhotoAlbum(cityID: id, photos: photos.sorted { first, second in
                let (month, other) = (months(first.photo.details), months(second.photo.details))
                if month != other { return month < other }
                if first.taken != second.taken { return first.taken < second.taken }
                return first.photo.file.path < second.photo.file.path
            }.map(\.photo))
        }
        return albums.sorted { first, second in
            guard let name = first.name else { return false }
            guard let other = second.name else { return true }
            let order = name.compare(other, options: [.caseInsensitive, .numeric])
            return order == .orderedSame ? (first.cityID?.uuidString ?? "") < (second.cityID?.uuidString ?? "") : order == .orderedAscending
        }
    }

    private static func months(_ details: PhotoDetails?) -> Int { details.map { $0.year * 12 + $0.month } ?? 0 }

    /// Whether there's any photo to look at. Stops at the first.
    public static func hasPhotos(in photosFolder: URL) -> Bool {
        let entries = contents(of: photosFolder)
        return entries.contains(where: isPhoto) || entries.contains { isFolder($0) && contents(of: $0).contains(where: isPhoto) }
    }

    // The PNGs in the folder and in the folders inside it.
    private static func files(in photosFolder: URL) -> [URL] {
        let entries = contents(of: photosFolder)
        return entries.filter(isPhoto) + entries.filter(isFolder).flatMap { contents(of: $0).filter(isPhoto) }
    }

    private static func isFolder(_ entry: URL) -> Bool { (try? entry.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }

    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
    }

    private static func isPhoto(_ file: URL) -> Bool { file.pathExtension.lowercased() == PhotoFile.fileExtension }

    /// A photo's bytes.
    public static func read(_ file: URL) throws(FormatError) -> [UInt8] {
        let bytes: Data
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            bytes = try handle.read(upToCount: PhotoFile.maxBytes + 1) ?? Data()
        } catch {
            throw FormatError("\(file.lastPathComponent) couldn't be read.")
        }
        guard bytes.count <= PhotoFile.maxBytes else {
            throw FormatError("\(file.lastPathComponent) is bigger than \(PhotoFile.maxBytes / (1024 * 1024)) MB.")
        }
        return Array(bytes)
    }

    // MARK: Changing them

    /// Gives a photo another caption, or none for a blank one.
    public static func caption(_ file: URL, _ caption: String) throws(FormatError) {
        let bytes = try PhotoFile.captioning(read(file), caption)
        // The album goes by when it was taken, which is when its file was last changed.
        let taken = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        try DiskFile.replace(file, with: bytes)
        if let taken { try? FileManager.default.setAttributes([.modificationDate: taken], ofItemAtPath: file.path) }
    }

    /// Deletes a photo for good, and the folder of its city once that's empty.
    public static func delete(_ file: URL, in photosFolder: URL) throws(FormatError) {
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            throw FormatError("\(file.lastPathComponent) couldn't be deleted: \(error.localizedDescription)")
        }
        let folder = file.deletingLastPathComponent().standardizedFileURL
        // rmdir leaves a folder with anything in it alone.
        if folder.path != photosFolder.standardizedFileURL.path { rmdir(folder.path) }
    }
}
