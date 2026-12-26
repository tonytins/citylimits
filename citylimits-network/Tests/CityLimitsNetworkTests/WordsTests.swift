import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

struct WordsTests {
    private static let art = String(repeating: "0a", count: 32) + ".png"

    @Test func everyLineReadsBackAsItself() throws {
        let player: [PlayerLine] = [
            .join(version: "0.7.1", isAgent: false, code: nil, name: "Ann of Porto"), .join(version: "0.7.1", isAgent: true, code: "cd", name: "\u{301}x"),
            .fetch(Self.art), .found(1, .southeast, name: "Port  Town"), .open(2, city: "port-town"), .command(3, .setTaxRate(9)), .command(4, .rename("A b")), .say(5, "Hi  there"), .look(6), .press(7, mod: "film-office", button: "throwOut"), .close, .bye,
        ]
        for line in player { #expect(try PlayerLine(line: line.line) == line) }
        let refusals: [Refusal] = [
            .version("0.7.1"), .hybrid, .invite, .role, .agents, .name, .busy, .denied, .removed, .replaced, .silent, .garbled, .closing,
        ]
        let host: [HostLine] = [
            .wait, .rules(5), .art(Self.art, 6), .noArt(Self.art), .land(seed: -5, bytes: 9, name: "The  Valley"), .sight(.southeast, people: 12_345, mayor: .init(name: "Ann Lee", isHere: true), changed: nil), .sight(.southwest, people: 1, mayor: .init(name: "Bob", isHere: false), changed: 12), .sight(.middle, people: 0, mayor: nil, changed: 0), .tiles(Data([0, 5, 1])), .picture(Data([3, 4])), .settled(.northwest, name: "Port  Town"), .welcome(.spectator, city: nil), .welcome(.mayor, city: "port-town"), .founded(city: "port-town"), .city("port-town", step: 5, save: 6, log: 7), .data(Data([0, 255])),
            .took(1), .refused(2, reason: "noFunds"), .at(3, .declineOffer), .check(4, 5), .run(6), .speed(.superFast), .said(by: "Ann of  Porto", .mayor, "hi 3 you"),
            .said(by: "\u{301}é", .agent, "\u{301}"), .watching("Bo  B", .spectator), .watching("Bot", .agent), .announced("Back soon"), .elected("Ann Lee", city: "Port Town"), .cheated(.northwest, .setFunds(5)), .scriptCheated(.southeast, mod: "relief-fund", .setFunds(5)),
            .headline(.northwest, mod: "film-office", "Cameras  Roll"), .window(.northwest, mod: "film-office", nil),
            .window(.northwest, mod: "film-office", ModSheet(title: "Film \"Office\"", text: "Two\nlines.", figures: [.init("Fees", "$5")], buttons: [.init("no", "No", isEnabled: false)])),
        ] + refusals.map(HostLine.no)
        for line in host { #expect(try HostLine(line: line.line) == line) }
        // A full data line still fits in a sealed one.
        #expect(HostLine.data(Data(count: HostLine.dataBytes)).line.utf8.count <= SealedLines.maxBytes)
        // And so does the biggest window a script can show.
        #expect(ModSheet.maxBytes + 100 <= SealedLines.maxBytes)
        // A later version may have another reason to say no.
        #expect(try HostLine(line: "no plumbing at all") == .no(.other("plumbing at all")))
    }

    @Test(arguments: [
        "", " ", "dance", "join", "join 1", "join 1 - Ann", "join 1 robot - Ann", "fetch", "fetch ../x.png", "fetch hotel.png", "found x northwest A", "found 1 up A", "found 1 2000 A", "found -1 northwest A", "open x port-town", "do 1", "do 1 cheat", "do 99999999999 tax 9", "bye now", "say hello", "look", "look 1 2", "close 1", "press 1", "press 1 aid", "press 1 Aid yes", "press 1 aid yes no",
    ])
    func aPlayersBadLineIsRefused(line: String) {
        #expect(throws: FormatError.self) { try PlayerLine(line: line) }
    }

    @Test(arguments: [
        "", "dance", "rules", "rules -1", "art hotel.png 5", "art \(art)", "noart ../x", "land", "land 99999999999", "land 5", "land 5 Valley", "land 5 9", "land 5 9  ", "sight northwest", "sight up 5 whole none", "sight northwest -1 whole here Ann", "sight northwest 5 here Ann", "sight northwest 5 whole Ann", "sight northwest 5 whole here", "sight northwest 5 0 none Ann", "sight northwest 5 -1 none", "sight northwest 5 12001 none", "tiles !", "picture !", "settled up A", "settled northwest", "welcome", "welcome -", "welcome mayor", "welcome mayor Port Town", "founded ../x", "city port-town 1 2", "city port-town 1 2 -3", "city ../x 1 2 3", "data !", "took", "at 1 cheat", "at x tax 9",
        "check 1 12", "check 1 +123456789abcdef", "run -1", "speed warp", "said 3 Ann hi", "said mayor 3 Ann", "said mayor 3 Ann ", "said mayor 9 Ann hi", "said mayor 2 Ann hi", "said mayor 0  hi", "watching Ann", "watching mayor Ann", "watching agent", "announced ", "elected 3 Ann ", "cheated northwest", "cheated northwest tax 9", "scriptcheated northwest funds 5", "scriptcheated northwest aid tax 9", "scriptcheated northwest Aid funds 5", "cheated up funds 5", "headline northwest aid", "headline northwest Aid Hi", "headline northwest aid Hi ", "window northwest aid", "window northwest aid {}", "window up aid none", "window northwest aid {\"title\":\"\",\"text\":\"\",\"figures\":[],\"buttons\":[]}",
    ])
    func aHostsBadLineIsRefused(line: String) {
        #expect(throws: FormatError.self) { try HostLine(line: line) }
    }
}

struct CitySightTests {
    @Test func aPictureTellsWhatStandsOnEveryTileAndNoMore() throws {
        let map = TileMap(width: TileMap.defaultWidth, height: TileMap.defaultHeight, terrain: (0..<CityPicture.bytes).map { TileKind.allCases[$0 % 4] })
        for use in TileUse.allCases where use != .none { map.setState(use.rawValue, 1, TileState(.trees, use)) }
        var picture = CityPicture()
        for part in CityPicture(of: map).parts {
            #expect(HostLine.picture(part).line.utf8.count <= SealedLines.maxBytes && !picture.isWhole)
            try picture.add(part)
        }
        #expect(picture.isWhole && picture == CityPicture(of: map))
        for x in 0..<TileMap.defaultWidth {
            for y in 0..<TileMap.defaultHeight { #expect(picture[x, y].use == map[x, y].use && (map[x, y].use != .none || picture[x, y].kind == map[x, y].kind)) }
        }
        #expect(throws: FormatError.self) { try picture.add([0]) }
        var bad = CityPicture()
        #expect(throws: FormatError.self) { try bad.add([UInt8(TileKind.allCases.count + TileUse.allCases.count - 1)]) }
    }
}
