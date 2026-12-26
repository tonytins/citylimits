@testable import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsServer

/// Mods' scripts in a region's cities, with no players there.
struct RegionScriptTests {
    private let temporary = try! TemporaryFolder()

    private func region(_ scripts: [String], cities: [RegionLand.Quarter] = [.northwest, .northeast]) throws -> Region {
        var definitions = CityDefinitions.base
        definitions.mods = scripts.enumerated().map { AppliedMod(id: "mod\($0)", name: "Mod \($0)", script: $1) }
        let folder = temporary.url.appendingPathComponent(UUID().uuidString)
        try Region.create(at: folder, year: 1950, land: RegionLand(seed: 2000))
        let region = try Region(opening: folder, definitions: definitions) { Issue.record("\($0)") }
        for quarter in cities { try region.found(quarter, name: "City \(quarter.number)") }
        return region
    }

    // Whatever is installed, a region has its own scripts.
    private func open(_ folder: URL) throws(FormatError) -> Region { try Region(opening: folder, definitions: .base) { Issue.record("\($0)") } }

    private func snapshots(_ region: Region) -> [CitySnapshot] { region.cities.map { CitySnapshot(of: $0.city) } }

    /// A server killed at any point opens as the same cities, with what their scripts remember, and
    /// goes on as if it hadn't been.
    @Test func aRegionWithScriptsOpensAsItWasWhereverItStopped() throws {
        let region = try region(["""
            memory = memory or { heard = 0 }
            function on_month(now)
              memory.heard = memory.heard + 1
              city.order("tax " .. memory.heard % 10)
              city.effect("fair", { name = "Fair", money = memory.heard * 100, traffic = 10, months = 1 + now.month % 3 })
              if now.month == 3 then city.order("send " .. (city.read("funds") > 100 and "east " or "west ") .. memory.heard * 10) end
            end
            function on_ordinance(it) memory[it.id] = it.what city.order("funding 90 80 70") end
            function on_refused(it) memory.refused = it.reason end
            function on_over(it) memory.over = (memory.over or 0) + 1 end
            """])
        let script: [(steps: Int, id: String, line: String?)] = [
            (0, "northwest", "ordinance smokeDetectors on"), (9, "northwest", nil), (1, "northeast", nil), (55, "northeast", "tax 3"), (200, "northwest", "ordinance smokeDetectors off"),
            (700, "northeast", nil), (31, "northwest", "tax 4"),
        ]
        var copies: [(copy: Region, step: Int)] = []
        for (steps, id, line) in script {
            try region.run(steps: steps)
            if let line { #expect(try region.perform(CityCommand(line: line), in: id).wasTaken) }
            let copy = try open(temporary.copy(of: region))
            // The steps since its last line are for it to run again, and its scripts hear them again.
            if copy.step < region.step { try copy.run(steps: region.step - copy.step) }
            #expect(snapshots(copy) == snapshots(region))
            copies.append((copy, region.step))
        }
        try region.run(steps: 100)
        for (copy, step) in copies.suffix(2) {
            guard step == region.step - 100 else { continue }
            try copy.run(steps: 100)
            #expect(snapshots(copy) == snapshots(region))
        }
        let memories = region.cities.map { $0.city.scriptMemories["mod0"] ?? "" }
        #expect(memories[0].contains("smokeDetectors") && !memories[1].contains("smokeDetectors"), "each city has its own")
        #expect(region.cities[1].city.neighbours.money[.west]?.received == 140 && memories[1].contains("noCityThere"))
    }

    /// Each time a region opens its scripts hear so, and what comes of it is in the log like the rest.
    @Test func scriptsHearTheirRegionOpen() throws {
        let region = try region(["""
            memory = memory or { opened = 0, built = 0 }
            function on_open() memory.opened = memory.opened + 1 city.order("tax " .. memory.opened) end
            function on_built(it) memory.built = memory.built + it.count end
            """])
        #expect(try region.perform(CityCommand(line: "build FireStation 60 50 60 50"), in: "northwest").wasTaken)
        try region.run(steps: 1)
        #expect(region.cities.map(\.city.budget.taxRate) == [1, 1])
        #expect(try region.save().isEmpty)
        let again = try open(temporary.copy(of: region))
        #expect(snapshots(again) == snapshots(region), "nothing has moved yet")
        try again.run(steps: 1)
        #expect(again.cities.map(\.city.budget.taxRate) == [2, 2])
        let built = again.cities.map { $0.city.scriptMemories["mod0"]?.contains(#"{"name":"built","value":{"integer":1}}"#) }
        #expect(built == [true, false], "what's in the log isn't told of again")
    }

    /// The ones a kill left behind hear what they missed as they catch up.
    @Test func aCityThatCatchesUpHasItsScripts() throws {
        let region = try region(["memory = memory or 0 function on_month() memory = memory + 1 city.order('tax ' .. memory % 10) end"])
        let early = try temporary.copy(of: region)
        try region.run(steps: 5 * CityCalendar.stepsPerMonth)
        let folder = try temporary.copy(of: region)
        let log = folder.appendingPathComponent("cities/northwest/1.log")
        try FileManager.default.removeItem(at: log)
        try FileManager.default.copyItem(at: early.appendingPathComponent("cities/northwest/1.log"), to: log)
        let reopened = try open(folder)
        let (caughtUp, played) = (reopened.cities[0].city, region.cities[0].city)
        #expect(caughtUp.scriptMemories == ["mod0": "{\"integer\":4}"] && caughtUp.scriptMemories == played.scriptMemories)
        #expect(caughtUp.budget.taxRate == 4 && caughtUp.tickCount == played.tickCount)
        // Killed right after, it's the same again.
        #expect(try snapshots(open(temporary.copy(of: reopened))) == snapshots(reopened))
    }

    /// Scripts that answer each other across a border don't stop the clock, or lose money.
    @Test func scriptsCanAnswerEachOtherAcrossABorder() throws {
        let region = try region(["""
            memory = memory or { sent = 0 }
            local function send(side, money) memory.sent = memory.sent + money city.order("send " .. side .. " " .. memory.sent) end
            function on_month(now) if now.month == 2 then send("east", 100) end end
            function on_money(it) if it.what == "received" then send(it.side, it.money) end end
            function on_refused(it) memory.refused = it.reason memory.sent = 0 end
            """])
        let before = region.cities.reduce(0) { $0 + $1.city.treasury.funds }
        try region.run(steps: 3 * CityCalendar.stepsPerMonth)
        let after = region.cities.reduce(0) { $0 + $1.city.treasury.funds }
        #expect(after == before)
        #expect(region.cities.contains { ($0.city.neighbours.money.values.map(\.sent).max() ?? 0) >= 100 })
        #expect(try snapshots(open(temporary.copy(of: region))) == snapshots(region))
    }

    /// What scripts remember can't make a log too long to open.
    @Test func aLogThatGrowsLongEndsInASave() throws {
        let region = try region(["function on_ordinance(it) memory = (memory == 'a' and 'b' or 'a'):rep(1) .. ('x'):rep(60000) .. it.what end"], cities: [.northwest])
        let city = region.cities[0]
        var saves = 0
        for turn in 0..<300 {
            let saved = city.journal.number
            #expect(try region.perform(.setOrdinance("smokeDetectors", enacted: turn.isMultiple(of: 2)), in: "northwest").wasTaken)
            saves += city.journal.number - saved
        }
        #expect(saves == 2)
        #expect(try snapshots(open(temporary.copy(of: region))) == snapshots(region))
        // Players aren't sent any of it.
        #expect(try region.contents(of: "northwest").log.count < 100_000)
    }

}
