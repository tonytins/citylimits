import Foundation
import Testing

@testable import CityLimitsContent

struct GameContentTests {
    private static func names(in folder: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") })
    }

    @Test func everythingIsWhereItSays() throws {
        let content = GameContent.bundled
        #expect(try Self.names(in: content.baseGame) == Set(GameContent.baseGameFolders + [GameContent.baseGameReadme]))
        #expect(Set(GameContent.baseGameFolders).count == GameContent.baseGameFolders.count)
        #expect(try Self.names(in: content.scenarios).contains("aftershock.scn") && Self.names(in: content.cities).isSuperset(of: ["Bridgeport.ctyx", "Gingerbread Village.ctyx"]))
        for tables in [content.text, content.newsText] {
            let names = try Self.names(in: tables)
            #expect(!names.isEmpty && names.allSatisfy { $0.hasSuffix(".cst") }, "\(tables.path)")
        }
    }

    @Test func aResourceFolderIsFoundByEitherEndingOrSaidToBeMissing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("content-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for (name, ending) in [("Mac_Mac", "bundle"), ("Linux_Linux", "resources")] {
            let made = folder.appendingPathComponent("\(name).\(ending)")
            try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
            try "here".write(to: made.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
            let found = ResourceFolder.find(name, in: [folder.appendingPathComponent("elsewhere"), folder])
            #expect(try String(contentsOf: found.appendingPathComponent("file.txt"), encoding: .utf8) == "here")
        }
        #expect(!FileManager.default.fileExists(atPath: ResourceFolder.find("Nobody_Nobody", in: [folder]).path))
        #expect(!FileManager.default.fileExists(atPath: ResourceFolder.find("Nobody_Nobody", in: []).path))
    }

    // It stops the game when a folder is missing, where `ResourceFolder` lets it say so.
    @Test func nothingGoesByBundleModule() throws {
        var packages = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { packages.deleteLastPathComponent() }
        var read = 0
        for package in try FileManager.default.contentsOfDirectory(atPath: packages.path) where package.hasPrefix("citylimits-") {
            let sources = packages.appendingPathComponent(package).appendingPathComponent("Sources")
            for case let file as URL in try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)) where file.pathExtension == "swift" {
                read += 1
                #expect(try !String(contentsOf: file, encoding: .utf8).contains("Bundle.module."), "\(file.path)")
            }
        }
        #expect(read > 100)
    }
}
