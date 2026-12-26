import Foundation
import Testing

@testable import CityLimitsFiles

/// A photo's details, kept in a PNG's text chunk.
struct PhotoFileTests {
    // A whole PNG, of one grey pixel.
    static let png = [UInt8](Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNoAAAAggCBd81ytgAAAABJRU5ErkJggg==")!)
    static let details = PhotoDetails(
        cityID: UUID(uuidString: "6F9619FF-8B86-D011-B42D-00CF4FC964FF")!, city: "Château \"Joff\"", mayor: "Ann", year: 1950, month: 7, people: 4260, funds: -120)

    // A photo whose details are this JSON, made by hand.
    private static func photo(_ json: String, after keyword: [UInt8] = Array("CityLimits".utf8) + [0, 0, 0, 0, 0]) -> [UInt8] {
        let contents = Array("iTXt".utf8) + keyword + Array(json.utf8)
        var chunk: [UInt8] = []
        BigEndian.append32(UInt32(contents.count - 4), to: &chunk)
        chunk += contents
        BigEndian.append32(CRC32.compute(contents), to: &chunk)
        return Array(png[..<33]) + chunk + Array(png[33...])
    }

    private static let id = #""cityId":"6f9619ff-8b86-d011-b42d-00cf4fc964ff""#

    @Test func detailsReadBackAndTheRestOfThePictureIsUntouched() throws {
        let photo = try PhotoFile.adding(Self.details, to: Self.png)
        #expect(try PhotoFile.details(in: photo) == Self.details)
        #expect(photo.starts(with: Self.png[..<33]) && photo.suffix(Self.png.count - 33) == Self.png[33...])

        var nameless = Self.details
        nameless.mayor = nil
        #expect(try PhotoFile.details(in: PhotoFile.adding(nameless, to: Self.png)) == nameless)
    }

    @Test func onlyTheStartOfAFileIsNeeded() throws {
        let photo = try PhotoFile.adding(Self.details, to: Self.png)
        #expect(try PhotoFile.details(in: Array(photo.dropLast(30))) == Self.details)

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: file) }
        try DiskFile.replace(file, with: photo)
        #expect(try PhotoFile.details(of: file) == Self.details)
        #expect(throws: FormatError.self) { try PhotoFile.details(of: file.appendingPathExtension("gone")) }
    }

    @Test func aPictureWithNoDetailsHasNone() throws {
        #expect(try PhotoFile.details(in: Self.png) == nil)
        #expect(try PhotoFile.details(in: Self.photo("{}", after: Array("Comment".utf8) + [0, 0, 0, 0, 0])) == nil)
    }

    @Test func aLaterVersionsKeysAreSkipped() throws {
        let found = try PhotoFile.details(in: Self.photo("{\"version\":1,\(Self.id),\"city\":\"Joffburg\",\"year\":1900,\"month\":1,\"people\":0,\"funds\":20000,\"weather\":{\"rain\":true}}"))
        #expect(found?.city == "Joffburg" && found?.mayor == nil)
    }

    @Test(arguments: [
        #"{"version":2}"#, "{", "[]", #"{"version":1}"#,
        "{\"version\":1,\(id),\"city\":\"\",\"year\":1900,\"month\":1,\"people\":0,\"funds\":0}",
        "{\"version\":1,\(id),\"city\":\"A\\nB\",\"year\":1900,\"month\":1,\"people\":0,\"funds\":0}",
        "{\"version\":1,\(id),\"city\":\"A\",\"year\":1900,\"month\":13,\"people\":0,\"funds\":0}",
        "{\"version\":1,\(id),\"city\":\"A\",\"year\":1900,\"month\":1,\"people\":-1,\"funds\":0}",
        #"{"version":1,"cityId":"nobody","city":"A","year":1900,"month":1,"people":0,"funds":0}"#,
    ])
    func detailsThatCantBeTrueAreRefused(json: String) {
        #expect(throws: FormatError.self) { try PhotoFile.details(in: Self.photo(json)) }
    }

    @Test func damageIsRefusedAndNeverTraps() throws {
        #expect(throws: FormatError.self) { try PhotoFile.adding(Self.details, to: Array("GIF89a".utf8)) }
        #expect(throws: FormatError.self) { try PhotoFile.adding(Self.details, to: Array(Self.png[..<20])) }
        #expect(throws: FormatError.self) { try PhotoFile.details(in: []) }
        #expect(throws: FormatError.self) { try PhotoFile.details(in: Self.photo("{}", after: Array("CityLimits".utf8) + [0, 1, 0, 0, 0])) }

        let photo = try PhotoFile.adding(Self.details, to: Self.png)
        for index in 33..<(photo.count - Self.png.count + 33) {
            var damaged = photo
            damaged[index] ^= 0xFF
            #expect((try? PhotoFile.details(in: damaged)) != Self.details)
        }
        for length in 0..<photo.count { _ = try? PhotoFile.details(in: Array(photo[..<length])) }
    }

    @Test func aCaptionIsAddedChangedAndTakenAwayAndNothingElseIs() throws {
        let photo = try PhotoFile.adding(Self.details, to: Self.png)
        let captioned = try PhotoFile.captioning(photo, "  The bridge,\n\"finished\" 🌉 ")
        var expected = Self.details
        expected.caption = "The bridge,\n\"finished\" 🌉"
        #expect(try PhotoFile.details(in: captioned) == expected)
        #expect(captioned.starts(with: Self.png[..<33]) && captioned.suffix(Self.png.count - 33) == Self.png[33...])
        #expect(try PhotoFile.details(in: PhotoFile.captioning(captioned, "Again"))?.caption == "Again")
        #expect(try PhotoFile.captioning(captioned, " \n") == photo)
    }

    @Test func aCaptionLeavesALaterVersionsKeys() throws {
        let photo = Self.photo("{\"version\":1,\(Self.id),\"weather\":{\"rain\":true},\"city\":\"Joffburg\",\"year\":1900,\"month\":1,\"people\":0,\"funds\":0}")
        let captioned = try PhotoFile.captioning(photo, "Rain")
        #expect(try PhotoFile.details(in: captioned)?.caption == "Rain")
        #expect(String(decoding: captioned, as: UTF8.self).contains(#""weather":{"rain":true}"#))
    }

    @Test func aCaptionThatCantBeKeptIsRefused() throws {
        let photo = try PhotoFile.adding(Self.details, to: Self.png)
        #expect(throws: FormatError.self) { try PhotoFile.captioning(photo, String(repeating: "a", count: 301)) }
        #expect(throws: FormatError.self) { try PhotoFile.captioning(photo, "a" + String(repeating: "\u{301}", count: 5000)) }
        #expect(throws: FormatError.self) { try PhotoFile.captioning(photo, "a\tb") }
        #expect(throws: FormatError.self) { try PhotoFile.captioning(Self.png, "Nobody's") }
        #expect(throws: FormatError.self) { try PhotoFile.captioning(Self.photo(#"{"version":2}"#), "Later") }
        // Nor is one read from a file that has it.
        let long = String(repeating: "a", count: 301)
        #expect(throws: FormatError.self) {
            try PhotoFile.details(in: Self.photo("{\"version\":1,\(Self.id),\"city\":\"A\",\"year\":1900,\"month\":1,\"people\":0,\"funds\":0,\"caption\":\"\(long)\"}"))
        }
    }
}
