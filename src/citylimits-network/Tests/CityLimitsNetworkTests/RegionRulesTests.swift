@testable import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

struct RegionRulesTests {
    private static let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding/examples").standardized

    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-rules-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    @Test func aRegionKeepsItsRulesAndTheirArt() throws {
        try withFolder { folder in
            #expect(try RegionRules.kept(in: folder) == nil)
            let installed = SpecFolders.loadMods(Self.example, onto: .base).definitions
            let rules = RegionRules(of: installed) { Issue.record("\($0)") }
            #expect(rules.art.count == 7)
            try rules.keep(in: folder)
            let kept = try #require(try RegionRules.kept(in: folder)).definitions
            #expect(try kept.checksum() == installed.checksum() && kept == rules.definitions(in: folder))
            #expect(kept.mods.map(\.name) == ["Bylaws", "Education", "Parks Advisor", "Relief Fund", "Tourism"] && kept.mods.allSatisfy { $0.author == "Tony Bark" })
            // Words from a mod's table come along, for players without the mod.
            #expect(kept.ordinance("bikeLanes")?.description == "A lane of their own on every road")
            #expect(kept.ordinance("bikeLanes")?.levels?.others.map(\.id) == ["kerbs", "wholeStreets"] && kept.ordinance("neighbourhoodWatch")?.levels != nil)
            let (old, new) = (try #require(installed.zoneTypes["hotel"]), try #require(kept.zoneTypes["hotel"]))
            for (from, to) in zip(old.artFiles, new.artFiles) { #expect(FileManager.default.contentsEqual(atPath: from, andPath: to)) }
            let portrait = try #require(kept.advisors.first { $0.id == "moss" }?.portrait)
            #expect(FileManager.default.contentsEqual(atPath: Self.example.appendingPathComponent("parks-advisor/art/moss.png").path, andPath: portrait))
            // Taken again from what's kept, they're the same.
            #expect(RegionRules(of: kept) { Issue.record("\($0)") }.text == rules.text)

            // Others in their place leave none of the old art, and nothing that isn't art is touched.
            try Data("mine".utf8).write(to: folder.appendingPathComponent("art/notes.txt"))
            try RegionRules(of: .base) { _ in }.keep(in: folder)
            #expect(try RegionRules.kept(in: folder)?.definitions == .base)
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("art").path) == ["notes.txt"])

            try Data("<rules".utf8).write(to: folder.appendingPathComponent(RegionRules.fileName))
            #expect(throws: FormatError.self) { try RegionRules.kept(in: folder) }
        }
    }

    @Test func aRegionKeepsItsModsScripts() throws {
        try withFolder { folder in
            var installed = CityDefinitions.base
            installed.mods = [AppliedMod(id: "aid", name: "Aid", script: "memory = 'é'"), AppliedMod(id: "plain", name: "Plain"), AppliedMod(id: "twin", name: "Twin", script: "memory = 'é'")]
            try RegionRules(of: installed) { Issue.record("\($0)") }.keep(in: folder)
            #expect(try RegionRules.kept(in: folder) { Issue.record("\($0)") }?.definitions == installed)
            let scripts = folder.appendingPathComponent("scripts")
            let names = try FileManager.default.contentsOfDirectory(atPath: scripts.path)
            #expect(names.count == 1)
            // One that was changed by hand isn't what the region was given.
            try Data("memory = 2".utf8).write(to: scripts.appendingPathComponent(names[0]))
            var warnings: [String] = []
            #expect(try RegionRules.kept(in: folder) { warnings.append($0) }?.definitions.mods.map(\.script) == [nil, nil, nil])
            #expect(warnings.count == 2)
            try RegionRules(of: .base) { _ in }.keep(in: folder)
            #expect(try FileManager.default.contentsOfDirectory(atPath: scripts.path).isEmpty)
        }
    }

    @Test func aRegionKeepsAllOfABiggerModsScript() throws {
        try withFolder { folder in
            var installed = CityDefinitions.base
            installed.mods = [AppliedMod(id: "big", name: "Big", script: "require('launches')", scriptParts: ["launches": "a = 1", "people.milo": "b = 2"], settings: ["pace": "few"])]
            try RegionRules(of: installed) { Issue.record("\($0)") }.keep(in: folder)
            #expect(try RegionRules.kept(in: folder) { Issue.record("\($0)") }?.definitions == installed)
            let scripts = folder.appendingPathComponent("scripts")
            let names = try FileManager.default.contentsOfDirectory(atPath: scripts.path)
            #expect(names.count == 3)
            let gone = try #require(try names.first { try String(contentsOf: scripts.appendingPathComponent($0), encoding: .utf8) == "b = 2" })
            try FileManager.default.removeItem(at: scripts.appendingPathComponent(gone))
            var warnings: [String] = []
            let mod = try RegionRules.kept(in: folder) { warnings.append($0) }?.definitions.mods.first
            #expect(mod?.script == nil && mod?.scriptParts == [:] && mod?.settings == ["pace": "few"] && warnings.count == 1, "\(warnings)")
        }
    }

    @Test func aBuildingsDrawingComesAlongWhenItsTheRightSize() throws {
        // A PNG's header is all that's looked at here.
        func png(_ side: UInt8) -> Data { Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13] + Array("IHDR".utf8) + [0, 0, 0, side, 0, 0, 0, side]) }
        for (side, warned) in [(UInt8(48), 0), (34, 1)] {
            try withFolder { folder in
                try png(side).write(to: folder.appendingPathComponent("school.png"))
                let file = SpecFile("buildings.xml", #"<definitions version="1"><building id="school" on="hospital" name="School"><art drawings="school.png"/></building></definitions>"#)
                var warnings: [String] = []
                let rules = RegionRules(of: try CityDefinitions.base.applying([file], folder: folder)) { warnings.append($0) }
                try rules.keep(in: folder)
                let drawing = try #require(try RegionRules.kept(in: folder)).definitions.building("school")?.drawing
                #expect(warnings.count == warned && (drawing == nil) == (warned == 1), "\(warnings)")
                if let drawing { #expect(try Data(contentsOf: URL(fileURLWithPath: drawing)) == png(side)) }
            }
        }
    }

    @Test func artThatCantBeUsedIsLeftOutAndSaidSo() throws {
        let good = try Data(contentsOf: Self.example.appendingPathComponent("tourism/art/hotel.png"))
        // The sizes are in the header, so a file can claim any.
        func resized(_ width: UInt8) -> Data {
            var data = good
            data.replaceSubrange(16..<20, with: [width, 0, 0, 240])
            return data
        }
        let cases: [(data: Data?, reason: String)] = [
            (nil, "missing"), (Data(), "can't be read"), (good.prefix(20), "isn't a PNG"), (Data("GIF89a, and then some more of it".utf8), "isn't a PNG"),
            (resized(0x7F), "needs to be 240 by 240"), (resized(0xFF), "needs to be 240 by 240"), (good + Data(count: RegionRules.maxArtFileBytes), "bigger than 1024 KB"),
        ]
        for (data, reason) in cases {
            try withFolder { folder in
                let mod = folder.appendingPathComponent("tourism")
                try FileManager.default.copyItem(at: Self.example.appendingPathComponent("tourism"), to: mod)
                let file = mod.appendingPathComponent("art/hotel.png")
                try FileManager.default.removeItem(at: file)
                try data?.write(to: file)
                var warnings: [String] = []
                let rules = RegionRules(of: SpecFolders.loadMods(folder, onto: .base).definitions) { warnings.append($0) }
                #expect(warnings.count == 1 && warnings[0].contains(reason), "\(warnings)")
                let hotel = try #require(try rules.definitions(in: folder).zoneTypes["hotel"])
                #expect(rules.art.count == 2 && hotel.drawings == nil && hotel.icon != nil)
            }
        }
        #expect(throws: FormatError.self) { try RegionRules.check(resized(1), as: nil) }
    }

    @Test func aRegionHasRoomForSoMuchArt() throws {
        try withFolder { folder in
            var definitions = CityDefinitions.base
            let icon = try Data(contentsOf: Self.example.appendingPathComponent("tourism/art/icon.png"))
            for number in 1...17 {
                let file = folder.appendingPathComponent("\(number).png")
                var data = icon + Data(count: RegionRules.maxArtFileBytes - icon.count)
                data[data.count - 1] = UInt8(number)
                try data.write(to: file)
                var type = definitions.zone(.commercial)
                (type.id, type.name, type.icon) = ("type-\(number + 10)", "Type \(number)", file.path)
                try definitions.addZoneType(type)
            }
            var warnings: [String] = []
            let rules = RegionRules(of: definitions) { warnings.append($0) }
            #expect(rules.art.count == 16 && warnings.count == 1 && warnings[0].hasPrefix("Type 17 goes without") && warnings[0].contains("16 MB"))
        }
    }
}
