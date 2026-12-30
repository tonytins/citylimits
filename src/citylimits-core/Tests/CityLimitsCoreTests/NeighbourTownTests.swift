import CityLimitsContent
import CityLimitsText
import Foundation
import Testing

@testable import CityLimitsCore

/// Who the made-up neighbours are, how each deals, and what a mod can make of them.
struct NeighbourTownTests {
    private static func modded(_ xml: String) throws -> CityDefinitions {
        try CityDefinitions.base.applying([SpecFile("towns.xml", "<definitions version=\"1\">\(xml)</definitions>")], folder: URL(fileURLWithPath: "/mods/towns"))
    }

    // Gingerbread Village, which has a line to Copperton in the east.
    private static func village(_ definitions: CityDefinitions = .base) throws -> CitySimulation {
        try CityFiles.read(GameContent.bundled.cities.appendingPathComponent("Gingerbread Village.ctyx"), definitions: definitions).city
    }

    // Enough of them that a new city is all but sure to have one.
    private static let marshes = (1...100).map { "<neighbour id=\"marsh\($0)\" name=\"Marsh \($0)\" pays=\"50\" charges=\"70\" grudgeYears=\"3\"/>" }.joined()

    /// A city can't buy from one of the game's and sell to another at a profit, and each has something to say.
    @Test func theGamesTownsDealFairlyAndSpeak() throws {
        let towns = CityDefinitions.base.neighbours
        let (most, least) = (try #require(towns.map(\.pays).max()), try #require(towns.map(\.charges).min()))
        #expect(most < least)
        for town in towns { #expect(BaseGame.bundled.neighbour(town.id)?.greeting != nil && town.greeting == nil, "\(town.id)") }
    }

    @Test func eachDealsOnItsOwnTerms() throws {
        let city = try Self.village(Self.modded(#"<neighbour id="copperton" pays="44" charges="50" grudgeYears="2"/>"#))
        #expect(city.perform(.makeDeal(.east, .cityBuys, power: 100)) == .done && city.neighbours.deal(with: .east)?.money == 50)
        #expect(city.neighbours.price(.citySells, 250, on: .east) == 110)
        #expect(city.perform(.breakDeal(.east)) == .done)
        #expect(city.neighbours.grudgeUntil(.east) == city.tickCount + 2 * CityCalendar.stepsPerYear)
    }

    /// A city from before towns were in files has the ones it had, whatever a mod adds.
    @Test func aCityFromBeforeKeepsItsNeighbours() throws {
        let names = try Self.village().neighbours.all.map(\.name), modded = try Self.village(Self.modded(Self.marshes))
        #expect(names == ["Stonebridge", "Copperton", "Fairhaven", "Elmstead"] && modded.neighbours.all.map(\.name) == names)
        #expect(modded.neighbours.recorded.isEmpty)
        #expect(try modded.checksum() == Self.village().checksum())
    }

    @Test func aTownStaysWhenItsModIsGone() throws {
        let definitions = try Self.modded(Self.marshes)
        let city = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7, definitions: definitions)
        let marsh = try #require(city.neighbours.all.first { $0.id.hasPrefix("marsh") })
        #expect(marsh.pays == 50 && city.neighbours.recorded.count == 4)
        let bytes = try CityFiles.bytes(city)
        let again = try CityFiles.read(bytes: bytes, definitions: definitions).city
        #expect(again.neighbours.all == city.neighbours.all && again.checksum() == city.checksum())
        let without = try CityFiles.read(bytes: bytes, definitions: .base).city.neighbours
        #expect(without.all.map(\.name) == city.neighbours.all.map(\.name))
        let left = without.neighbour(marsh.side)
        #expect(left.pays == 40 && left.charges == 60 && left.grudgeYears == 5 && left.start == marsh.start)
        // Saved again without it, it's still there for when the mod is back.
        #expect(without.recorded.map(\.id) == city.neighbours.recorded.map(\.id))
    }

    /// A region's players pick the same four from its rules, and rules from before have every town deal as they all did.
    @Test func aRegionsRulesHaveThem() throws {
        let definitions = try Self.modded(#"<neighbour id="saltmarsh" name="Saltmarsh" mayor="Mayor Heron" pays="44"><greeting>Mind the step.</greeting></neighbour>"#)
        let text = definitions.rules { _ in nil }, folder = URL(fileURLWithPath: "/region")
        let read = try CityDefinitions(rules: text, art: folder)
        #expect(read.neighbours == definitions.neighbours && read.neighbours.last?.greeting == "Mind the step.")
        let before = text.replacingOccurrences(of: "<neighbour [^>]*/>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?s)<neighbour .*?</neighbour>", with: "", options: .regularExpression)
        #expect(!before.contains("<neighbour"))
        #expect(try CityDefinitions(rules: before, art: folder).neighbours == NeighbourSpec.first)
    }

    /// Prices change a city, so two computers have to agree on them, and what a mayor says doesn't.
    @Test func onlyWhatChangesACityCounts() throws {
        let base = CityDefinitions.base.checksum()
        #expect(try Self.modded(#"<neighbour id="copperton" pays="41"/>"#).checksum() != base)
        #expect(try Self.modded(#"<neighbour id="copperton" mayor="Mayor Heron" portrait="a.png"><grudge>No.</grudge></neighbour>"#).checksum() == base)
    }

    @Test(arguments: [
        (#"<neighbour id="saltmarsh"/>"#, "needs a name"), (#"<neighbour id="saltmarsh" name=""/>"#, "characters"),
        (#"<neighbour id="saltmarsh" name="A Town With A Name Too Long For Any Map"/>"#, "32"), (#"<neighbour id="copperton" pays="0"/>"#, "pays"),
        (#"<neighbour id="copperton" charges="1001"/>"#, "charges"), (#"<neighbour id="copperton" grudgeYears="1"/>"#, "grudgeYears"),
        (#"<neighbour id="copperton"/><neighbour id="copperton"/>"#, "twice"), (#"<neighbour id="salt marsh" name="Salt"/>"#, "letters"),
    ])
    func whatsWrongIsRefused(xml: String, reason: String) {
        do {
            _ = try Self.modded(xml)
            Issue.record("\(xml) was taken")
        } catch { #expect("\(error)".contains(reason), "\(error)") }
    }

    @Test func aMayorSpeaksInTheirOwnWords() throws {
        let text = GameText.english
        let plain = try Self.village()
        #expect(text.words(onDealWith: .east, .citySells, power: 50, in: plain, mayor: "Mayor Ann").hasPrefix("Good to see you, Mayor Ann."))
        #expect(text.mayor(of: .east, in: plain) == "Mayor of Copperton")
        let city = try Self.village(Self.modded(#"<neighbour id="copperton" mayor="Vera Heron"><greeting>{name} greets {city}.</greeting><grudge>Not you, {mayor}.</grudge></neighbour>"#))
        #expect(text.mayor(of: .east, in: city) == "Vera Heron\nMayor of Copperton")
        #expect(text.words(onDealWith: .east, .cityBuys, power: 100, in: city, mayor: "Mayor Ann").hasPrefix("Copperton greets Gingerbread Village.\n\n100 power would come to $60 a year."))
        #expect(city.perform(.makeDeal(.east, .cityBuys, power: 100)) == .done && city.perform(.breakDeal(.east)) == .done)
        #expect(text.words(onDealWith: .east, .cityBuys, power: 100, in: city, mayor: "Mayor Ann").hasPrefix("Not you, Mayor Ann.\n\n"))
    }

    /// A save edited by hand is refused whole.
    @Test func aSaveWithTwoTownsOnASideIsRefused() throws {
        let city = CitySimulation(map: RegionLand(seed: 2000).map(of: .northwest), seed: 7, definitions: try Self.modded(Self.marshes))
        func town(_ side: String, _ id: String, _ name: String) -> JSON { .object([("side", .string(side)), ("id", .string(id)), ("name", .string(name))]) }
        for towns in [[town("north", "a", "A"), town("north", "b", "B")], [town("up", "a", "A")], [town("north", "a b", "A")], [town("north", "a", "")]] {
            let snapshot = CitySnapshot(of: city)
            var parts = snapshot.parts
            parts["neighbours"] = .object([("towns", .array(towns))])
            #expect(throws: FormatError.self) { _ = try CitySimulation.open(snapshot.body, parts, fileName: "", definitions: .base) }
        }
    }
}
