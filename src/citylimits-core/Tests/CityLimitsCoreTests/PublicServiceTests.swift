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

    @Test func aBuildingsDrawingIsReadReplacedAndTakenAway() throws {
        let folder = URL(fileURLWithPath: "/mods/schools")
        func apply(_ entry: String, to definitions: CityDefinitions) throws -> CityDefinitions { try definitions.applying([Self.xml(entry)], folder: folder) }
        let drawn = try apply(#"<building id="school" on="hospital"><art drawings="art/school.png"/></building>"#, to: Self.education)
        #expect(drawn.building("school")?.drawing == "/mods/schools/art/school.png")
        #expect(drawn.art.map(\.path) == ["/mods/schools/art/school.png"] && drawn.art[0].layout?.check(width: 48, height: 48) == nil)
        #expect(ZoneArtLayout.building(on: .hospital).check(width: 64, height: 48) == "is 64 by 48 pixels, and needs to be 48 by 48")
        // It's only for show, so two computers with and without it run the same city.
        #expect(drawn.checksum() == Self.education.checksum())

        // A later mod that leaves it out leaves it alone.
        #expect(try apply(#"<building id="school" on="hospital" price="900"/>"#, to: drawn).building("school")?.drawing != nil)
        #expect(try apply(#"<building id="school" on="hospital"><art/></building>"#, to: drawn) == Self.education)
        #expect(throws: FormatError.self) { try apply(#"<building id="school" on="hospital"><art drawings="../school.png"/></building>"#, to: drawn) }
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

    // MARK: In a city

    // Fifteen zones of residents in a row, one to a block, and a school beside the middle one.
    private static func row(powered: Bool = true, road: Bool = true, building: String = "school", definitions: CityDefinitions = education) -> CitySimulation {
        let city = Self.city(definitions)
        for column in 0..<15 {
            let x = column * 8 + 2
            city.perform(.build(BuildStroke(.zoneResidential, x, 50)))
            let center = city.map[x, 50]
            city.map.setState(x, 50, TileState(center.kind, center.use, development: 1, zonePart: center.zonePart))
        }
        city.perform(.setFunds(100_000))
        #expect(city.perform(.build(BuildStroke(.building, 61, 53, type: building))).wasTaken)
        if road { city.perform(.build(BuildStroke(.road, 59, 53))) }
        if powered { city.perform(.build(BuildStroke(.coalPowerPlant, 64, 53))) }
        city.tracePowerNow()
        return city
    }

    @Test func aServiceReachesTheResidentsAroundItsBuildings() throws {
        // Two blocks either way of the middle one, of fifteen.
        #expect(Self.row().cover(of: "education") == 33)
        #expect(Self.row(powered: false).cover(of: "education") == 20)
        #expect(Self.row(powered: false, road: false).cover(of: "education") == 20)
        let bigger = try Self.education.applying([Self.xml(#"<building id="college" on="hospital" price="900"/>"#)])
        #expect(Self.row(building: "college", definitions: bigger).cover(of: "education") == 46)
        #expect(Self.city().cover(of: "education") == 0 && Self.row().cover(of: "magic") == 0)
        // Asked again after a change with the city paused, it's counted again.
        let city = Self.row()
        #expect(city.standing(on: .cover("education")) == 33)
        city.perform(.build(BuildStroke(.bulldoze, 61, 53)))
        #expect(city.standing(on: .cover("education")) == 0)
    }

    @Test func whatABuildingWouldReachIsWhatItReachesOnceBuilt() throws {
        let sold = try Self.education.applying([Self.xml(#"<building id="college" on="hospital" price="900"/>"#)])
        func building(_ id: String, _ x: Int, _ y: Int) -> BuildStroke { BuildStroke(.building, x, y, type: id) }
        let city = Self.row(definitions: sold)
        let same = try #require(city.reachIfBuilt(building("school", 61, 57)))
        #expect(same.cover?.percentNow == 33 && same.cover?.percent ?? 0 >= 33 && same.cover?.service == .publicService("education") && same.changes.isEmpty)

        // Far from the first, so it only adds.
        let far = try #require(city.reachIfBuilt(building("college", 109, 53)))
        #expect(far.cover?.percent ?? 0 > 33 && far.blocks.count == 15 * 13 && far.columns == 15)
        #expect(far.blocks[6 * 15 + 7] == .reached && far.blocks[6 * 15 + 13] == .gained && far.blocks[0] == .outOfReach)
        #expect(city.cover(of: "education") == 33, "asking builds nothing")
        city.perform(.build(BuildStroke(.building, 109, 53, type: "college")))
        city.perform(.build(BuildStroke(.road, 107, 53)))
        city.perform(.build(BuildStroke(.coalPowerPlant, 112, 53)))
        city.tracePowerNow()
        #expect(city.cover(of: "education") == far.cover?.percent)
        for block in far.blocks.indices {
            let strength = city.coverStrength(of: "education", block % 15 * 8, block / 15 * 8)
            #expect((strength > 0) == (far.blocks[block] != .outOfReach))
        }

        // What it's funded at counts, before there's a building to pay for too.
        let bare = Self.city(sold)
        #expect(bare.reachIfBuilt(building("school", 61, 53))?.cover?.percent == 0, "nobody lives there")
        #expect(bare.coverStrength(of: "education", 61, 53) == 0 && bare.reachIfBuilt(building("school", -1, 53)) == nil && bare.reachIfBuilt(building("school", 120, 0)) == nil)
        city.perform(.build(BuildStroke(.bulldoze, 61, 53)))
        city.perform(.build(BuildStroke(.bulldoze, 109, 53)))
        city.perform(.setPublicServiceFunding("education", 50))
        #expect(city.cover(of: "education") == 0 && city.reachIfBuilt(building("school", 61, 53))?.cover?.percent == 16)
        let shop = Self.city(try CityDefinitions.base.applying([Self.xml(#"<building id="shop" on="hospital" name="Shop"/>"#)]))
        #expect(shop.reachIfBuilt(building("shop", 61, 53)) == nil && shop.reachIfBuilt(building("school", 61, 53)) == nil)
    }

    @Test func aBudgetIsEstimatedAtOtherFunding() {
        let city = Self.row()
        city.run(steps: CityCalendar.stepsPerCount * 2)
        var levels = city.budget.levels
        levels[publicService: "education"] = 30
        #expect(levels != city.budget.levels && city.estimateBudget(at: levels).publicServiceCost == 30 && city.estimateBudget().publicServiceCost == 100)
        levels[publicService: "education"] = 100
        #expect(levels == city.budget.levels)
    }

    @Test func fundingCountsForCostCoverAndInfluence() throws {
        let lifts = try Self.education.applying([Self.xml(#"""
            <building id="school" on="hospital"><influences><influence effect="landValue" strength="100" reach="0"/></influences></building>
            """#)])
        let city = Self.row(definitions: lifts)
        func count() {
            city.run(steps: CityCalendar.stepsPerCount * 2)
        }
        count()
        #expect(city.budget.estimated?.publicServices == [.init(service: "education", request: 100, funded: 100)])
        #expect(city.influences.at(.landValue, 61, 53) == 100 && CityQuery(city, 61, 53)?.details == .building(
            money: -100, fee: nil, service: .init(id: "education", name: "Education", funding: 100, cover: 100, reached: city.cover(of: "education"))))
        let paid = city.estimateBudget()
        #expect(paid.dealCost == 0 && paid.expenses == paid.powerCost + paid.roadFunded + 100)

        city.perform(.setPublicServiceFunding("education", 40))
        count()
        #expect(city.estimateBudget().publicServiceCost == 40 && city.influences.at(.landValue, 61, 53) == 40)
        #expect(CityQuery(city, 61, 53)?.details == .building(
            money: -40, fee: nil, service: .init(id: "education", name: "Education", funding: 40, cover: 40, reached: city.cover(of: "education"))))
        // It serves two in five of those it did, so what funding saves is felt.
        let near = city.reach.percent(of: .publicService("education"), at: city.tickCount, effect: CityBudget.fullServiceEffect)
        #expect(near > 0 && city.cover(of: "education") == near * 400 / 1000)
        city.perform(.setPublicServiceFunding("education", 0))
        count()
        #expect(city.cover(of: "education") == 0 && city.influences.at(.landValue, 61, 53) == 0)

        // A city with no money pays none of it, whatever it's set to.
        city.perform(.setPublicServiceFunding("education", 100))
        city.perform(.setTaxRate(0))
        city.perform(.setFunds(0))
        count()
        #expect(city.budget.estimated?.cut == true && city.budget.effect(ofPublicService: "education") == 0)
    }

    /// The year's cost comes out of the treasury once, and a city opened partway through one ends it the same.
    @Test func aYearOfItIsPaidAndSavedPartwayThrough() throws {
        let city = SimulationParityTests.scriptedTown(definitions: Self.education, fullSize: true)
        let spot = try #require((2..<118).lazy.flatMap { x in (2..<98).lazy.map { (x, $0) } }.first { x, y in
            city.perform(.build(BuildStroke(.building, x, y, type: "school"))).wasTaken
        })
        #expect(city.map[spot.0, spot.1].type > 0)
        city.run(steps: CityCalendar.stepsPerYear + 5)
        city.perform(.setPublicServiceFunding("education", 50))
        city.run(steps: CityCalendar.stepsPerYear / 2)
        #expect(!city.budget.publicServiceFunds.isEmpty && city.budget.publicServiceEffects == ["education": 500])
        let back = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: Self.education).city
        #expect(back.budget.publicServiceFunds == city.budget.publicServiceFunds && back.budget.estimated == city.budget.estimated)
        for city in [city, back] { city.run(steps: CityCalendar.stepsPerYear) }
        #expect(back.checksum() == city.checksum() && back.treasury.funds == city.treasury.funds)
        #expect((50...100).contains(try #require(city.budget.lastYear).publicServiceCost))
    }

    @Test func residentsMindBeingWithoutAServiceTheyExpect() {
        let city = Self.row(powered: false)
        city.perform(.build(BuildStroke(.bulldoze, 61, 53)))
        city.census.cityPopulation = 4999
        let before = city.ratingPoints(on: .services)
        #expect(city.mostMissedService == nil)
        city.census.cityPopulation = 5000
        #expect(city.ratingPoints(on: .services) == before - 15 && city.mostMissedService?.id == "education")
        #expect([100, 60, 30, 0].map(RatingScale.publicService.points) == [0, 0, -7, -15])
    }

    @Test func petitionsTopicsAndReadingsCanGoByIt() throws {
        // In two files, the one that uses the service read first.
        let uses = SpecFile("a.xml", #"""
            <definitions version="1">
              <ordinance id="books" name="Free books" category="other" money="-1"><petition when="cover:education" below="40" priority="100"/></ordinance>
              <topic id="noSchools" advisor="planning" when="cover:education" below="40"><headline>Only {figure}%</headline><advice>{cover:education}</advice></topic>
              <petitioner id="wren" name="Wren" issue="cover:education"/>
              <building id="hall" on="hospital" name="Hall"><provides service="education"/><readings><reading label="Reached" of="cover:education"/></readings></building>
            </definitions>
            """#)
        let service = SpecFile("z.xml", #"<definitions version="1"><publicService id="education" name="Education"/></definitions>"#)
        let definitions = try CityDefinitions.base.applying([uses, service])
        #expect(try CityDefinitions(rules: definitions.rules { _ in nil }, art: URL(fileURLWithPath: "/art")) == definitions)
        #expect(definitions.petitioner(for: .cover("education"))?.id == "wren")
        let city = Self.row(building: "hall", definitions: { var made = definitions; made.buildings[made.buildings.count - 1].price = 0; return made }())
        city.census.cityPopulation = 2000
        #expect(city.mostWanted?.id == "books" && CityQuery(city, 61, 53)?.extras == [.init(label: "Reached", value: .percent(33))])
        #expect(throws: FormatError("a.xml: ordinance 'books': 'cover:education' isn't about a public service there is.")) {
            try CityDefinitions.base.applying([SpecFile("a.xml", uses.text.replacing(#"<provides service="education"/>"#, with: ""))])
        }
        // A player's own news of a service the city doesn't have is never told.
        let news = NewsTrigger(id: "dunces", conditions: [.init(condition: .cover("education"), limit: .below(40))])
        #expect(news.holds(in: city) && !news.holds(in: Self.city(.base)))
    }

    @Test func fundingWhoseModIsGoneIsKept() throws {
        let city = Self.city()
        city.perform(.setPublicServiceFunding("education", 60))
        let without = try CityFiles.read(bytes: CityFiles.bytes(city)).city
        #expect(without.perform(.setPublicServiceFunding("education", 70)) == .refused(.noService))
        let back = try CityFiles.read(bytes: CityFiles.bytes(without), definitions: Self.education).city
        #expect(back.budget.funding(ofPublicService: "education") == 60)
    }

    @Test func newsOfAServiceNoModHasSkipsTheMod() throws {
        let mods = FileManager.default.temporaryDirectory.appendingPathComponent("services-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: mods) }
        for (id, service) in [("a-schools", "education"), ("b-news", "magic")] {
            let mod = mods.appendingPathComponent(id)
            try FileManager.default.createDirectory(at: mod, withIntermediateDirectories: true)
            try "<mod version=\"1\" id=\"\(id)\" name=\"M\"/>".write(to: mod.appendingPathComponent("mod.xml"), atomically: true, encoding: .utf8)
            try """
                <definitions version="1"><publicService id="education" name="Education"/>
                <ticker><news id="dunces" when="cover:\(service)" below="40"><headline>Hm</headline></news></ticker></definitions>
                """.write(to: mod.appendingPathComponent("all.xml"), atomically: true, encoding: .utf8)
        }
        let (definitions, problems) = SpecFolders.loadMods(mods, onto: .base)
        #expect(definitions.mods.map(\.id) == ["a-schools"])
        #expect(problems == ["The mod 'b-news' was skipped: news 'dunces': 'cover:magic' isn't about a public service there is."])
    }

    @Test func badPayInASaveIsRefused() throws {
        let city = Self.city()
        var parts = Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
        let pay: JSON = .object([("service", .string("a")), ("paid", .int(1)), ("effect", .int(1001))])
        parts["budget"] = parts["budget"]?.with("publicServicePay", .array([pay]))
        #expect(throws: FormatError("budget.publicServicePay[0].effect: needs a number from 0 to 1000, not 1001.")) {
            try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: Self.education)
        }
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
