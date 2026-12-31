import Foundation
import Testing

@testable import CityLimits
@testable import CreditsGenerator

struct AboutTests {
    private static let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func text(_ path: String) throws -> String {
        try String(contentsOf: package.appendingPathComponent(path), encoding: .utf8)
    }

    private static func commit(_ author: String, with coAuthors: String...) -> String {
        ([author] + coAuthors + ["--end--"]).joined(separator: "\n") + "\n"
    }

    @Test func creditsKeepPeopleApartFromModelsAndCountTheirCommits() {
        let ann = "Ann <ann@example.com>", model = "Claude Opus 5.6 <noreply@anthropic.com>"
        let credits = Credits(
            log: Self.commit(ann, with: model) + Self.commit(ann, with: model, "Bo <bo@example.com>") + Self.commit(ann)
                + Self.commit("Copilot <223556219+Copilot@users.noreply.github.com>"))
        #expect(credits.people == [.init(name: "Ann", commits: 3), .init(name: "Bo", commits: 1)])
        #expect(credits.models == [.init(name: "Claude Opus 5.6", commits: 2), .init(name: "Copilot", commits: 1)])
    }

    @Test func someoneIsCountedOnceACommit() {
        let credits = Credits(log: Self.commit("Ann <ann@example.com>", with: "ann <ann@example.org>"))
        #expect(credits.people == [.init(name: "Ann", commits: 1)])
    }

    @Test func theSameCountGoesByName() {
        let credits = Credits(log: Self.commit("Cy <c@example.com>") + Self.commit("Bo <b@example.com>"))
        #expect(credits.people.map(\.name) == ["Bo", "Cy"])
    }

    @Test func botsAndLinesThatNameNobodyAreLeftOut() {
        let credits = Credits(log: Self.commit("dependabot[bot] <bot@example.com>", with: "nobody", " <x@example.com>", ">", "<"))
        #expect(credits == Credits(log: ""))
    }

    @Test func aNameCannotBreakTheSource() {
        let source = Credits(log: Self.commit(#"A "\(exit(1))" B <a@example.com>"#)).source
        #expect(source.contains(#"("A \"\\(exit(1))\" B", 1),"#))
        #expect(Credits(log: "").source.contains("people: [(name: String, commits: Int)] = []"))
    }

    @Test(arguments: ThankedWork.allCases)
    func everyWorkHasItsLicence(work: ThankedWork) throws {
        #expect(try work.licence().count > 500)
    }

    // One that's added has to be thanked, and its licence gathered.
    @Test func everyPackageIsThanked() throws {
        struct Resolved: Decodable {
            struct Pin: Decodable { let identity: String, location: String }
            let pins: [Pin]
        }
        let pins = try JSONDecoder().decode(Resolved.self, from: Data(Self.text("Package.resolved").utf8)).pins
        #expect(!pins.isEmpty)
        let works = Set(ThankedWork.allCases.map { $0.rawValue.lowercased() })
        for pin in pins where !works.contains(pin.identity) {
            let isApples = ["https://github.com/apple/", "https://github.com/swift-server/"].contains { pin.location.hasPrefix($0) }
            #expect(isApples, "\(pin.identity) isn't in About City Limits")
        }
    }

    @Test func theCopiedLicencesAreTheOnesTheyCopy() throws {
        #expect(try Self.text("Sources/CityLimits/Resources/Licences/CityLimits.txt") == Self.text("../../LICENSE"))
        #expect(try Self.text("Sources/CityLimits/Resources/Licences/Figtree.txt") == Self.text("Sources/CityLimits/Resources/Interface/fonts/OFL.txt"))
        #expect(try Self.text("Sources/CityLimits/Resources/Licences/Overpass.txt") == Self.text("Sources/CityLimits/Resources/Interface/fonts/OFL-Overpass.txt"))
    }
}
