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
}
