import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

/// What a player's game takes for a region's land, and which cities it takes on it.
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
        #expect(throws: FormatError.self) { try client.take(.sight(.middle, people: 5, mayor: nil)) }
        #expect(client.settled.count == 4)
    }

    @Test func landOfNoSizeIsRefused() throws {
        for bytes in [0, RegionLand.Size.four.textBytes - 1, RegionLand.Size.nine.textBytes + 1] {
            #expect(throws: FormatError.self) { try client().take(.land(seed: 1, bytes: bytes, name: "Valley")) }
        }
        #expect(throws: FormatError.self) { try client().take(.settled(.northwest, name: "Town")) }
    }
}
