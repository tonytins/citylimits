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

    // MARK: In the album

    private func pixel(_ frame: [UInt8], _ x: Int, _ y: Int, width: Int) -> [UInt8] { Array(frame[((y * width + x) * 4)..<((y * width + x) * 4 + 4)]) }

    @Test func aPhotoIsShownInTheMiddleOfItsFrame() async throws {
        let photo = try CityPhoto(width: 2, height: 2, pixels: Self.pixels)
        let frame = try await Task.detached { try CityPhoto.framed(photo.png(), width: 4, height: 6) }.value
        #expect(frame.count == 4 * 6 * 4)
        #expect(pixel(frame, 1, 2, width: 4) == [7, 8, 9, 255] && pixel(frame, 2, 3, width: 4) == [4, 5, 6, 255])
        #expect(pixel(frame, 0, 0, width: 4) == pixel(CityPhoto.blank(width: 4, height: 6), 0, 0, width: 4))
    }

    @Test func aBigPhotoIsMadeSmallerInItsOwnShape() throws {
        let red = try CityPhoto(width: 400, height: 100, pixels: [UInt8]((0..<40_000).flatMap { _ in [200, 0, 0, 255] as [UInt8] })).png()
        let frame = try CityPhoto.framed(red, width: 40, height: 40)
        #expect(pixel(frame, 20, 20, width: 40) == [200, 0, 0, 255])
        #expect(pixel(frame, 20, 14, width: 40) != [200, 0, 0, 255] && pixel(frame, 20, 26, width: 40) != [200, 0, 0, 255])
    }

    @Test func oneThatCantBeShownSaysSo() throws {
        let png = try CityPhoto(width: 2, height: 2, pixels: Self.pixels).png()
        #expect(throws: FormatError.self) { try CityPhoto.framed([1, 2, 3], width: 40, height: 40) }
        #expect(throws: FormatError.self) { try CityPhoto.framed(Array(png.prefix(40)), width: 40, height: 40) }
        // Its header asks for more memory than there may be.
        var huge = png
        huge.replaceSubrange(16..<24, with: [0x7F, 0xFF, 0xFF, 0xFF, 0x7F, 0xFF, 0xFF, 0xFF])
        #expect(throws: FormatError.self) { try CityPhoto.framed(huge, width: 40, height: 40) }
    }
}
