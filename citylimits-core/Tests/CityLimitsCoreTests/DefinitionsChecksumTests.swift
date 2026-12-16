import Testing

@testable import CityLimitsCore

struct DefinitionsChecksumTests {
    @Test func itTellsApartWhatACityRunsOn() throws {
        let base = CityDefinitions.base
        var changed = [base, base, base, base]
        changed[1].economy.startingFunds += 1
        changed[2].mods = [AppliedMod(id: "hotels", name: "Hotels", version: "1")]
        changed[3].mods = [AppliedMod(id: "hotels", name: "Hotels", version: "2")]
        #expect(Set(changed.map { $0.checksum() }).count == 4)
        #expect(changed[0].checksum() == CityDefinitions.base.checksum())
    }
}
