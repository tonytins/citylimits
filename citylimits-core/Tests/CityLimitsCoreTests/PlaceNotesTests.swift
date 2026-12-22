import CityLimitsText
import Foundation
import Testing

@testable import CityLimitsCore

struct PlaceNotesTests {
    private static func applying(_ entries: String) throws(FormatError) -> CityDefinitions {
        try CityDefinitions.base.applying([SpecFile("a.xml", "<definitions version=\"1\">\n\(entries)\n</definitions>")])
    }

    private func city(_ definitions: CityDefinitions) -> CitySimulation {
        CitySimulation(map: TileMap(width: 30, height: 30, terrain: Array(repeating: .grass, count: 900)), seed: 1, funds: 100_000, definitions: definitions)
    }

    // The base game has none, and a mod's are heard at every kind of place, and only there.
    @Test func everyKindOfPlaceCanSayMore() throws {
        #expect(try Self.applying("") == .base)
        for (element, use, kind) in [
            (#"zone id="industrial""#, TileUse.industrial, TileKind.grass), (#"plant id="nuclear""#, .nuclearPowerPlant, .grass), (#"service id="fire""#, .fireStation, .grass),
            (#"facility id="seaport""#, .seaport, .grass), (#"infrastructure id="road""#, .road, .grass), (#"infrastructure id="bridge""#, .road, .water),
            (#"infrastructure id="rail""#, .rail, .grass), (#"infrastructure id="rail""#, .railAcrossRoad, .grass), (#"infrastructure id="tunnel""#, .rail, .water),
            (#"infrastructure id="road""#, .roadAcrossPowerLine, .grass), (#"infrastructure id="powerLine""#, .powerLine, .grass),
            (#"infrastructure id="underwaterPowerLine""#, .powerLine, .water), (#"infrastructure id="park""#, .park, .grass),
        ] {
            let name = element.prefix { $0 != " " }
            let changed = try Self.applying("<\(element)><description>Heard</description></\(name)>")
            #expect(changed.checksum() == CityDefinitions.base.checksum())
            #expect(try CityDefinitions.base.applying(changed.specFiles()) == changed)
            let city = city(changed)
            for (x, tile) in [(5, use), (15, .policeStation)] {
                for part in 0..<Footprint.parts(tile.footprint) {
                    let (dx, dy) = Footprint.offsetFromCenter(part: part, size: tile.footprint)
                    city.map.setState(x + dx, 5 + dy, TileState(kind, tile, zonePart: part))
                }
            }
            #expect(CityQuery(city, 5, 5)?.description == "Heard", "\(element)")
            #expect(CityQuery(city, 15, 5)?.description == nil)
        }
    }

    @Test func readingsTellWordsLevelsAndTheCitysNumbers() throws {
        let definitions = try Self.applying("""
            <zone id="commercial"><description>Shops</description></zone>
            <zoneType id="hotel" on="commercial" name="Hotel"><readings>
              <reading label="Rooms" levels="10 20 3000 40 50"/><reading label="Breakfast" value="Until  ten"/>
              <reading label="Tax" of="taxRate"/><reading label="Brownout" of="brownout"/>
            </readings></zoneType>
            """)
        let city = city(definitions)
        #expect(city.builder.apply(BuildStroke(.zoneCommercial, 10, 10, zoneType: "hotel")).changed)
        func rows() throws -> [[String]] {
            GameText.english.words(for: try #require(CityQuery(city, 9, 9)), in: city).rows.suffix(4).map { [$0.label, $0.value] }
        }
        #expect(try rows().suffix(3) == [["Breakfast", "Until ten"], ["Tax", "7%"], ["Brownout", "No"]])
        #expect(try rows().first != ["Rooms", "10"])
        // What's said of commercial zones isn't said of hotels.
        #expect(CityQuery(city, 10, 10)?.description == nil)
        var center = city.map[10, 10]
        center = TileState(center.kind, center.use, development: 3, zonePart: center.zonePart, powered: center.powered, zoneType: center.zoneType)
        city.map.setState(10, 10, center)
        #expect(try rows().first == ["Rooms", "3,000"])
    }

    @Test func laterReadingsReplaceEarlierOnesAndNoneClearThem() throws {
        let first = SpecFile("a.xml", #"<definitions version="1"><infrastructure id="road"><description>Old</description><readings><reading label="A" value="1"/></readings></infrastructure></definitions>"#)
        let second = SpecFile("b.xml", #"<definitions version="1"><infrastructure id="road"><readings><reading label="B" of="traffic"/></readings></infrastructure></definitions>"#)
        let cleared = SpecFile("c.xml", #"<definitions version="1"><infrastructure id="road"><readings/></infrastructure></definitions>"#)
        #expect(try CityDefinitions.base.applying([first, second]).infrastructure.notes["road"] == PlaceNotes(description: "Old", readings: [.init(label: "B", source: .city(.traffic))]))
        #expect(try CityDefinitions.base.applying([first, cleared]).infrastructure.notes["road"] == PlaceNotes(description: "Old"))
        #expect(try CityDefinitions.base.applying([second, cleared]) == .base)
    }

    @Test(arguments: [
        (#"<plant id="coal"><description/></plant>"#, "line 2, <description>: needs 1 to 120 characters, not 0."),
        (#"<plant id="coal"><readings><reading value="1"/></readings></plant>"#, "line 2, <reading> label: is required."),
        (#"<plant id="coal"><readings><reading label="A label that is too long" value="1"/></readings></plant>"#, "line 2, <reading> label: needs 1 to 20 characters, not 24."),
        (#"<plant id="coal"><readings><reading label="A"/></readings></plant>"#, "line 2, <reading>: needs one of value, levels, or of."),
        (#"<plant id="coal"><readings><reading label="A" value="1" of="crime"/></readings></plant>"#, "line 2, <reading>: needs one of value, levels, or of."),
        (#"<plant id="coal"><readings><reading label="A" levels="1 2 3 4"/></readings></plant>"#, "line 2, <reading> levels: only a zone has levels."),
        (#"<zone id="commercial"><readings><reading label="A" levels="1 2 3 4"/></readings></zone>"#, "line 2, <reading> levels: needs 5 numbers, one for each level, not 4."),
        (#"<plant id="coal"><readings><reading label="A" value="1"/><reading label="A" value="2"/></readings></plant>"#, "line 2, <reading> label: 'A' is given twice."),
        ("<plant id=\"coal\"><readings>" + String(repeating: #"<reading label="A" value="1"/>"#, count: 5) + "</readings></plant>", "line 2, <plant>: has 5 readings; the most is 4."),
        (#"<infrastructure id="bulldozer"><description>Vroom</description></infrastructure>"#, "line 2, <infrastructure>: bulldozer isn't a place in the city, so it takes no description or readings."),
        (#"<infrastructure id="road"/>"#, "line 2, <infrastructure>: needs a price, carriesPower, a description, or readings."),
    ])
    func aMistakeIsRefusedSayingWhere(entries: String, message: String) {
        #expect(throws: FormatError("a.xml: \(message)")) { try Self.applying(entries) }
    }

    @Test func theExampleModsHotelsSayMore() throws {
        let hotel = try #require(ZoneTypeTests.examples().zoneTypes["hotel"])
        #expect(hotel.notes.description != nil && hotel.notes.readings.map(\.label) == ["Rooms", "Breakfast", "Shop demand"])
    }
}
