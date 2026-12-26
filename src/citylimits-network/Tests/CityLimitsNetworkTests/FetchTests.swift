import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

/// Getting a region's rules and art, and keeping the art.
final class FetchTests {
    private static let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding/examples").standardized
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-art-\(UUID().uuidString)")
    private let rules = RegionRules(of: SpecFolders.loadMods(example, onto: .base).definitions) { _ in }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private var cache: ArtCache { ArtCache(folder: folder, maxBytes: ArtCache.maxFetchedBytes) }

    // An icon no other number has, of so many bytes.
    private func icon(_ number: UInt8, bytes: Int = 4000) throws -> (name: String, data: Data) {
        var data = try #require(rules.art.values.first { $0.count < bytes })
        data.append(Data(count: bytes - data.count - 1) + [number])
        return (RegionRules.name(of: data), data)
    }

    private func start(_ text: String, _ art: ArtCache? = nil) throws -> (RulesFetch, asks: [String]) {
        var fetch = try RulesFetch(size: text.utf8.count, art: art ?? cache)
        #expect(fetch.definitions == nil && fetch.share == 0)
        let half = text.utf8.count / 2
        #expect(try fetch.add(Data(text.utf8.prefix(half))).isEmpty)
        let asks = try fetch.add(Data(text.utf8.dropFirst(half)))
        return (fetch, asks)
    }

    @Test func theRulesComeThenTheArtThatIsntHere() throws {
        var (first, asks) = try start(rules.text)
        #expect(Set(asks) == Set(rules.art.keys) && first.definitions == nil)
        for (index, name) in asks.enumerated() {
            let data = try #require(rules.art[name])
            try first.begin(name, size: data.count)
            #expect(try first.add(data.prefix(10)).isEmpty && first.definitions == nil)
            #expect(first.share > Double(index) / Double(asks.count) && first.share < Double(index + 1) / Double(asks.count))
            // Cut off here, the next time goes on from the files that came whole.
            #expect(try start(rules.text).asks == Array(asks[index...]))
            #expect(try first.add(data.dropFirst(10)).isEmpty)
        }
        let definitions = try #require(first.definitions)
        #expect(try first.share == 1 && definitions == CityDefinitions(rules: rules.text, art: folder))
        for art in definitions.art { #expect(FileManager.default.fileExists(atPath: art.path)) }

        // The next time nothing more is asked for, unless something has happened to a file.
        #expect(try start(rules.text).0.definitions == definitions)
        try Data("broken".utf8).write(to: folder.appendingPathComponent(asks[1]))
        #expect(try start(rules.text).asks == [asks[1]])
        #expect(try start(CityDefinitions.base.rules { _ in nil }).0.definitions == .base)
    }

    @Test func artThatIsntWhatItShouldBeIsDoneWithout() throws {
        var (fetch, asks) = try start(rules.text)
        #expect(try fetch.goWithout(asks[0]).isEmpty)
        // Good art, under another's name.
        let other = try icon(1)
        for name in asks.dropFirst() {
            try fetch.begin(name, size: other.data.count)
            _ = try fetch.add(other.data)
        }
        #expect(fetch.definitions?.zoneTypes["hotel"] != nil)
        #expect(asks.allSatisfy { cache.read($0) == nil })
        #expect((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] == [])
    }

    @Test func onlySoMuchIsAskedForAtOnce() throws {
        var definitions = CityDefinitions.base
        for number in 0..<20 {
            var type = definitions.zone(.commercial)
            (type.id, type.name, type.icon) = ("type-\(number + 10)", "Type", folder.appendingPathComponent(try icon(UInt8(number)).name).path)
            try definitions.addZoneType(type)
        }
        var (fetch, asks) = try start(definitions.rules { URL(fileURLWithPath: $0).lastPathComponent })
        #expect(asks.count == RulesFetch.asksAtOnce)
        var next = 0
        while next < asks.count {
            let more = try fetch.goWithout(asks[next])
            #expect(more.count <= 1)
            (asks, next) = (asks + more, next + 1)
        }
        #expect(Set(asks).count == 20 && fetch.definitions != nil)
    }

    @Test func aHostWhoSendsWhatItShouldntIsStopped() throws {
        for size in [0, SpecFormat.maxFileBytes + 1] { #expect(throws: FormatError.self) { try RulesFetch(size: size, art: cache) } }
        for bad in ["not rules", #"<rules version="1" requires="magic"><definitions/></rules>"#, #"<rules version="1"><definitions><zoneType id="h" on="commercial" name="H"><art icon="../x.png"/></zoneType></definitions></rules>"#] {
            #expect(throws: FormatError.self) { try start(bad) }
        }
        var binary = try RulesFetch(size: 2, art: cache)
        #expect(throws: FormatError.self) { try binary.add(Data([0xFF, 0xFE])) }
        var long = try RulesFetch(size: 2, art: cache)
        #expect(throws: FormatError.self) { try long.add(Data(count: 3)) }

        let (fetch, asks) = try start(rules.text)
        var copy = fetch
        #expect(throws: FormatError.self) { try copy.begin(asks[1], size: 5) }
        #expect(throws: FormatError.self) { try copy.begin(asks[0], size: RegionRules.maxArtFileBytes + 1) }
        #expect(throws: FormatError.self) { try copy.begin(asks[0], size: 0) }
        #expect(throws: FormatError.self) { try copy.goWithout(asks[1]) }
        #expect(throws: FormatError.self) { try copy.add(Data([1])) }
        try copy.begin(asks[0], size: 5)
        #expect(throws: FormatError.self) { try copy.begin(asks[0], size: 5) }
        #expect(throws: FormatError.self) { try copy.goWithout(asks[0]) }
        #expect(throws: FormatError.self) { try copy.add(Data(count: 6)) }
    }

    @Test func theCacheMakesRoomByWhatWentUnusedLongest() throws {
        let cache = ArtCache(folder: folder, maxBytes: 12_000)
        let icons = try (1...4).map { try icon(UInt8($0)) }
        for (index, icon) in icons.prefix(3).enumerated() {
            #expect(cache.keep(icon.data, as: icon.name))
            let file = folder.appendingPathComponent(icon.name).path
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: Double(index - 10) * 100)], ofItemAtPath: file)
        }
        try Data(count: 50_000).write(to: folder.appendingPathComponent("mine.txt"))
        #expect(cache.read(icons[0].name) == icons[0].data)
        #expect(cache.keep(icons[3].data, as: icons[3].name))
        #expect(icons.map { cache.read($0.name) != nil } == [true, false, true, true])
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("mine.txt").path))

        // Nothing goes in under a name that isn't its own, or that leads elsewhere, or isn't an image.
        let text = Data("hello".utf8)
        for (data, name) in [(icons[1].data, icons[2].name), (icons[1].data, "../x.png"), (text, RegionRules.name(of: text))] { #expect(!cache.keep(data, as: name)) }
        // A folder that can't be made only means nothing is kept.
        #expect(!ArtCache(folder: folder.appendingPathComponent("mine.txt")).keep(icons[1].data, as: icons[1].name))
    }
}
