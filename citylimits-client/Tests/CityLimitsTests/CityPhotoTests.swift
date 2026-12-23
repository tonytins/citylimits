import CityLimitsCore
import Testing

@testable import CityLimits

/// A photo made into a PNG, which needs no window.
struct CityPhotoTests {
    // Two pixels wide and two high, from the bottom row up, some of it see-through.
    private static let pixels: [UInt8] = [1, 2, 3, 255, 4, 5, 6, 0, 7, 8, 9, 128, 10, 11, 12, 255]

    @Test func itsTheRightWayUpAndSolid() throws {
        #expect(try CityPhoto(width: 2, height: 2, pixels: Self.pixels).solid() == [7, 8, 9, 10, 11, 12, 1, 2, 3, 4, 5, 6])
    }

    @Test func itBecomesAPNGOffTheMainThread() async throws {
        let photo = try CityPhoto(width: 2, height: 2, pixels: Self.pixels)
        let png = try await Task.detached { try photo.png() }.value
        // The header says it's 2 by 2, with 8 bits each of red, green, and blue.
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 2, 0, 0, 0, 2, 8, 2]))
    }

    @Test func oneWithTooFewPixelsIsRefused() {
        #expect(throws: FormatError.self) { try CityPhoto(width: 2, height: 3, pixels: Self.pixels) }
        #expect(throws: FormatError.self) { try CityPhoto(width: 0, height: 0, pixels: []) }
    }
}
