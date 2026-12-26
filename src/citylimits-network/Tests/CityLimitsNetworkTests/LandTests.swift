import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

/// What a player's game takes for a region's land, for the cities on it, and for how they look.
struct LandTests {
    private func client() throws -> RegionClient {
        let host = try Identity.make().publicIdentity
        return try RegionClient(
            .make(), hostFingerprint: host.fingerprint, hostExchange: .classical, code: nil, name: "Ann", version: "0.9.8",
            art: ArtCache(folder: FileManager.default.temporaryDirectory), send: { _ in })
    }

    @Test(arguments: RegionLand.Size.allCases)
    func landOfEitherSizeArrives(size: RegionLand.Size) throws {
        let (client, land) = (try client(), RegionLand(seed: 2000, size: size))
        let text = Data(land.text.utf8)
        try client.take(.land(seed: 2000, bytes: text.count, name: "Valley"))
        for start in stride(from: 0, to: text.count, by: HostLine.dataBytes) {
            #expect(client.land == nil)
            try client.take(.data(text[start..<min(start + HostLine.dataBytes, text.count)]))
        }
        #expect(client.land?.ground == land)

        for quarter in size.quarters { try client.take(.settled(quarter, name: "Town")) }
        #expect(client.settled.count == size.count)
        guard size == .four else { return }
        #expect(throws: FormatError.self) { try client.take(.settled(.north, name: "Town")) }
        #expect(throws: FormatError.self) { try client.take(.sight(.middle, people: 5, mayor: nil, changed: nil)) }
        #expect(client.settled.count == 4)
    }

    @Test func landOfNoSizeIsRefused() throws {
        for bytes in [0, RegionLand.Size.four.textBytes - 1, RegionLand.Size.nine.textBytes + 1] {
            #expect(throws: FormatError.self) { try client().take(.land(seed: 1, bytes: bytes, name: "Valley")) }
        }
        #expect(throws: FormatError.self) { try client().take(.settled(.northwest, name: "Town")) }
    }

    private func settled() throws -> RegionClient {
        let (client, land) = (try client(), RegionLand(seed: 2000))
        try client.take(.land(seed: 2000, bytes: land.text.utf8.count, name: "Valley"))
        for part in HostLine.parts(of: Array(land.text.utf8)) { try client.take(.data(part)) }
        return client
    }

    @Test func aCityIsShownWholeAndThenByWhatChanged() throws {
        let client = try settled()
        let map = RegionLand(seed: 2000).map(of: .northwest)
        let before = CityPicture(of: map)
        try client.take(.sight(.northwest, people: 5, mayor: nil, changed: nil))
        for part in before.parts { try client.take(.picture(part)) }
        #expect(client.sights[.northwest] == CitySight(people: 5, mayor: nil, picture: before))

        for x in 0..<map.width { map.setState(x, 50, TileState(.grass, .road)) }
        map.setState(119, 99, TileState(.grass, .rail))
        let after = CityPicture(of: map)
        let changes = after.changes(since: before)
        try client.take(.sight(.northwest, people: 6, mayor: nil, changed: changes.count / 3))
        // It's as it was until all of it is here.
        try client.take(.tiles(Data(changes.prefix(30))))
        #expect(client.sights[.northwest]?.people == 5)
        try client.take(.tiles(Data(changes.dropFirst(30))))
        #expect(client.sights[.northwest] == CitySight(people: 6, mayor: nil, picture: after))

        try client.take(.sight(.northwest, people: 7, mayor: nil, changed: 0))
        #expect(client.sights[.northwest] == CitySight(people: 7, mayor: nil, picture: after))
    }

    @Test func changesThatFitNoCityAreRefused() throws {
        let client = try settled()
        #expect(throws: FormatError.self) { try client.take(.sight(.northwest, people: 5, mayor: nil, changed: 0)) }
        #expect(throws: FormatError.self) { try client.take(.tiles(Data([0, 0, 0]))) }
        let picture = CityPicture(of: RegionLand(seed: 2000).map(of: .northwest))
        try client.take(.sight(.northwest, people: 5, mayor: nil, changed: nil))
        for part in picture.parts { try client.take(.picture(part)) }
        // Too many, one cut short, one off the map, and one that's no tile.
        for bytes: [UInt8] in [[0, 0, 0, 0, 1, 0], [], [0, 0], [0, 0, 0, 0], [0xFF, 0xFF, 0], [0, 0, 255]] {
            try client.take(.sight(.northwest, people: 5, mayor: nil, changed: 1))
            #expect(throws: FormatError.self, "\(bytes)") { try client.take(.tiles(Data(bytes))) }
        }
        #expect(client.sights[.northwest]?.picture == picture)
    }
}
