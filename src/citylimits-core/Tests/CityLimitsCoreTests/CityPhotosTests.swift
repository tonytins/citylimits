import CityLimitsFiles
import Foundation
import Testing

@testable import CityLimitsCore

/// Where photos of cities go.
struct CityPhotosTests {
    private static let png = [UInt8](Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNoAAAAggCBd81ytgAAAABJRU5ErkJggg==")!)

    private func inAFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("photos-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private func city(_ name: String) -> CitySimulation {
        let city = CitySimulation(map: TerrainGenerator.generate(seed: 7), seed: 7)
        city.perform(.rename(name))
        return city
    }

    @Test func aPhotoSaysHowTheCityStoodAndNeverReplacesAnother() throws {
        try inAFolder { folder in
            let city = city("Joffburg")
            let details = CityPhotos.details(of: city, mayor: "Ann")
            let first = try CityPhotos.save(Self.png, details, in: folder)
            let second = try CityPhotos.save(Self.png, details, in: folder)

            #expect(first.path.hasSuffix("/Joffburg/Joffburg 1900-01.png"))
            #expect(second.lastPathComponent == "Joffburg 1900-01 (2).png")
            #expect(try PhotoFile.details(of: first) == details)
            #expect(details.cityID == city.id && details.mayor == "Ann" && details.people == 0 && details.funds == city.treasury.funds)
        }
    }

    @Test func citiesOfOneNameHaveAFolderEach() throws {
        try inAFolder { folder in
            let (mine, other) = (city("Bridgeport"), city("Bridgeport"))
            for (city, expected) in [(mine, "Bridgeport"), (other, "Bridgeport (2)"), (mine, "Bridgeport"), (other, "Bridgeport (2)")] {
                let file = try CityPhotos.save(Self.png, CityPhotos.details(of: city, mayor: nil), in: folder)
                #expect(file.deletingLastPathComponent().lastPathComponent == expected)
            }
        }
    }

    @Test func aNameAFolderCantHaveIsMadeOneItCan() throws {
        try inAFolder { folder in
            var details = CityPhotos.details(of: city("Joffburg"), mayor: nil)
            details.city = "../A/B"
            let file = try CityPhotos.save(Self.png, details, in: folder)
            #expect(file.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path)
        }
    }

    @Test func aPhotoThatCantBeWrittenSaysSo() throws {
        try inAFolder { folder in
            // A file is where the folder would be.
            try Data().write(to: folder)
            #expect(throws: FormatError.self) { try CityPhotos.save(Self.png, CityPhotos.details(of: city("Joffburg"), mayor: nil), in: folder) }
            #expect(throws: FormatError.self) { try CityPhotos.save([1, 2, 3], CityPhotos.details(of: city("Joffburg"), mayor: nil), in: folder) }
        }
    }

    // Saves a photo of a city as it stood in a month, taken `age` seconds ago.
    private func take(_ id: UUID, _ name: String, _ year: Int, _ month: Int, age: Double = 0, in folder: URL) throws -> URL {
        let file = try CityPhotos.save(Self.png, PhotoDetails(cityID: id, city: name, mayor: nil, year: year, month: month, people: 0, funds: 0), in: folder)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: file.path)
        return file
    }

    @Test func anAlbumHasACitysPhotosInTheCitysOrderUnderItsLastName() throws {
        try inAFolder { folder in
            let (first, second) = (UUID(), UUID())
            let late = try take(first, "Zed", 1950, 1, age: 30, in: folder)
            // Two from one month go by when they were taken, whatever they're called.
            let june = [try take(first, "Zed", 1900, 6, age: 10, in: folder), try take(first, "Zed", 1900, 6, age: 20, in: folder)]
            let renamed = try take(first, "Alder", 1960, 2, in: folder)
            _ = try take(second, "Birch", 1900, 1, in: folder)

            let albums = CityPhotos.albums(in: folder)
            #expect(albums.map(\.name) == ["Alder", "Birch"])
            #expect(albums.first?.cityID == first)
            #expect(albums.first?.photos.map(\.file.lastPathComponent) == [june[1], june[0], late, renamed].map(\.lastPathComponent))
        }
    }

    @Test func aPhotoThatDoesntSayWhoseItIsHasAnAlbumOfItsOwn() throws {
        try inAFolder { folder in
            #expect(CityPhotos.albums(in: folder).isEmpty && !CityPhotos.hasPhotos(in: folder))
            let photo = try take(UUID(), "Zed", 1900, 1, in: folder)
            try Data(Self.png).write(to: folder.appendingPathComponent("cropped.PNG"))
            try Data("no picture".utf8).write(to: folder.appendingPathComponent("broken.png"))
            try Data("notes".utf8).write(to: folder.appendingPathComponent("notes.txt"))

            let albums = CityPhotos.albums(in: folder)
            #expect(albums.map(\.name) == ["Zed", nil])
            #expect(Set(albums.last?.photos.map(\.file.lastPathComponent) ?? []) == ["cropped.PNG", "broken.png"])
            #expect(CityPhotos.hasPhotos(in: folder))
            #expect(try CityPhotos.read(photo) == [UInt8](Data(contentsOf: photo)))
            #expect(throws: FormatError.self) { try CityPhotos.read(folder.appendingPathComponent("gone.png")) }
        }
    }

    @Test func aCaptionedPhotoKeepsItsPlaceInTheAlbum() throws {
        try inAFolder { folder in
            let id = UUID()
            let photos = [try take(id, "Zed", 1900, 6, age: 7200, in: folder), try take(id, "Zed", 1900, 6, age: 3600, in: folder)]
            try CityPhotos.caption(photos[0], "The first")
            let album = try #require(CityPhotos.albums(in: folder).first)
            #expect(album.photos.map(\.file.lastPathComponent) == photos.map(\.lastPathComponent))
            #expect(album.photos.map(\.details?.caption) == ["The first", nil])
        }
    }

    @Test func aDeletedPhotoTakesOnlyAnEmptyFolderWithIt() throws {
        try inAFolder { folder in
            let id = UUID()
            let photos = [try take(id, "Zed", 1900, 6, in: folder), try take(id, "Zed", 1900, 7, in: folder)]
            let loose = folder.appendingPathComponent("loose.png")
            try Data(Self.png).write(to: loose)
            let own = photos[0].deletingLastPathComponent()

            try CityPhotos.delete(photos[0], in: folder)
            #expect(FileManager.default.fileExists(atPath: photos[1].path))
            try CityPhotos.delete(photos[1], in: folder)
            #expect(!FileManager.default.fileExists(atPath: own.path))
            #expect(throws: FormatError.self) { try CityPhotos.delete(photos[1], in: folder) }
            try CityPhotos.delete(loose, in: folder)
            #expect(FileManager.default.fileExists(atPath: folder.path) && !CityPhotos.hasPhotos(in: folder))
        }
    }
}
