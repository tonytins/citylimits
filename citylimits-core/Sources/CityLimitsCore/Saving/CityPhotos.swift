import CityLimitsFiles
import Foundation

public typealias PhotoDetails = CityLimitsFiles.PhotoDetails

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
}
