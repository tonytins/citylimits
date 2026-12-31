import CityLimitsContent
import Foundation
import Testing

@testable import CityLimitsCore

struct SavingTests {
    private static let older = FormatError("It's a save from before version 1 of the city file. City Limits 0.6 opens it, and citylimits-converter makes what that saves a city for this version.")

    // Saves from before version 1, under their own names and the one a few early ones have, and
    // files that are damaged: a player sees each in the list, and is told why it won't open.
    @Test(arguments: [("Port.cl", older), ("Port.fcl", older), ("Port.ctyx", older), ("Port.CTYX", nil), ("Port.cty", nil)])
    func aFileThatCantBeReadIsListedAndRefusedSayingWhy(name: String, refusal: FormatError?) throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent(name)
            let old = refusal == nil ? Data("not a city".utf8) : try Data(contentsOf: Fixtures.url("port-town-0.5.cl"))
            try old.write(to: file)
            let thrown = #expect(throws: FormatError.self) { try CityFiles.read(file) }
            if let refusal { #expect(thrown == refusal) }
            #expect(CityFiles.list(folder).map(\.name) == ["Port"] && CityFiles.list(folder)[0].isUnreadable)
            #expect(try Data(contentsOf: file) == old)
        }
    }

    // The JSON is for looking into, and a city's copy of it isn't another city.
    @Test func anOrdinanceFromAModThatsGoneIsKeptOffAndComesBack() throws {
        let curfew = try CityDefinitions.base.applying([
            SpecFile("curfew.xml", #"<definitions version="1"><ordinance id="curfew" name="Curfew" category="safety"><effects><effect on="crime" amount="-10"/></effects></ordinance></definitions>"#)
        ])
        let city = CitySimulation(map: TileMap(width: TileMap.defaultWidth, height: TileMap.defaultHeight, terrain: Array(repeating: .grass, count: TileMap.defaultWidth * TileMap.defaultHeight)), seed: 1, funds: 1000, definitions: curfew)
        #expect(city.setOrdinance("curfew", enacted: true) && city.setOrdinance("salesTax", enacted: true))

        let without = try CityFiles.read(bytes: CityFiles.bytes(city))
        #expect(without.city.ordinances.enacted == ["salesTax"] && without.city.ordinances.missing == ["curfew"])
        #expect(without.city.ordinances.effect(.crime) == 0)
        #expect(without.notes.contains("A mod isn't installed"))

        let back = try CityFiles.read(bytes: CityFiles.bytes(without.city), definitions: curfew)
        #expect(back.city.ordinances.enacted == ["salesTax", "curfew"] && back.city.ordinances.missing.isEmpty)
        #expect(back.city.ordinances.effect(.crime) == -10)
    }

    @Test func aRefusalIsSavedAndChangesTheChecksumOnlyWhileItStands() throws {
        let size = (width: TileMap.defaultWidth, height: TileMap.defaultHeight)
        // Residents hold a refusal against the mayor, which counts only where there's a grant.
        let definitions = CityDefinitions.base.withoutGrowthCash
        let city = CitySimulation(map: TileMap(width: size.width, height: size.height, terrain: Array(repeating: .grass, count: size.width * size.height)), seed: 1, definitions: definitions)
        let before = city.checksum()
        #expect(city.perform(.declinePetition("salesTax")).wasTaken && city.perform(.declinePetition("smokeDetectors")).wasTaken)
        #expect(city.perform(.declinePetition("taxCut")).wasTaken)
        let back = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: definitions).city
        #expect(back.ordinances.turnedDown == ["salesTax", "smokeDetectors", "taxCut"])
        #expect(back.checksum() == city.checksum() && back.checksum() != before)
        // One from a mod that's gone is kept too, and can still run out.
        back.ordinances.turnedDown.append("curfew")
        let without = try CityFiles.read(bytes: CityFiles.bytes(back), definitions: definitions).city
        for id in ["salesTax", "smokeDetectors", "taxCut", "curfew"] { #expect(without.perform(.allowPetition(id)) == .done) }
        #expect(without.checksum() == before)
    }

    /// Bridgeport is what a player sees of an old city, and Gingerbread Village of a young one. The interface is checked
    /// with them, so nothing in either may need a mod, and their yearly budgets have to come out ahead.
    @Test func theBuiltInCitiesOpenWithNothingToSayAndPayTheirWay() throws {
        let cities = CityFiles.list(GameContent.bundled.cities)
        #expect(Set(cities.map(\.name)) == ["Bridgeport", "Gingerbread Village"])
        for summary in cities {
            #expect(summary.isBuiltIn && !summary.isUnreadable)
            let loaded = try CityFiles.read(summary.file)
            let city = loaded.city
            #expect(loaded.notes.isEmpty && city.mayor == nil && !city.holdsSaving)
            city.randomDisasters = []
            var years: [BudgetYear] = []
            city.onEvent = { if case .yearSettled(let year) = $0 { years.append(year) } }
            city.run(steps: 5 * CityCalendar.stepsPerYear)
            #expect(years.count == 5 && years.allSatisfy { !$0.cut && $0.income > $0.expenses })
        }
    }

    @Test func aCityAsJSONIsntListed() throws {
        try Fixtures.withTemporaryFolder { folder in
            let file = folder.appendingPathComponent("Port.ctyf")
            try Data("{}".utf8).write(to: file)
            #expect(CityFiles.list(folder).isEmpty)
            #expect(throws: FormatError("The file is a city file as JSON, for looking into. 'citylimits-converter' makes it a city again.")) {
                try CityFiles.read(file)
            }
        }
    }

    @Test func onlyACityFileAndAMicropolisCityAreWritten() {
        Fixtures.withTemporaryFolder { folder in
            for type in ["cl", "fcl", "ctyf"] {
                #expect(throws: FormatError("New.\(type) isn't a city file.")) {
                    try CityFiles.write(SimulationParityTests.scriptedPort(fullSize: true), to: folder.appendingPathComponent("New.\(type)"))
                }
            }
        }
    }

    // A city taken at any step runs on step for step as if it had never stopped: the two are run
    // side by side for a year, compared as they go.
    @Test(arguments: [0, 7, CityCalendar.stepsPerYear + 3, 3 * CityCalendar.stepsPerYear + 5])
    func aRestoredCityRunsOnInStepWithTheOriginal(steps: Int) throws {
        let original = SimulationParityTests.scriptedPort()
        original.run(steps: steps)
        let restored = try CitySnapshot(of: original).city().city
        for _ in 0..<8 {
            #expect(CitySnapshot(of: restored) == CitySnapshot(of: original))
            for city in [original, restored] { city.run(steps: CityCalendar.stepsPerYear / 8) }
        }
        #expect(SimulationParityTests.hash(restored.map) == SimulationParityTests.hash(original.map))
    }

    @Test func hazardsAndSpritesSurviveASnapshot() throws {
        let city = SimulationParityTests.scriptedTown(nuclear: true)
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        for disaster in Disaster.allCases { city.strike(disaster) }
        #expect(city.hazards.fires.count > 0 && city.hazards.radiation.count > 0)
        #expect(city.menaces.tornado != nil)
        let restored = try CitySnapshot(of: city).city().city
        #expect(restored.hazards.fires.count == city.hazards.fires.count)
        #expect(restored.hazards.floods.count == city.hazards.floods.count)
        #expect(restored.hazards.radiation.count == city.hazards.radiation.count)
        #expect(restored.menaces.tornado == city.menaces.tornado)
        #expect(restored.menaces.monster == city.menaces.monster)
        for _ in 0..<4 {
            #expect(CitySnapshot(of: restored) == CitySnapshot(of: city) && restored.checksum() == city.checksum())
            for each in [city, restored] { each.run(steps: 100) }
        }
    }

    // Money has no limit in play, and 32 bits in a file.
    @Test func aSnapshotHoldsWhatAFileHasNoRoomFor() throws {
        let city = SimulationParityTests.scriptedTown()
        let before = city.checksum()
        city.treasury.restore(5_000_000_000)
        let copy = try CitySnapshot(of: city).city().city
        #expect(copy.treasury.funds == 5_000_000_000 && copy.checksum() == city.checksum() && city.checksum() != before)
    }

    @Test func filesAreWrittenReadAndListed() throws {
        try Fixtures.withTemporaryFolder { folder in
            let city = SimulationParityTests.scriptedTown(fullSize: true)
            city.rename("Riverton")
            city.run(steps: CityCalendar.stepsPerYear)
            let file = folder.appendingPathComponent(CityFiles.fileName(for: city.name)!)
            let export = folder.appendingPathComponent(CityFiles.fileName(for: city.name, extension: MicropolisImport.fileExtension)!)
            try CityFiles.write(city, to: file)
            try CityFiles.write(city, to: file)
            try CityFiles.write(city, to: export)
            #expect(CitySnapshot(of: try CityFiles.read(file).city) == CitySnapshot(of: city))
            let listed = CityFiles.list(folder)
            #expect(listed.count == 2)
            #expect(listed.allSatisfy { $0.name == "Riverton" && $0.funds == city.treasury.funds && $0.date == city.date })
            #expect(throws: FormatError.self) { try CityFiles.read(folder.appendingPathComponent("missing.ctyx")) }
        }
    }

    @Test(arguments: [("Riverton", "Riverton.ctyx"), ("What? No!", "What_ No!.ctyx"), ("CON", "_CON.ctyx"), ("Dots...", "Dots.ctyx")])
    func aCityIsSavedUnderASafeName(name: String, file: String) {
        #expect(CityFiles.fileName(for: name) == file)
    }

    @Test func aFolderPastTheLimitListsItsNewest() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for number in 0...CityFiles.maxListed {
            let file = folder.appendingPathComponent("City \(number).ctyx")
            try Data().write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(number) * 60)], ofItemAtPath: file.path)
        }
        let names = CityFiles.list(folder).map(\.file.lastPathComponent)
        #expect(names.count == CityFiles.maxListed && names.first == "City \(CityFiles.maxListed).ctyx" && !names.contains("City 0.ctyx"))
    }
}
