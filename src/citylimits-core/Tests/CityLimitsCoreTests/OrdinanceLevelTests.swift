import Foundation
import Testing

@testable import CityLimitsCore

struct OrdinanceLevelTests {
    /// Bike lanes with levels, asked for by any city big enough.
    static let lanes = try! CityDefinitions.base.applying([lanesFile(levels: """
        <levels base="Painted">
          <level id="protected" name="Protected" money="-5"><effects><effect on="traffic" amount="-20"/><effect on="industrialPollution" amount="-5"/></effects></level>
          <level id="signed" name="Signs only" money="0"/>
        </levels>
        """)])
    private static func lanesFile(levels: String) -> SpecFile {
        SpecFile("lanes.xml", """
            <definitions version="1"><ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
              <effects><effect on="traffic" amount="-10"/></effects>\(levels)<petition when="population" above="0" priority="100"/>
            </ordinance></definitions>
            """)
    }

    private func city(_ definitions: CityDefinitions = lanes) -> CitySimulation {
        let size = (width: TileMap.defaultWidth, height: TileMap.defaultHeight)
        return CitySimulation(map: TileMap(width: size.width, height: size.height, terrain: Array(repeating: .grass, count: size.width * size.height)), seed: 1, funds: 1000, definitions: definitions)
    }

    private static func parts(of city: CitySimulation) -> [String: JSON] {
        Dictionary(uniqueKeysWithValues: city.parts().map { ($0.box.name, $0.value) })
    }

    @Test func aLevelsMoneyAndEffectsCountWhileItsOrdinanceIsOn() {
        let city = city()
        func cost() -> Int { city.ordinances.yearlyMoney(population: 10_000).cost }
        // Picked while it's off, it does nothing until it's on.
        #expect(city.perform(.setOrdinanceLevel("bikeLanes", "protected")) == .done)
        #expect(!city.ordinances.isEnacted("bikeLanes") && city.traffic.tripPercent == 100 && cost() == 0)
        #expect(city.perform(.setOrdinance("bikeLanes", enacted: true)) == .done)
        #expect(city.traffic.tripPercent == 80 && city.maps.industryPollutionPercent == 95 && cost() == 50)
        #expect(city.ordinances.level(of: "bikeLanes")?.name == "Protected")

        // What a level leaves out is the ordinance's, not the last level's.
        #expect(city.perform(.setOrdinanceLevel("bikeLanes", "signed")) == .done)
        #expect(city.traffic.tripPercent == 90 && city.maps.industryPollutionPercent == 100 && cost() == 0)
        #expect(city.perform(.setOrdinanceLevel("bikeLanes", "base")) == .done)
        #expect(city.traffic.tripPercent == 90 && cost() == 20 && city.ordinances.level(of: "bikeLanes") == nil)

        for same in ["base", "gold"] { #expect(city.perform(.setOrdinanceLevel("bikeLanes", same)) == .refused(.ordinanceUnchanged)) }
        // Repealed and enacted again, it's at the level it was.
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        city.perform(.setOrdinance("bikeLanes", enacted: false))
        #expect(city.traffic.tripPercent == 100 && cost() == 0)
        city.perform(.setOrdinance("bikeLanes", enacted: true))
        #expect(city.traffic.tripPercent == 80 && cost() == 50)
    }

    @Test func theChoicesShowEachLevelsNumbersWhicheverIsPicked() {
        let city = city()
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        #expect(city.ordinances.choices(for: "bikeLanes") == [
            OrdinanceChoice(id: "base", name: "Painted", money: -2, effects: [.traffic: -10], isPicked: false),
            OrdinanceChoice(id: "protected", name: "Protected", money: -5, effects: [.traffic: -20, .industrialPollution: -5], isPicked: true),
            OrdinanceChoice(id: "signed", name: "Signs only", money: 0, effects: [.traffic: -10], isPicked: false),
        ])
        #expect(city.ordinances.choices(for: "salesTax").isEmpty && city.ordinances.choices(for: "free-cake").isEmpty)
    }

    @Test func aLevelIsNewsOnlyWhileItsOrdinanceIsOn() {
        let city = city()
        var news: [OrdinanceNewsKind] = []
        city.onEvent = { if case .ordinance(let item) = $0 { news.append(item.kind) } }
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        #expect(news.isEmpty)
        city.perform(.setOrdinance("bikeLanes", enacted: true))
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        city.perform(.setOrdinanceLevel("bikeLanes", "base"))
        #expect(news == [.enacted, .moved(to: "Painted")])
    }

    /// Each of the game's levels costs more than the last and does more of what it's for, and a city
    /// that has never picked one plays as it did before there were any.
    @Test func theGamesLevelsGoUp() throws {
        let city = city(.base)
        for (id, effect) in [("neighbourhoodWatch", OrdinanceEffect.crime), ("pollutionControls", .industrialPollution)] {
            let choices = city.ordinances.choices(for: id)
            #expect(choices.count == 3 && choices[0].isPicked)
            for (lower, higher) in zip(choices, choices.dropFirst()) {
                #expect(higher.money < lower.money && higher.effects[effect, default: 0] < lower.effects[effect, default: 0])
            }
        }
        #expect(city.ordinances.choices(for: "neighbourhoodWatch")[0].money == -5 && city.ordinances.choices(for: "pollutionControls")[0].money == -6)
    }

    @Test func aPetitionIsForTheLevelItWouldBeEnactedAt() throws {
        let city = city()
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        let wanted = try #require(city.ordinances.mostWanted(population: 5000, standing: { _ in 5000 }))
        #expect(wanted.id == "bikeLanes" && wanted.money == -5 && wanted.amount(of: .traffic) == -20)
    }

    @Test func aLevelIsSavedAndChangesTheChecksumOnlyWhilePicked() throws {
        let city = city()
        let before = city.checksum()
        #expect(Self.parts(of: city)["budget"]?.field("ordinanceLevels") == .array([]))
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        let picked = city.checksum()
        // Off, it's kept for when it's on.
        let back = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: Self.lanes)
        #expect(back.notes.isEmpty && back.city.checksum() == picked && picked != before)
        #expect(back.city.ordinances.level(of: "bikeLanes")?.id == "protected")
        back.city.perform(.setOrdinance("bikeLanes", enacted: true))
        let on = try CityFiles.read(bytes: CityFiles.bytes(back.city), definitions: Self.lanes).city
        #expect(on.traffic.tripPercent == 80 && on.ordinances.yearlyMoney(population: 1000).cost == 5)
        city.perform(.setOrdinanceLevel("bikeLanes", "base"))
        #expect(city.checksum() == before)
    }

    @Test func aLevelWhoseModIsGoneIsKeptAndComesBack() throws {
        let city = city()
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        city.perform(.setOrdinance("bikeLanes", enacted: true))

        // The ordinance without its levels, then without the ordinance too.
        let plain = try CityDefinitions.base.applying([Self.lanesFile(levels: "")])
        let first = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: plain)
        #expect(first.city.traffic.tripPercent == 90 && first.city.ordinances.level(of: "bikeLanes") == nil)
        #expect(first.notes.contains { $0.contains("bikeLanes were at levels") })
        let without = try CityFiles.read(bytes: CityFiles.bytes(first.city))
        #expect(without.city.traffic.tripPercent == 100 && !without.notes.contains { $0.contains("were at levels") })

        let back = try CityFiles.read(bytes: CityFiles.bytes(without.city), definitions: Self.lanes).city
        #expect(back.traffic.tripPercent == 80 && back.ordinances.level(of: "bikeLanes")?.id == "protected")
        // Picking the first level lets go of one that's gone.
        #expect(first.city.perform(.setOrdinanceLevel("bikeLanes", "base")) == .done && first.city.ordinances.pickedLevels.isEmpty)
    }

    @Test(arguments: [
        ([("no way", "high")], "budget.ordinanceLevels[0].ordinance: 'no way' can't name an ordinance, or is there twice."),
        ([("a", "high"), ("a", "low")], "budget.ordinanceLevels[1].ordinance: 'a' can't name an ordinance, or is there twice."),
        ([("a", "base")], "budget.ordinanceLevels[0].level: 'base' can't name a level after the first."),
        ([("a", "")], "budget.ordinanceLevels[0].level: '' can't name a level after the first."),
        ((0...256).map { ("a\($0)", "high") }, "budget.ordinanceLevels: lists 257 ordinances; the most is 256."),
    ])
    func badLevelsInASaveAreRefused(levels: [(String, String)], message: String) throws {
        let city = city()
        var parts = Self.parts(of: city)
        parts["budget"] = parts["budget"]?.with("ordinanceLevels", .array(levels.map { .object([("ordinance", .string($0.0)), ("level", .string($0.1))]) }))
        #expect(throws: FormatError(message)) {
            try CitySimulation.open(CityBody(of: city), parts, fileName: "", definitions: Self.lanes)
        }
    }

    @Test func aCityWithLevelsReplaysFromItsLog() throws {
        let city = city()
        var log = CommandLog(of: city)
        city.onCommand = { log.record($0, at: city.tickCount) }
        city.perform(.setOrdinanceLevel("bikeLanes", "protected"))
        city.run(steps: 100)
        city.perform(.setOrdinance("bikeLanes", enacted: true))
        city.run(steps: 1000)
        log.recordChecksum(of: city)
        let again = self.city()
        try CommandLog(text: log.text()).replay(on: again)
        #expect(again.checksum() == city.checksum() && again.traffic.tripPercent == 80)
    }
}
