import Foundation
import Testing

@testable import CityLimitsCore

struct RulesFileTests {
    static let art = String(repeating: "0a", count: 32) + ".png"
    private static let folder = URL(fileURLWithPath: "/somewhere/art")

    /// Definitions with something of each kind that isn't the base game's, and zone types.
    static func changed() throws -> CityDefinitions {
        let file = SpecFile("all.xml", """
            <definitions version="1">
              <zone id="residential" name="Homes &amp; &quot;more&quot;" price="1" populations="1 2 3 4" houses="0" trips="industrial"/>
              <plant id="coal" name="Old coal" price="2" capacity="3"><description>Smoke &amp; mirrors</description></plant>
              <service id="police" name="Sheriff" price="4" upkeep="5" strength="6" reach="7"><readings><reading label="Hats" value="Ten &lt;gallons&gt;"/><reading label="Crime" of="crime"/></readings></service>
              <facility id="stadium" name="Arena" price="8" demandCap="9" pollution="10"><influences/><description>Loud</description></facility>
              <facility id="seaport" name="Docks"><influences><influence effect="crime" strength="-11" reach="1"/><influence effect="landValue" strength="12" reach="0"/></influences></facility>
              <publicService id="education" name="Schools &amp; more" expectedFrom="33"/><publicService id="health" name="Health"/>
              <building id="school" on="hospital" name="School" money="-34"><provides service="education" strength="35" reach="6"/><art drawings="f.png"/></building>
              <infrastructure id="road" price="13" carriesPower="false"><description>Bumpy</description></infrastructure>
              <infrastructure id="rail" price="14" carriesPower="true"/>
              <infrastructure id="bridge" price="15"/><infrastructure id="tunnel" price="16"/><infrastructure id="powerLine" price="17"/>
              <infrastructure id="underwaterPowerLine" price="18"/><infrastructure id="park" price="19"/><infrastructure id="bulldozer" price="20"/>
              <infrastructure id="clearing" price="21"/>
              <ordinance id="salesTax" name="VAT" money="-22"><effects><effect on="crime" amount="-23"/><effect on="traffic" amount="24"/></effects><petition when="residentialDemand" below="-27" priority="28">Residents &amp; {city} 100% Fed Up</petition><description>Taxes &lt;everything&gt;</description></ordinance>
              <ordinance id="parkingFines"><effects/><petition when="never"/><levels base="Paper &amp; pen"><level id="towed" name="&lt;Towed&gt;" money="-31"><effects><effect on="crime" amount="32"/></effects></level><level id="same" name="Same"/><level id="none" name="None"><effects/></level></levels></ordinance>
              <economy startingFunds="25" taxRate="6"/>
              <zoneType id="hotel" on="commercial" name="Hôtel" price="26" populations="5 4 3 2 1" trips="commercial residential">
                <art drawings="a.png" icon="b.png" selectedIcon="c.png"/>
                <readings><reading label="Rooms" levels="1 2 3 4 5"/></readings>
              </zoneType>
              <advisor id="moss" name="Moss &amp; Co" role="Gardener" portrait="d.png"><introduction>I'm {name}</introduction><asides><aside id="snail">Slow &amp; steady</aside></asides></advisor>
              <advisor id="finance" portrait="e.png"/>
              <topic id="weeds" advisor="moss" when="crime" above="29" people="30"><headline>Weeds &lt;Up&gt;</headline><advice>{figure} of them</advice></topic>
              <zoneType id="cabin" on="residential" name="Cabins" houses="3"/>
            </definitions>
            """)
        var definitions = try CityDefinitions.base.applying([file], folder: URL(fileURLWithPath: "/mods/all"))
        definitions.mods = [AppliedMod(id: "all", name: "All <of it>", version: nil, author: "Ann", added: ModAdditions(zoneTypes: ["hotel", "cabin"], ordinances: ["curfew"])), AppliedMod(id: "more", name: "More", version: "2", author: nil)]
        return definitions
    }

    @Test func rulesReadBackTheSameWithTheArtByItsHash() throws {
        for definitions in [CityDefinitions.base, try Self.changed()] {
            var asked = Set<String>()
            let text = definitions.rules { path in
                asked.insert(path)
                return Self.art
            }
            var expected = definitions
            if var hotel = definitions.zoneTypes["hotel"] {
                #expect(asked == ["/mods/all/a.png", "/mods/all/b.png", "/mods/all/c.png", "/mods/all/d.png", "/mods/all/e.png", "/mods/all/f.png"])
                (hotel.drawings, hotel.icon, hotel.selectedIcon) = ("/somewhere/art/\(Self.art)", "/somewhere/art/\(Self.art)", "/somewhere/art/\(Self.art)")
                try expected.setZoneType(hotel)
                for index in expected.buildings.indices where expected.buildings[index].drawing != nil { expected.buildings[index].drawing = hotel.icon }
                for index in expected.advisors.indices where expected.advisors[index].portrait != nil { expected.advisors[index].portrait = hotel.icon }
            }
            let read = try CityDefinitions(rules: text, art: Self.folder)
            #expect(read == expected && read.checksum() == definitions.checksum())
            #expect(read.rules { URL(fileURLWithPath: $0).lastPathComponent } == text)
        }
    }

    @Test func aScriptIsNamedByItsHashAndReadByWhoeverAsks() throws {
        var definitions = CityDefinitions.base
        definitions.mods = [AppliedMod(id: "aid", name: "Aid", script: "memory = 1"), AppliedMod(id: "plain", name: "Plain")]
        let name = String(repeating: "a", count: 64) + ".lua"
        let text = definitions.rules(art: { _ in nil }) { $0 == "memory = 1" ? name : nil }
        #expect(try CityDefinitions(rules: text, art: Self.folder) { $0 == name ? "memory = 1" : nil } == definitions)
        // A player's copy has none, and runs on the same numbers.
        let players = try CityDefinitions(rules: text, art: Self.folder)
        #expect(players.mods.allSatisfy { $0.script == nil } && players.checksum() == definitions.checksum())
        #expect(throws: FormatError.self) { try CityDefinitions(rules: text.replacing(name, with: "../identity.json"), art: Self.folder) }
    }

    @Test func artThatsLeftOutTakesItsHighlightedIconWithIt() throws {
        let read = try CityDefinitions(rules: Self.changed().rules { $0.hasSuffix("b.png") ? nil : Self.art }, art: Self.folder)
        let hotel = try #require(read.zoneTypes["hotel"])
        #expect(hotel.drawings != nil && hotel.icon == nil && hotel.selectedIcon == nil)
        #expect(try CityDefinitions(rules: Self.changed().rules { _ in nil }, art: Self.folder).art.isEmpty)
    }

    @Test(arguments: [
        ("", "not valid XML"), (#"<definitions version="1"/>"#, "needs to be a <rules> file"), (#"<rules version="2"/>"#, "version 2"),
        (#"<rules version="1"/>"#, "no <definitions>"), (#"<rules version="1" requires="magic"><definitions/></rules>"#, "magic"),
        (#"<rules version="1"><mod id="../x" name="X"/><definitions/></rules>"#, "id: '../x'"),
        (#"<rules version="1"><mod id="x"/><definitions/></rules>"#, "name: is required"),
        (#"<rules version="1"><definitions><zone id="commercial" price="-1"/></definitions></rules>"#, "price"),
        (#"<rules version="1"><definitions><zoneType id="h" on="commercial" name="H"><art drawings="hotel.png"/></zoneType></definitions></rules>"#, "by its hash"),
        (#"<rules version="1"><definitions><advisor id="finance" portrait="finance.png"/></definitions></rules>"#, "by its hash"),
        (#"<rules version="1"><definitions><zoneType id="h" on="commercial" name="H"><art drawings="more/\#(art)"/></zoneType></definitions></rules>"#, "by its hash"),
        ("<rules version=\"1\">" + String(repeating: "<mod id=\"x\" name=\"X\"/>", count: 65) + "<definitions/></rules>", "65 mods"),
        (String(repeating: " ", count: SpecFormat.maxFileBytes + 1), "bytes"),
    ])
    func badRulesAreRefusedSayingWhy(text: String, reason: String) {
        do {
            _ = try CityDefinitions(rules: text, art: Self.folder)
            Issue.record("They were read.")
        } catch {
            #expect(error.message.contains(reason), "\(error.message)")
        }
    }

    @Test(arguments: [(art, true), (art.uppercased(), false), ("0a.png", false), ("/" + art, false), (art + ".png", false), ("", false), (String(repeating: "0g", count: 32) + ".png", false)])
    func artGoesByItsHash(name: String, valid: Bool) { #expect(RulesFile.isArtName(name) == valid) }

    @Test func aModMayNameItsAuthor() throws {
        func read(_ author: String) throws(FormatError) -> String? {
            try ModManifest.read(xml: "<mod version=\"1\" id=\"a\" name=\"A\"\(author)/>", folder: "a").author
        }
        #expect(try read("") == nil)
        #expect(try read(#" author=" Ann B. ""#) == "Ann B.")
        #expect(throws: FormatError("line 1, <mod> author: needs 1 to 80 characters, not 0.")) { try read(#" author=" ""#) }
        #expect(throws: FormatError.self) { try read(" author=\"\(String(repeating: "a", count: 81))\"") }
    }
}
