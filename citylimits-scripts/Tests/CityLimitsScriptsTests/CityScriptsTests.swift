import CityLimitsScripts
import Foundation
import Testing

@testable import CityLimitsCore

/// Mods' scripts beside a running city.
struct CityScriptsTests {
    private static func definitions(_ mods: [String]) -> CityDefinitions {
        var definitions = CityDefinitions.base
        definitions.mods = mods.map { AppliedMod(id: $0, name: $0.capitalized) }
        return definitions
    }

    private static func city(_ mods: [String], startYear: Int = 1950) -> CitySimulation {
        CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 9000, definitions: definitions(mods),
            startYear: startYear)
    }

    private static func script(_ mod: String, _ source: String) -> ModScript { ModScript(mod: mod, name: mod.capitalized, source: source) }

    // The city, its scripts, what was logged, and which were stopped.
    private final class Notes {
        var log: [String] = []
        var stopped: [String] = []
    }

    private static func run(_ city: CitySimulation, _ scripts: [ModScript], months: Int, _ notes: Notes) -> CityScripts {
        let running = CityScripts(of: city, scripts, onLog: { notes.log.append($0) }, onStop: { notes.stopped.append("\($0.name): \($1)") })
        city.run(steps: months * CityCalendar.stepsPerMonth)
        return running
    }

    private static let diary = """
        memory = memory or {}
        local function note(what, now) memory[#memory + 1] = what .. " " .. now.year .. "-" .. now.month end
        function on_month(now) note("month", now) end
        function on_year(now) note("year", now) end
        """

    @Test func scriptsHearEachMonthAndYearButNotTheFirst() throws {
        let city = Self.city(["diary"]), notes = Notes()
        _ = Self.run(city, [Self.script("diary", Self.diary)], months: 14, notes)
        let heard = (2...12).map { "month 1950-\($0)" } + ["year 1951-1", "month 1951-1", "month 1951-2"]
        let saved = try #require(city.scriptMemories["diary"])
        for line in heard { #expect(saved.contains("\"\(line)\"")) }
        #expect(saved.components(separatedBy: "\"string\"").count - 1 == heard.count && notes.stopped.isEmpty && notes.log.isEmpty)
        // The year comes before its first month.
        let year = try #require(saved.range(of: "year 1951-1")), month = try #require(saved.range(of: "month 1951-1\""))
        #expect(year.lowerBound < month.lowerBound)
    }

    @Test func theYearIsSettledByTheTimeItsTold() {
        let city = Self.city(["books"]), notes = Notes()
        var settled = false
        city.onEvent = { if case .yearSettled = $0 { settled = true } }
        let scripts = Self.run(city, [Self.script("books", "function on_year() memory = city.read('funds') end")], months: 1, notes)
        settled = false
        while city.scriptMemories.isEmpty, city.date.year < 1952 {
            #expect(!settled)
            city.tick()
        }
        #expect(settled && city.scriptMemories["books"] == "{\"integer\":\(city.treasury.funds)}")
        withExtendedLifetime(scripts) {}
    }

    @Test func whatAScriptOrdersIsDoneBeforeTheNextIsTold() {
        let city = Self.city(["first", "second"]), notes = Notes()
        var given: [CityCommand] = []
        city.onCommand = { given.append($0) }
        _ = Self.run(city, [
            Self.script("first", "function on_month() city.order('tax 9') city.order('tax 99') city.order('build Road 10 10 12 10') end"),
            Self.script("second", "function on_month() memory = { city.read('taxRate'), city.read('brownout') } end"),
        ], months: 2, notes)
        #expect(given.count == 2 && given[0] == .setTaxRate(9) && city.map[11, 10].isRoad)
        #expect(city.scriptMemories["second"]?.contains("{\"integer\":9}") == true && city.scriptMemories["second"]?.contains("{\"boolean\":false}") == true)
        #expect(notes.log == ["First's script ordered 'tax 99', which was refused: taxRateOutOfRange"], "and the city goes on")
    }

    @Test func oneThatFailsIsToldOfOnceAndTheRestGoOn() {
        let city = Self.city(["bad", "good", "worse"]), notes = Notes()
        city.remember("{\"integer\":1}", forScriptOf: "bad")
        let scripts = Self.run(city, [
            Self.script("bad", "function on_month() memory = 2 city.order('tax 3') error('no') end"),
            Self.script("good", "memory = memory or 0 function on_month() memory = memory + 1 end"),
            Self.script("worse", "this isn't Lua"),
        ], months: 4, notes)
        #expect(notes.stopped.count == 2 && notes.stopped[0].hasPrefix("Worse: script.lua:1:") && notes.stopped[1].hasPrefix("Bad: script.lua:1: no"))
        #expect(Set(scripts.failures.keys) == ["bad", "worse"] && city.budget.taxRate != 3)
        #expect(city.scriptMemories == ["bad": "{\"integer\":1}", "good": "{\"integer\":3}"], "what it remembered before it failed is kept")
    }

    @Test func onlyTheScriptsOfTheCitysModsRun() {
        let city = Self.city(["here"]), notes = Notes()
        let source = "function on_month() memory = 1 end"
        _ = Self.run(city, [Self.script("here", source), Self.script("elsewhere", source)], months: 2, notes)
        #expect(Array(city.scriptMemories.keys) == ["here"])
    }

    @Test func aScriptMayReadOnlyWhatThereIs() {
        let city = Self.city(["nosy"]), notes = Notes()
        _ = Self.run(city, [Self.script("nosy", "function on_month() memory = { pcall(city.read, 'cover:magic'), pcall(city.read, 'secrets') } end")], months: 2, notes)
        #expect(notes.stopped.isEmpty && city.scriptMemories["nosy"]?.contains("true") == false)
        for condition in CityCondition.allCases {
            let city = Self.city(["nosy"])
            _ = Self.run(city, [Self.script("nosy", "function on_month() memory = type(city.read('\(condition.rawValue)')) end")], months: 2, notes)
            #expect(city.scriptMemories["nosy"] == "{\"string\":\"\(condition.isYesOrNo ? "boolean" : "number")\"}")
        }
    }

    /// Stopped at any step, saved, and opened again, a city goes on as if it had been played on.
    @Test(arguments: [0, 8, 9, 10, 40]) func aCitySavedAndOpenedGoesOnAsItWould(stop: Int) throws {
        let source = """
            memory = memory or { months = 0 }
            function on_month() memory.months = memory.months + 1 city.order('tax ' .. memory.months % 10) end
            """
        func scripts(_ city: CitySimulation) -> CityScripts { CityScripts(of: city, [Self.script("taxes", source)]) { _, _ in } }
        let steps = 12 * CityCalendar.stepsPerMonth + stop
        let whole = Self.city(["taxes"]), running = scripts(whole)
        whole.run(steps: steps + 500)
        let first = Self.city(["taxes"]), started = scripts(first)
        first.run(steps: steps)
        let second = try CitySnapshot(of: first).city(definitions: Self.definitions(["taxes"])).city, resumed = scripts(second)
        second.run(steps: 500)
        #expect(CitySnapshot(of: second) == CitySnapshot(of: whole) && whole.scriptMemories["taxes"] != nil)
        withExtendedLifetime((running, started, resumed)) {}
    }
}
