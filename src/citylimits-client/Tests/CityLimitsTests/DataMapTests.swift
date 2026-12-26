import Foundation
import Raylib
import Testing

@testable import CityLimits

struct DataMapTests {
    // How light a colour looks, from 0 to 100 (CIE L*).
    private static func lightness(_ color: Color) -> Double {
        func linear(_ part: UInt8) -> Double {
            let value = Double(part) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 116 * cbrt(0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)) - 16
    }

    @Test func theBandsBrightenEvenlySoTheyReadInGrey() {
        let bands = Palette.dataBands.map(Self.lightness)
        for (low, high) in zip(bands, bands.dropFirst()) { #expect(high - low >= 10) }
        // The lightest ground a map dims, to a third, is darker than the lowest band.
        #expect(Self.lightness(Color(r: 85, g: 85, b: 85, a: 255)) < bands[0])
    }

    @Test func powerReadsInGrey() {
        let (lit, dark, line) = (Self.lightness(Palette.dataPowered), Self.lightness(Palette.dataUnpowered), Self.lightness(Palette.dataLine))
        #expect(lit - dark >= 15 && dark - line >= 15)
    }
}
