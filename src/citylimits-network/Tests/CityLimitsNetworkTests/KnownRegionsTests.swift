import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

struct KnownRegionsTests {
    private func region(_ digit: String, city: String? = nil) throws -> KnownRegion {
        var region = try KnownRegion(
            Invite(text: "citylimits://[fe80::1]:4321/1/hybrid/\(String(repeating: digit, count: 64))/\(String(repeating: "0", count: 32))"))
        region.city = city
        return region
    }

    @Test func theListReadsBackWithTheLatestFirst() throws {
        var known = KnownRegions()
        known.name = "Ann \"of\" Porto"
        known.remember(try region("a", city: "Port Town"))
        known.remember(try region("b"))
        #expect(try KnownRegions(text: known.text) == known)
        // Joined again at another address, it's the same region, with its city.
        var moved = try region("a")
        moved.address = "10.0.0.2"
        known.remember(moved)
        #expect(known.regions.map(\.address) == ["10.0.0.2", "fe80::1"] && known.regions[0].city == "Port Town")
        known.forget(moved.fingerprint)
        #expect(known.regions.count == 1)
        #expect(!known.text.contains(String(repeating: "0", count: 32)))
    }

    @Test func aDamagedListIsRefused() throws {
        var known = KnownRegions()
        known.remember(try region("a"))
        for (from, to) in [("citylimits-regions", "x"), ("4321", "0"), ("hybrid", "none"), ("aaaa\"", "\""), ("fe80::1", "a b"), ("\"version\": 1", "\"version\": 2")] {
            let text = known.text.replacingOccurrences(of: from, with: to)
            #expect(text != known.text)
            #expect(throws: FormatError.self, "\(from)") { try KnownRegions(text: text) }
        }
    }
}
