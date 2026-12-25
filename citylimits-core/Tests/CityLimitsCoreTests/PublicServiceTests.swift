import Foundation
import Testing

@testable import CityLimitsCore

struct PublicServiceTests {
    private static func xml(_ entries: String) -> SpecFile { SpecFile("services.xml", "<definitions version=\"1\">\n\(entries)\n</definitions>") }

    private static let education = try! CityDefinitions.base.applying([xml(#"""
        <building id="school" on="hospital" name="School" price="500" money="-100"><provides service="education"/></building>
        <building id="college" on="hospital" name="College"><provides service="education" strength="250" reach="6"/></building>
        <publicService id="education" name="Education" expectedFrom="5000"/>
        """#)])

    private static func city(_ definitions: CityDefinitions = education) -> CitySimulation {
        CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 1, funds: 10_000, definitions: definitions)
    }

    @Test func buildingsProvideAModsService() throws {
        let made = Self.education
        #expect(made.publicServices == [PublicServiceSpec(id: "education", name: "Education", expectedFrom: 5000)])
        #expect(made.building("school")?.provides == ProvidedService(service: "education", strength: 100, reach: 3))
        #expect(made.building("college")?.provides == ProvidedService(service: "education", strength: 250, reach: 6))
        #expect(CityDefinitions.base.publicServices.isEmpty && CityDefinitions.base.buildings.allSatisfy { $0.provides == nil })

        // A later mod changes what it lists, adds a building to the service, and takes one out of it.
        let changed = try made.applying([Self.xml(#"""
            <publicService id="education" name="Schools"/>
            <building id="library" on="hospital" name="Library"><provides service="education"/></building>
            <building id="school" on="hospital"><provides/></building>
            <building id="college" on="hospital" price="900"/>
            """#)])
        #expect(changed.publicServices == [PublicServiceSpec(id: "education", name: "Schools", expectedFrom: 5000)])
        #expect(changed.building("library")?.provides != nil && changed.building("school")?.provides == nil)
        #expect(changed.building("college")?.provides == made.building("college")?.provides)
    }

    @Test(arguments: [
        (#"<publicService id="education"/>"#, "line 2, <publicService> id: 'education' isn't a public service yet. A new one needs a name."),
        (#"<publicService id="Education" name="E"/>"#, "line 2, <publicService> id: 'Education' needs to be lowercase letters, digits, and single hyphens."),
        (#"<publicService id="42" name="E"/>"#, "line 2, <publicService> id: '42' needs a letter."),
        (#"<publicService id="fire" name="Fire"/>"#, "line 2, <publicService> id: 'fire' is one of the game's own, which <service> changes."),
        (#"<publicService id="a" name="A"/><publicService id="a" name="B"/>"#, "line 2, <publicService> id: 'a' is defined twice."),
        (#"<publicService id="a" name="A" expectedFrom="-1"/>"#, "line 2, <publicService> expectedFrom: needs a number from 0 to 10000000, not -1."),
        ((1...9).map { #"<publicService id="s\#($0)" name="S"/>"# }.joined(), "line 2, <publicService> id: 's9' would be public service 9; the most is 8."),
        (#"<building id="a" on="hospital" name="A"><provides service="magic"/></building>"#, "line 2, <provides> service: 'magic' isn't a public service."),
        (#"<building id="a" on="hospital" name="A"><provides service="fire"/></building>"#, "line 2, <provides> service: 'fire' isn't a public service."),
        (#"<building id="a" on="hospital" name="A"><provides reach="2"/></building>"#, "line 2, <provides> service: is required."),
        (#"<publicService id="a" name="A"/><building id="a" on="hospital" name="A"><provides service="a" reach="9"/></building>"#, "line 2, <provides> reach: needs a number from 0 to 8, not 9."),
    ])
    func aMistakeRefusesTheFile(entries: String, message: String) {
        #expect(throws: FormatError("services.xml: \(message)")) { try CityDefinitions.base.applying([Self.xml(entries)]) }
    }

    /// Funding is kept and replayed, and changes the checksum only while it isn't full, since a
    /// region compares that with older versions'.
    @Test func fundingIsSavedAndReplayed() throws {
        let city = Self.city(), before = city.checksum()
        var log = CommandLog(of: city)
        city.onCommand = { log.record($0, at: city.tickCount) }
        #expect(city.budget.funding(ofPublicService: "education") == 100)
        #expect(city.perform(.setPublicServiceFunding("education", 60)) == .done && city.budget.funding(ofPublicService: "education") == 60)
        for bad in [-1, 101, .max] { #expect(city.perform(.setPublicServiceFunding("education", bad)) == .refused(.fundingOutOfRange)) }
        let set = city.checksum()
        #expect(set != before)
        let back = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: Self.education).city
        #expect(back.checksum() == set && back.budget.funding(ofPublicService: "education") == 60)
        let again = Self.city()
        try CommandLog(text: log.text()).replay(on: again)
        #expect(again.checksum() == set)
        city.perform(.setPublicServiceFunding("education", 100))
        #expect(city.checksum() == before)
    }

    /// Nothing in a city goes by a service yet, so one with a school runs as it would with the
    /// school in no service.
    @Test func aServiceChangesNothingInACityYet() throws {
        let plain = try Self.education.applying([Self.xml(#"<building id="school" on="hospital"><provides/></building>"#)])
        let cities = [Self.city(), Self.city(plain)]
        for city in cities {
            #expect(city.perform(.build(BuildStroke(.building, 10, 10, type: "school"))).wasTaken)
            city.run(steps: 2000)
        }
        #expect(cities[0].treasury.funds < 9500 && cities[0].checksum() == cities[1].checksum())
    }

    @Test func fundingWhoseModIsGoneIsKept() throws {
        let city = Self.city()
        city.perform(.setPublicServiceFunding("education", 60))
        let without = try CityFiles.read(bytes: CityFiles.bytes(city)).city
        #expect(without.perform(.setPublicServiceFunding("education", 70)) == .refused(.noService))
        let back = try CityFiles.read(bytes: CityFiles.bytes(without), definitions: Self.education).city
        #expect(back.budget.funding(ofPublicService: "education") == 60)
    }

    @Test(arguments: [
        ([("9", 5)], "budget.publicServiceFunding[0].service: '9' can't name a public service, or is there twice."),
        ([("a", 5), ("a", 6)], "budget.publicServiceFunding[1].service: 'a' can't name a public service, or is there twice."),
        ([("a", 100)], "budget.publicServiceFunding[0].percent: needs a number from 0 to 99, not 100."),
        ((0...32).map { ("a\($0)", 5) }, "budget.publicServiceFunding: lists 33 services; the most is 32."),
    ])
    func badFundingInASaveIsRefused(funding: [(String, Int)], message: String) throws {
        let city = Self.city()
        var parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        parts["budget"] = parts["budget"]?.with("publicServiceFunding", .array(funding.map { .object([("service", .string($0.0)), ("percent", .int($0.1))]) }))
        #expect(throws: FormatError(message)) { try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: Self.education) }
    }
}
