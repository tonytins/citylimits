import Foundation
import Testing

@testable import CityLimitsCore
@testable import CityLimitsScripts

/// Mods' scripts beside a running city.
struct CityScriptsTests {
    private static func definitions(_ mods: [String], settings: [String: String] = [:]) -> CityDefinitions {
        var definitions = CityDefinitions.base
        definitions.mods = mods.map { AppliedMod(id: $0, name: $0.capitalized, settings: settings) }
        return definitions
    }

    private static func city(_ mods: [String], settings: [String: String] = [:], startYear: Int = 1950) -> CitySimulation {
        CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 9000, definitions: definitions(mods, settings: settings),
            startYear: startYear)
    }

    private static func script(_ mod: String, _ source: String) -> AppliedMod { AppliedMod(id: mod, name: mod.capitalized, script: source) }

    // The city, its scripts, what was logged, and which were stopped.
    private final class Notes {
        var log: [String] = []
        var stopped: [String] = []
        // Its headlines, what it asked, and what its window showed.
        var spoken: [String] = []
    }

    private static func run(_ city: CitySimulation, _ scripts: [AppliedMod], canAsk: Bool = false, months: Int, _ notes: Notes) -> CityScripts {
        let running = CityScripts(of: city, scripts, canAsk: canAsk) { news in
            switch news {
            case .said(let line): notes.log.append(line)
            case .stopped(let mod, let reason): notes.stopped.append("\(mod.name): \(reason)")
            case .headline(let mod, let text): notes.spoken.append("\(mod.id) says \(text)")
            case .asked(let mod, let question): notes.spoken.append("\(mod.id) asks \(question.sheet.title)")
            case .window(let mod, let sheet): notes.spoken.append("\(mod.id) shows \(sheet?.title ?? "nothing")")
            case .ordered, .remembers, .answered: break
            }
        }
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

    private static let modding = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/modding").standardized

    @Test func theReliefFundHelpsACityThatsShortOnceAYear() throws {
        let source = try String(contentsOf: Self.modding.appendingPathComponent("examples/relief-fund/script.lua"), encoding: .utf8)
        let city = Self.city(["relief-fund"]), notes = Notes()
        let running = Self.run(city, [Self.script("relief-fund", source)], months: 0, notes)
        // Whether an earthquake brings the city money.
        func helps(funds: Int) throws -> Bool {
            #expect(city.perform(.setFunds(funds)) == .done)
            #expect(city.perform(.strike(.earthquake)) == .done)
            running.catchUp()
            city.run(steps: CityCalendar.stepsPerMonth)
            return city.treasury.funds > funds
        }
        #expect(try !helps(funds: 5000))
        #expect(try helps(funds: 1000) && city.treasury.funds == 3500, "\(city.treasury.funds)")
        #expect(try !helps(funds: 1000))
        city.run(steps: 11 * CityCalendar.stepsPerMonth)
        #expect(try helps(funds: -300))
        #expect(notes.log.count == 2 && notes.log.allSatisfy { $0.hasSuffix("Gave $2500 after: Earthquake") } && notes.stopped.isEmpty, "\(notes.log) \(notes.stopped)")
    }

    /// The whole mod: its college is locked until it's earned, and then it's in the news once.
    @Test func theEducationExamplePutsItsCollegeInTheNews() throws {
        let mods = Self.modding.appendingPathComponent("examples")
        let loaded = SpecFolders.loadMods(mods, onto: .base)
        let mod = try #require(loaded.definitions.mods.first { $0.id == "education" })
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 9000, definitions: loaded.definitions, startYear: 1950)
        let notes = Notes(), running = Self.run(city, [mod], months: 1, notes)
        #expect(!city.isUnlocked("college") && city.isUnlocked("school") && notes.spoken.isEmpty)
        #expect(city.perform(.unlock("college")) == .done)
        running.catchUp()
        city.run(steps: CityCalendar.stepsPerMonth)
        #expect(notes.spoken == ["education says {city} Named College Town; College To Follow"] && notes.stopped.isEmpty, "\(notes.spoken) \(notes.stopped)")
    }

    @Test func scriptsHearOfEachThingTheCityEarns() throws {
        let source = """
            memory = { told = "" }
            local function open(name) return tostring(city.read("unlocked:" .. name)) end
            function on_open() memory.told = open("tower") .. open("Stadium") .. open("FireStation") .. tostring(pcall(city.read, "unlocked:magic")) end
            function on_unlocked(it) memory.told = memory.told .. "|" .. it.id .. " " .. (it.name or "-") .. " " .. tostring(it.reward) .. " " .. open(it.id) end
            """
        let file = SpecFile("earned.xml", #"""
            <definitions version="1">
              <building id="tower" on="hospital" name="Clock tower"><unlock when="funds" above="100" reward="true"/></building>
              <facility id="stadium"><unlock when="funds" above="100"/></facility>
            </definitions>
            """#)
        let city = CitySimulation(
            map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 9000,
            definitions: try Self.definitions(["ear"]).applying([file]), startYear: 1950)
        let notes = Notes(), running = Self.run(city, [Self.script("ear", source)], months: 0, notes)
        running.catchUp()
        city.run(steps: 3 * CityCalendar.stepsPerMonth)
        // Both in one month, each told of by itself, and not again the next.
        #expect(city.scriptMemories["ear"]?.contains("falsefalsetruefalse|Stadium - false true|tower Clock tower true true\"") == true, "\(city.scriptMemories) \(notes.stopped)")
    }

    /// The guide's own scripts, each heard out for a while in a city that has what they answer.
    @Test func theGuidesScriptsRun() throws {
        let guide = try String(contentsOf: Self.modding.appendingPathComponent("scripts.md"), encoding: .utf8)
        let examples = guide.components(separatedBy: "```lua\n").dropFirst().compactMap { $0.components(separatedBy: "\n```").first }
        let scripts = examples.filter { $0.contains("function on_") }
        let milo = try #require(examples.first { $0.hasPrefix("-- people/milo.lua") })
        #expect(scripts.count > 5, "they're found")
        for script in scripts {
            let city = Self.city(["guide"]), notes = Notes()
            #expect(city.perform(.unlock("Stadium")) == .done)
            let running = Self.run(city, [AppliedMod(id: "guide", name: "Guide", script: script, scriptParts: ["people.milo": milo])], canAsk: true, months: 0, notes)
            #expect(city.perform(.build(BuildStroke(.stadium, 30, 30))).wasTaken)
            running.catchUp()
            if script.contains("build Park") { #expect(city.map[33, 30].use == .park && city.map[32, 30].use == .stadium) }
            #expect(city.perform(.setFunds(400)) == .done && city.perform(.strike(.tornado)) == .done)
            running.catchUp()
            city.run(steps: 13 * CityCalendar.stepsPerMonth)
            #expect(notes.stopped.isEmpty, "\(script)")
            if script.contains("require") { #expect(notes.spoken.contains { $0.contains("Milo: MultiPhone 1951") }, "\(notes.spoken)") }
            if script.contains("borrow acorn") { #expect(city.scriptMemories["guide"] != nil && city.treasury.funds > 400, "\(notes.log) \(city.treasury.funds)") }
        }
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

    /// What comes of them is all a log needs to play the city again, and it's told in the order it was done.
    @Test func theirNewsIsAllALogNeeds() throws {
        var definitions = Self.definitions(["mute", "taxes"])
        definitions.mods[1].script = "function on_month(now) memory = now.month city.order('tax ' .. now.month % 10) city.order('tax 50') end"
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, definitions: definitions)
        var log = CommandLog(of: city), entries: [CommandLog.Entry] = [], text = log.text()
        let copy = try CitySnapshot(of: city).city(definitions: definitions).city
        let scripts = CityScripts(of: city) { news in
            switch news {
            case .ordered(let mod, let command):
                #expect(mod.id == "taxes")
                entries.append(.command(command))
            case .remembers(let mod, let memory): entries.append(.memory(mod: mod.id, memory))
            case .answered:
                for entry in entries { text += CommandLog.line(entry, at: city.tickCount) + "\n" }
                entries = []
            case .said, .stopped, .headline, .asked, .window: break
            }
        }
        city.run(steps: 5 * CityCalendar.stepsPerMonth)
        log = try CommandLog(text: text)
        #expect(log.entries.count == 1 + 2 * 4 && entries.isEmpty)
        try log.replay(on: copy)
        copy.run(steps: city.tickCount - copy.tickCount)
        #expect(CitySnapshot(of: copy) == CitySnapshot(of: city) && copy.scriptMemories == ["taxes": "{\"integer\":5}"])
        withExtendedLifetime(scripts) {}
    }

    // What a script reads, as it would write it, by what it reads.
    private static func reads(_ city: CitySimulation, _ expressions: [String]) throws -> [String] {
        let lines = expressions.map { "say(\($0))" }.joined(separator: " ")
        let source = "function on_open() memory = {} local function say(it) memory[#memory + 1] = tostring(it) end \(lines) end"
        let notes = Notes()
        CityScripts(of: city, [Self.script("ear", source)]) { if case .stopped(_, let reason) = $0 { notes.stopped.append(reason) } }.catchUp()
        #expect(notes.stopped.isEmpty, "\(notes.stopped)")
        return try heard(city)
    }

    @Test func aScriptReadsTheCity() throws {
        let city = Self.city(["ear"])
        let levelled = try #require(city.definitions.ordinances.first { $0.levels != nil }?.id), plain = try #require(city.definitions.ordinances.first { $0.levels == nil }?.id)
        var farm = BuildStroke(.smallBuilding, 10, 10, type: CityDefinitions.solarPanel), homes = BuildStroke(.zoneResidential, 21, 11)
        farm.drag(to: 13, 10)
        homes.drag(to: 26, 11)
        let line = BuildStroke(.powerLine, 40, 9)
        for command: CityCommand in [
            .rename("Joffburg"), .setOrdinance(levelled, enacted: true), .build(farm), .build(homes), .build(BuildStroke(.fireStation, 31, 11)),
            .build(line), .build(BuildStroke(.powerLine, 40, 10)), .build(BuildStroke(.powerLine, 40, 11)),
            .build(BuildStroke(.road, 39, 10)), .build(BuildStroke(.road, 40, 10)), .build(BuildStroke(.road, 41, 10)),
        ] { #expect(city.perform(command).wasTaken, "\(command)") }
        let expected = [
            ("city.read('name')", "Joffburg"), ("city.read('year')", "1950"), ("city.read('month')", "1"), ("city.read('width')", "120"),
            ("city.read('height')", "100"), ("city.read('jobs')", "\(city.demand.jobsPerHundred)"), ("city.read('leaving')", "0"),
            ("city.read('ordinance:\(levelled)')", "true"), ("city.read('ordinance:\(plain)')", "false"),
            ("city.read('level:\(levelled)')", "base"), ("city.read('level:\(plain)')", "nil"),
            ("city.read('count:SmallBuilding')", "2"), ("city.read('count:solar-panel')", "2"), ("city.read('count:tpaw-warehouse')", "0"),
            ("city.read('count:ZoneResidential')", "2"), ("city.read('count:FireStation')", "1"), ("city.read('count:Hospital')", "0"),
            ("city.read('count:Road')", "3"), ("city.read('count:PowerLine')", "3"),
            ("city.tile(0, 0).ground", "grass"), ("city.tile(0, 0).what", "nil"), ("city.tile(-1, 0)", "nil"), ("city.tile(120, 0)", "nil"),
            ("city.tile(40, 10).what", "Road"), ("city.tile(40, 10).crosses", "PowerLine"), ("city.tile(40, 9).what", "PowerLine"),
            ("city.tile(20, 10).what", "ZoneResidential"), ("city.tile(20, 10).x", "21"), ("city.tile(20, 10).y", "11"), ("city.tile(20, 10).level", "0"),
            ("city.tile(20, 10).powered", "false"), ("city.tile(10, 10).type", "solar-panel"), ("city.tile(10, 10).powered", "true"),
        ]
        #expect(try Self.reads(city, expected.map(\.0)) == expected.map(\.1))
        let topics = RatingTopic.allCases.map { ("city.read('rating:\($0.rawValue)')", "\(city.ratingPoints(on: $0))") }
        #expect(try Self.reads(city, topics.map(\.0)) == topics.map(\.1))
    }

    /// Everything an order can build has a word to count and tell it by, and every kind of tile can be told of.
    @Test func theWordsForWhatsBuiltAreTheOrders() {
        for action in BuildAction.allCases where action != .bulldoze { #expect(BuiltKind(rawValue: action.fileName) != nil, "\(action)") }
        for action in BuildAction.allCases where action.use != .none {
            #expect(BuiltKind.on(action.use, hasType: action.namesBuilding)?.what.rawValue == action.fileName, "\(action)")
        }
    }

    @Test func aTileTellsOfItsHazard() throws {
        let city = Self.city(["ear"])
        city.hazards.ignite(5, 5)
        city.hazards.flood(6, 5)
        city.hazards.contaminate(7, 5)
        let hazards = (4...7).map { "city.tile(\($0), 5).hazard" }
        #expect(try Self.reads(city, hazards) == ["nil", "fire", "flood", "radiation"])
    }

    @Test(arguments: ["rating:charm", "ordinance:none", "level:none", "count:Castle", "count:", "rating", ":", "Name"]) func whatIsntThereCantBeRead(name: String) throws {
        #expect(try Self.reads(Self.city(["ear"]), ["pcall(city.read, '\(name)')"]) == ["false"])
    }

    @Test func scriptsHearTheCityOpenBeforeAnythingElse() throws {
        let city = Self.city(["ear", "deaf"]), notes = Notes()
        let first = Self.run(city, [Self.script("ear", Self.builder), Self.script("deaf", "memory = 1")], months: 0, notes)
        #expect(city.scriptMemories.isEmpty, "not until whoever made them is ready")
        #expect(city.perform(.build(BuildStroke(.fireStation, 10, 10))).wasTaken)
        first.catchUp()
        first.catchUp()
        #expect(try Self.heard(city) == ["open month=1 year=1950", "built count=1 what=FireStation x=10 y=10"])
        let again = Self.run(city, [Self.script("ear", Self.builder)], months: 0, notes)
        again.catchUp()
        #expect(try Self.heard(city).last == "open month=1 year=1950" && notes.stopped.isEmpty)
        // One that doesn't listen for it leaves a city that's only been opened as it was.
        let quiet = Self.city(["deaf"])
        Self.run(quiet, [Self.script("deaf", "memory = 1")], months: 0, notes).catchUp()
        #expect(quiet.scriptMemories.isEmpty)
        withExtendedLifetime(first) {}
    }

    @Test func scriptsHearWhatsBuiltBulldozedAndLost() throws {
        let city = Self.city(["ear"]), notes = Notes()
        #expect(city.perform(.unlock("Stadium")) == .done)
        let scripts = Self.run(city, [Self.script("ear", Self.builder)], months: 0, notes)
        var homes = BuildStroke(.zoneResidential, 24, 11), farm = BuildStroke(.smallBuilding, 10, 10, type: CityDefinitions.solarPanel), sweep = BuildStroke(.bulldoze, 8, 8)
        homes.drag(to: 21, 11)
        farm.drag(to: 13, 10)
        sweep.drag(to: 30, 14)
        for command: CityCommand in [
            .build(homes), .build(BuildStroke(.road, 5, 20)), .build(farm), .undo, .redo, .build(sweep), .undo, .build(BuildStroke(.stadium, 50, 50)),
        ] { #expect(city.perform(command).wasTaken, "\(command)") }
        #expect(!city.perform(.build(BuildStroke(.stadium, 50, 50))).wasTaken)
        city.ignite(50, 50)
        city.flood(21, 11)
        // An outer tile alone isn't the building.
        city.ignite(25, 12)
        scripts.catchUp()
        let (zones, panels) = ("count=2 what=ZoneResidential x=21 y=11", "count=2 type=solar-panel what=SmallBuilding x=10 y=10")
        let heard = try Self.heard(city)
        #expect(heard == [
            "open month=1 year=1950", "built \(zones)", "built \(panels)", "bulldozed \(panels)", "built \(panels)", "bulldozed \(panels)", "bulldozed \(zones)",
            "built \(panels)", "built \(zones)", "built count=1 what=Stadium x=50 y=50", "lost what=Stadium x=50 y=50", "lost what=ZoneResidential x=21 y=11",
        ], "\(heard)")
        #expect(notes.stopped.isEmpty)
    }

    /// The same whether it's played on or saved and opened again along the way.
    @Test func scriptsHearAMilestoneOnceAndABlackoutWhileItLasts() throws {
        let source = """
            memory = memory or { people = {}, dark = 0 }
            function on_milestone(it) memory.people[#memory.people + 1] = it.people end
            function on_blackout(it) memory.dark = memory.dark + 1 assert(it.unpowered > it.powered) end
            """
        let city = Self.city(["ear"]), notes = Notes()
        #expect(city.perform(.setFunds(100_000)).wasTaken)
        var road = BuildStroke(.road, 5, 20), homes = BuildStroke(.zoneResidential, 6, 18), works = BuildStroke(.zoneIndustrial, 6, 22)
        road.drag(to: 62, 20)
        homes.drag(to: 60, 18)
        works.drag(to: 60, 22)
        for stroke in [road, homes, works] { #expect(city.perform(.build(stroke)).wasTaken) }
        var scripts = Self.run(city, [Self.script("ear", source)], months: 6, notes)
        #expect(city.scriptMemories["ear"]?.contains(#"{"name":"dark","value":{"integer":5}}"#) == true, "\(city.scriptMemories)")
        #expect(city.perform(.build(BuildStroke(.coalPowerPlant, 64, 19))).wasTaken)
        city.run(steps: 3 * CityCalendar.stepsPerMonth)
        var now = city
        for _ in 0..<60 {
            now.run(steps: CityCalendar.stepsPerMonth / 2 + 1)
            now = try CitySnapshot(of: now).city(definitions: Self.definitions(["ear"])).city
            scripts = Self.run(now, [Self.script("ear", source)], months: 0, notes)
        }
        #expect(now.census.cityPopulation >= 2000 && !now.isBlackedOut && notes.stopped.isEmpty, "\(now.census.cityPopulation) \(notes.stopped)")
        let kept = try #require(now.scriptMemories["ear"])
        let told = Headlines.populationMilestones.filter { kept.contains(#"{"integer":\#($0)}"#) }
        #expect(!told.isEmpty && told.last == Headlines.populationMilestones.last { $0 <= now.census.cityPopulation }, "\(kept)")
        withExtendedLifetime(scripts) {}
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
        func scripts(_ city: CitySimulation) -> CityScripts { CityScripts(of: city, [Self.script("taxes", source)]) { _ in } }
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

    // One that writes down all it's told, but for the months and years.
    private static let listener = """
        memory = memory or {}
        local function note(what) return function(it)
          local parts = {}
          for key, value in pairs(it) do parts[#parts + 1] = key .. "=" .. tostring(value) end
          table.sort(parts)
          memory[#memory + 1] = what .. " " .. table.concat(parts, " ")
        end end
        for _, name in ipairs { "disaster", "petition", "ordinance", "offer", "deal", "contract", "money", "loan", "refused" } do _G["on_" .. name] = note(name) end
        """

    // The same for the city opening and what stands in it.
    private static let builder = listener.replacing("\"disaster\"", with: "\"open\", \"built\", \"bulldozed\", \"lost\"")

    // What it wrote down.
    private static func heard(_ city: CitySimulation, by mod: String = "ear") throws -> [String] {
        guard let saved = city.scriptMemories[mod] else { return [] }
        let lines = try JSONDecoder().decode(ScriptValue.self, from: Data(saved.utf8))
        return (1...1000).lazy.map { lines[.integer($0)] }.prefix { $0 != .nil }.compactMap { if case .string(let line) = $0 { line } else { nil } }
    }

    @Test func scriptsHearWhatHappensWithItsDetails() throws {
        let city = Self.city(["ear"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("ear", Self.listener)], months: 0, notes)
        let tpaw = try #require(city.definitions.buildings.first { $0.deal != nil }), deal = try #require(tpaw.deal)
        let ordinance = try #require(city.definitions.ordinances.first), lender = try #require(city.definitions.economy.lenders.first)
        let cut = try #require(TaxCut(from: 9, spec: deal.petition))
        let west = city.neighbours.neighbour(.west)
        let neighbour = NeighbourNews(neighbour: west, kind: .offer, deal: .citySells, power: 20, money: 300)
        var broken = neighbour, renewal = neighbour
        (broken.kind, broken.deal) = (.broken, .cityBuys)
        renewal.kind = .renewal
        let events: [(CityEvent, String?)] = [
            (.struck(.fireReported, x: 3, y: 4), nil), (.message(.fireReported), "disaster kind=Fire x=3 y=4"),
            (.message(.monsterReported), "disaster kind=Monster"), (.message(.planeCrashReported), "disaster kind=PlaneCrash"),
            (.message(.highCrime), nil), (.message(.heavyTrafficReported), nil), (.exploded(x: 1, y: 1), nil), (.earthquake, nil),
            (.petition(.taxCut(cut)), "petition from=9 id=taxCut kind=taxCut money=\(city.yearlyMoney(of: .taxCut(cut))) to=7"),
            (.petition(.ordinance(ordinance)),
             "petition id=\(ordinance.id) kind=ordinance money=\(city.yearlyMoney(of: .ordinance(ordinance))) name=\(ordinance.name)"),
            (.petition(.deal(tpaw, deal)), "petition building=\(tpaw.id) id=deal-\(tpaw.id) kind=deal money=\(tpaw.money) name=\(tpaw.name)"),
            (.deal(DealNews(building: tpaw, kind: .backedOut)), "deal building=\(tpaw.id) name=\(tpaw.name) what=backedOut"),
            (.neighbour(neighbour), "offer kind=sell money=300 name=\(west.name) power=20 renews=false side=west"),
            (.neighbour(renewal), "offer kind=sell money=300 name=\(west.name) power=20 renews=true side=west"),
            (.neighbour(broken), "deal kind=buy money=300 name=\(west.name) power=20 side=west what=broken"),
            (.contract(ContractNews(side: .east, name: "Hill Town", kind: .asked, terms: PowerTerms(.citySells, power: 300, money: 180, years: 10))),
             "contract kind=sell money=180 name=Hill Town power=300 side=east what=asked years=10"),
            (.contract(ContractNews(side: .east, name: "Hill Town", kind: .short(tiles: 20), terms: PowerTerms(.cityBuys, power: 300, money: 180, years: 10))),
             "contract arrives=20 kind=buy money=180 name=Hill Town power=300 side=east what=short years=10"),
            (.money(MoneyNews(side: .north, name: "Hill Town", amount: 50, isReceived: true)), "money money=50 name=Hill Town side=north what=received"),
            (.loan(.taken(lender)), "loan lender=\(lender.id) money=\(lender.amount) what=taken"),
            (.loan(.missed(50, fee: 5)), "loan fee=5 money=50 what=missed"), (.loan(.comesFirst), "loan what=comesFirst"),
        ]
        for (event, _) in events { city.onEvent?(event) }
        #expect(try Self.heard(city).isEmpty, "not in the middle of it")
        scripts.catchUp()
        #expect(try Self.heard(city) == events.compactMap(\.1) && notes.stopped.isEmpty)
    }

    @Test func whoeverListenedBeforeStillHears() throws {
        let city = Self.city(["ear"]), notes = Notes()
        var seen = 0
        city.onEvent = { if case .ordinance = $0 { seen += 1 } }
        let scripts = Self.run(city, [Self.script("ear", Self.listener)], months: 0, notes)
        let id = try #require(city.definitions.ordinances.first { $0.levels != nil }?.id)
        city.perform(.setOrdinance(id, enacted: true))
        scripts.catchUp()
        let heard = try Self.heard(city)
        #expect(seen == 1 && heard.count == 1 && heard[0].contains("id=\(id)") && heard[0].contains("what=enacted") && heard[0].contains("level="), "\(heard)")
        // What nobody caught up on is told after the next step.
        city.perform(.setOrdinance(id, enacted: false))
        city.tick()
        #expect(try Self.heard(city).last?.contains("what=repealed") == true)
    }

    @Test func aRealDisasterIsHeardAfterItsStep() throws {
        let city = Self.city(["ear", "aid"]), notes = Notes()
        for x in 20..<40 { city.perform(.build(BuildStroke(.zoneResidential, x, 20))) }
        let scripts = Self.run(city, [
            Self.script("ear", Self.listener), Self.script("aid", "function on_disaster() city.order('funds ' .. city.read('funds') + 777) end"),
        ], months: 0, notes)
        let before = city.treasury.funds
        #expect(city.perform(.strike(.earthquake)).wasTaken)
        scripts.catchUp()
        let struck = try Self.heard(city)
        #expect(struck.contains { $0.hasPrefix("disaster kind=Earthquake") })
        #expect(city.treasury.funds == before + 777 * struck.count && notes.stopped.isEmpty)
    }

    @Test func aScriptIsToldWhatItWasRefusedOnce() throws {
        let city = Self.city(["ear", "stubborn"]), notes = Notes()
        let scripts = Self.run(city, [
            Self.script("ear", Self.listener),
            Self.script("stubborn", """
                memory = {}
                function on_month() city.order('tax 99') city.order('run 5') city.order('tax 4') end
                function on_refused(no) memory[#memory + 1] = no.order .. ': ' .. no.reason city.order('tax 98') end
                """),
        ], months: 2, notes)
        #expect(try Self.heard(city, by: "stubborn") == ["tax 99: taxRateOutOfRange", "run 5: notHere"] && city.budget.taxRate == 4)
        #expect(try Self.heard(city).isEmpty, "only its own")
        #expect(notes.stopped.isEmpty && notes.log.count == 4 && notes.log.last?.contains("'tax 98'") == true)
        withExtendedLifetime(scripts) {}
    }

    @Test func aRunGoesToWhoeverHasTheClock() {
        let city = Self.city(["hasty"])
        var asked: [Int] = []
        let scripts = CityScripts(
            of: city, [Self.script("hasty", "function on_month() city.order('run 5') end")],
            onRun: { months in
                asked.append(months)
                return nil
            }, onNews: { _ in })
        city.run(steps: 2 * CityCalendar.stepsPerMonth)
        #expect(asked == [5])
        withExtendedLifetime(scripts) {}
    }

    /// Scripts that set each other off are stopped, and the city goes on.
    @Test(arguments: [
        ["function on_ordinance(it) if it.what == 'enacted' then city.order('ordinance ID off') else city.order('ordinance ID on') end end"],
        ["function on_ordinance(it) city.order('ordinance ID off') city.order('ordinance ID on') end"],
        ["function on_ordinance(it) city.order('ordinance ID off') end", "function on_ordinance(it) city.order('ordinance ID on') end"],
        ["function on_disaster() city.order('disaster Earthquake') end"],
    ])
    func scriptsCantGoOnForever(sources: [String]) throws {
        let mods = ["one", "two", "good"], city = Self.city(mods), notes = Notes()
        for x in 20..<60 { city.perform(.build(BuildStroke(.road, x, 20))) }
        let id = try #require(city.definitions.ordinances.first?.id)
        let scripts = Self.run(
            city, zip(mods, sources).map { Self.script($0, $1.replacing("ID", with: id)) } + [Self.script("good", "function on_month() memory = 1 end")], months: 0, notes)
        city.perform(.setOrdinance(id, enacted: true))
        city.perform(.strike(.earthquake))
        scripts.catchUp()
        #expect((1...sources.count).contains(notes.stopped.count) && notes.stopped.allSatisfy { $0.contains("more than 100 things in a row") }, "\(notes.stopped)")
        city.run(steps: 2 * CityCalendar.stepsPerMonth)
        #expect(scripts.failures["good"] == nil && city.scriptMemories["good"] != nil)
    }

    // MARK: Effects

    private static let fair = """
        function on_open()
          city.effect("fair", { name = "Spring Fair", money = -600, traffic = 6 / 2, commercialDemand = 5, months = 2 })
          city.effect("stay", { name = "Bunting" })
        end
        function on_month(now) print(now.month, city.read("effect:fair"), city.read("effect:stay"), city.read("effect:other")) end
        function on_over(it) print("over", it.id, it.name) city.lift("stay") end
        function on_refused(it) print("refused", it.order, it.reason) end
        """

    @Test func aScriptSetsEffectsAndHearsItsOwnEnd() throws {
        let city = Self.city(["fair", "ear"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("fair", Self.fair), Self.script("ear", "function on_over(it) print('heard', it.id) end")], months: 0, notes)
        scripts.catchUp()
        #expect(city.modEffects == [
            ModEffect(mod: "fair", id: "fair", name: "Spring Fair", money: -600, changes: [.traffic: 3, .commercialDemand: 5], months: 2),
            ModEffect(mod: "fair", id: "stay", name: "Bunting"),
        ])
        city.run(steps: 3 * CityCalendar.stepsPerMonth)
        #expect(notes.stopped.isEmpty && city.modEffects.isEmpty, "\(notes.stopped)")
        #expect(notes.log.map { $0.replacing("Fair's script: ", with: "").replacing("\t", with: " ") }.contains("over fair Spring Fair"), "\(notes.log)")
        #expect(!notes.log.contains { $0.contains("heard") || $0.contains("refused") }, "\(notes.log)")
        withExtendedLifetime(scripts) {}
    }

    @Test(arguments: [
        ("{ }", "needs a name"), ("{ name = 5 }", "name is text"), ("{ name = 'A', luck = 1 }", "has no 'luck'"), ("{ name = 'A', traffic = 1.5 }", "whole number"),
        ("{ name = 'A', months = 0 }", "months need"), ("{ name = 'A', traffic = 1000 }", "traffic needs"), ("{ name = 'A', money = 1e9 }", "money needs"), ("'A'", "table"), ("{ 'A' }", "no list"),
    ])
    func anEffectWrittenWrongIsAMistake(what: String, reason: String) throws {
        let city = Self.city(["ear"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("ear", "function on_open() city.effect('fair', \(what)) end")], months: 0, notes)
        scripts.catchUp()
        #expect(notes.stopped.count == 1 && notes.stopped[0].contains(reason) && city.modEffects.isEmpty, "\(notes.stopped)")
    }

    @Test func aScriptOnlyHasItsOwnEffects() throws {
        let city = Self.city(["fair", "ear"]), notes = Notes()
        #expect(city.perform(.setEffect(ModEffect(mod: "fair", id: "fair", name: "Fair"))) == .done)
        let scripts = Self.run(city, [Self.script("fair", ""), Self.script("ear", """
            function on_open()
              print(pcall(city.order, "lift fair fair"))
              print(pcall(city.order, "effect fair fair none 0 none Mine"))
              city.lift("fair")
            end
            function on_refused(it) print(it.reason) end
            """)], months: 0, notes)
        scripts.catchUp()
        #expect(city.modEffects.map(\.name) == ["Fair"] && notes.log.filter { $0.contains("false") }.count == 2 && notes.log.last?.hasSuffix("noEffect") == true, "\(notes.log)")
    }

    /// With its script switched off, nothing would ever end a mod's effects.
    @Test func effectsGoWithTheScript() {
        let city = Self.city(["fair", "ear"]), notes = Notes()
        for mod in ["fair", "ear"] { #expect(city.perform(.setEffect(ModEffect(mod: mod, id: "stay", name: "Stay"))) == .done) }
        var ordered: [CityCommand] = []
        let scripts = CityScripts(of: city, [AppliedMod(id: "fair", name: "Fair"), Self.script("ear", "")]) { if case .ordered(_, let command) = $0 { ordered.append(command) } }
        #expect(city.modEffects.count == 2, "not until whoever made them is ready")
        scripts.catchUp()
        scripts.catchUp()
        #expect(city.modEffects.map(\.mod) == ["ear"] && ordered == [.liftEffect("stay", of: "fair")] && notes.stopped.isEmpty)
    }

    // MARK: Speaking up

    private static let office = """
        memory = memory or { shoots = 0 }
        local function show()
          city.window {
            title = "Film Office",
            text = "Crews are in {city}.",
            figures = { { label = "Shoots", value = memory.shoots }, { label = "Fees", money = memory.shoots * 1200 }, { label = "Balance", money = -1500 }, { label = "Mood", value = "Fine" } },
            buttons = { { id = "invite", text = "Invite a Crew" }, { id = "throwOut", text = "Throw Them Out", enabled = memory.shoots > 0 } },
          }
        end
        function on_open()
          show()
          if not city.read("question:shoot") then
            city.ask("shoot", { title = "A Shoot Downtown?", buttons = { { id = "yes", text = "Let Them" }, { id = "no", text = "Turn Them Away" }, { id = "never", text = "Never Again", enabled = false } } })
          end
        end
        function on_answer(it)
          print("answered", it.id, it.answer, city.read("question:shoot"))
          if it.answer == "yes" then memory.shoots = memory.shoots + 1 city.headline("Cameras Roll Downtown") show() end
        end
        function on_press(it)
          print("pressed", it.id)
          if it.id == "throwOut" then memory.shoots = 0 city.window(nil) end
        end
        function on_refused(it) print("refused", it.order, it.reason) end
        """

    @Test func aScriptAsksAndShowsAWindow() throws {
        let city = Self.city(["office", "ear"]), notes = Notes()
        let mods = [Self.script("office", Self.office), Self.script("ear", "function on_answer() print('heard') end on_press = on_answer")]
        let scripts = Self.run(city, mods, canAsk: true, months: 0, notes)
        #expect(scripts.windows.isEmpty && scripts.questions.isEmpty, "not until whoever made them is ready")
        scripts.catchUp()
        #expect(notes.stopped.isEmpty && notes.spoken == ["office shows Film Office", "office asks A Shoot Downtown?"], "\(notes.stopped) \(notes.spoken)")
        let sheet = try #require(scripts.windows["office"])
        #expect(sheet.figures.map(\.value) == ["0", "$0", "-$1,500", "Fine"] && sheet.buttons.map(\.isEnabled) == [true, false])
        #expect(scripts.questions.map(\.id) == ["shoot"])

        // What isn't there, isn't its own, or can't be picked is refused.
        #expect(!scripts.answer("shoot", of: "ear", with: "yes") && !scripts.answer("other", of: "office", with: "yes"))
        #expect(!scripts.answer("shoot", of: "office", with: "never") && !scripts.press("throwOut", of: "office") && !scripts.press("invite", of: "ear"))
        #expect(scripts.answer("shoot", of: "office", with: "yes") && !scripts.answer("shoot", of: "office", with: "yes"), "it's answered once")
        #expect(notes.spoken.suffix(2) == ["office says Cameras Roll Downtown", "office shows Film Office"] && scripts.windows["office"]?.figures[1].value == "$1,200")
        #expect(scripts.press("invite", of: "office") && scripts.press("throwOut", of: "office") && scripts.windows.isEmpty)
        #expect(notes.log.map { $0.replacing("Office's script: ", with: "").replacing("\t", with: " ") } == ["answered shoot yes false", "pressed invite", "pressed throwOut"], "\(notes.log)")
    }

    /// A question waits through a save, and isn't told of again unless it has changed.
    @Test func aQuestionIsStillThereWhenTheCityIsOpenedAgain() throws {
        let mods = [Self.script("office", Self.office)]
        let city = Self.city(["office"]), notes = Notes()
        let first = Self.run(city, mods, canAsk: true, months: 0, notes)
        first.catchUp()
        let back = try CityFiles.read(bytes: CityFiles.bytes(city), definitions: city.definitions).city, later = Notes()
        #expect(back.modQuestions == city.modQuestions && back.modQuestions.count == 1 && back.checksum() == city.checksum())
        let scripts = Self.run(back, mods, canAsk: true, months: 0, later)
        scripts.catchUp()
        #expect(scripts.questions == first.questions && later.spoken == ["office shows Film Office"])
        #expect(scripts.answer("shoot", of: "office", with: "no") && back.modQuestions.isEmpty && later.log.count == 1)
    }

    @Test func questionsAreRefusedWhereNobodyMayAnswer() {
        let city = Self.city(["office"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("office", Self.office)], months: 0, notes)
        scripts.catchUp()
        #expect(city.modQuestions.isEmpty && scripts.windows.count == 1 && notes.stopped.isEmpty)
        #expect(notes.log.contains { $0.hasSuffix("refused\task shoot\tnotHere") }, "\(notes.log)")
    }

    @Test func aModAsksOnlySoMuchAndTakesItBack() {
        let city = Self.city(["office"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("office", """
            function on_open()
              for i = 1, 6 do city.ask("q" .. i, { title = "Question " .. i, buttons = { { id = "ok", text = "OK" } } }) end
              city.ask("q1", { title = "Changed", buttons = { { id = "ok", text = "OK" } } })
              city.withdraw("q2")
              city.withdraw("q2")
            end
            function on_refused(it) print(it.order, it.reason) end
            """)], canAsk: true, months: 0, notes)
        scripts.catchUp()
        #expect(scripts.questions.map(\.sheet.title) == ["Changed", "Question 3", "Question 4", "Question 5"] && notes.spoken.last == "office asks Changed")
        #expect(notes.log.contains { $0.hasSuffix("ask q6\ttooManyQuestions") } && notes.log.contains { $0.hasSuffix("withdraw q2\tnoQuestion") }, "\(notes.log)")
    }

    @Test func someoneTheGameKnowsCanAsk() throws {
        let city = Self.city(["office"]), notes = Notes()
        let someone = try #require(city.definitions.petitioners.first).id, advisor = try #require(city.definitions.advisors.first).id
        let scripts = Self.run(city, [Self.script("office", """
            function on_open()
              city.window { title = "One", from = "\(advisor)" }
              city.window { title = "Two", from = "nobody" }
              city.ask("a", { title = "Three", from = "\(someone)", buttons = { { id = "ok", text = "OK" } } })
              city.ask("b", { title = "Four", from = "nobody", buttons = { { id = "ok", text = "OK" } } })
            end
            function on_refused(it) print(it.order, it.reason) end
            """)], canAsk: true, months: 0, notes)
        scripts.catchUp()
        #expect(scripts.windows["office"]?.title == "One" && scripts.windows["office"]?.from == advisor && scripts.questions.map(\.sheet.from) == [someone])
        #expect(notes.log.contains { $0.hasSuffix("window\tnobodyThere") } && notes.log.contains { $0.hasSuffix("ask b\tnobodyThere") } && notes.stopped.isEmpty, "\(notes.log) \(notes.stopped)")
    }

    // MARK: A bigger script

    @Test func aScriptReadsItsSettings() {
        let city = Self.city(["office"], settings: ["tweets": "off", "loud": "on", "pace": "few"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("office", """
            function on_open()
              print(city.read("setting:tweets"), city.read("setting:loud"), city.read("setting:pace"), pcall(city.read, "setting:gone"))
            end
            """)], months: 0, notes)
        scripts.catchUp()
        #expect(notes.stopped.isEmpty && notes.log.count == 1 && notes.log[0].contains("false\ttrue\tfew\tfalse\t") && notes.log[0].contains("no setting 'gone'"), "\(notes.log) \(notes.stopped)")
    }

    private static func parts(_ source: String, _ parts: [String: String], _ notes: Notes) -> CityScripts {
        let scripts = run(city(["big"]), [AppliedMod(id: "big", name: "Big", script: source, scriptParts: parts)], months: 0, notes)
        scripts.catchUp()
        return scripts
    }

    @Test func aScriptIsInSeveralFiles() {
        let notes = Notes()
        withExtendedLifetime(Self.parts("""
            local milo, launches = require("people.milo"), require("launches")
            function on_open() print(milo.name, launches, require("launches"), runs, require("people.milo") == milo) end
            """, ["people.milo": "runs = (runs or 0) + 1 return { name = 'Milo' }", "launches": "runs = (runs or 0) + 1"], notes)) {}
        #expect(notes.log == ["Big's script: Milo\ttrue\ttrue\t2\ttrue"] && notes.stopped.isEmpty, "\(notes.log) \(notes.stopped)")
    }

    @Test(arguments: [
        ("require('gone')", "this mod has no file for 'gone'"),
        ("require('../milo')", "this mod has no file for '../milo'"),
        ("require(5)", "needs the name of a file"),
        ("require('people.milo')", "Big: people/milo.lua:2:"),
        ("require('unread')", "Big: unread.lua:1:"),
        ("require('a')", "needs itself"),
        ("require('forever')", "Big: forever.lua:1: too many steps"),
        ("scriptPart('a')", "script.lua:1:"),
    ])
    func aMistakeInAnyOfThemStopsItAndIsNamed(source: String, reason: String) {
        let notes = Notes()
        withExtendedLifetime(Self.parts(source, [
            "people.milo": "local a = 1\na.b.c = 2", "unread": "this isn't Lua", "a": "require('b')", "b": "require('a')", "forever": "while true do end",
        ], notes)) {}
        #expect(notes.stopped.count == 1 && notes.stopped.first?.contains(reason) == true, "\(notes.stopped)")
    }

    /// With its script stopped, nobody would hear a button.
    @Test func aStoppedScriptTakesItsWindowAndItsQuestionsWithIt() {
        let city = Self.city(["office"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("office", Self.office.replacing("print(\"pressed\", it.id)", with: "city.headline('Lost') error('oh no')"))], canAsk: true, months: 0, notes)
        scripts.catchUp()
        #expect(scripts.press("invite", of: "office") && notes.stopped.count == 1 && notes.spoken.last == "office shows nothing")
        #expect(scripts.windows.isEmpty && scripts.questions.isEmpty && !scripts.answer("shoot", of: "office", with: "yes"))
        #expect(city.modQuestions.count == 1, "it's back once the script is")
    }

    @Test(arguments: [
        ("city.headline('')", "headline needs"), ("city.headline(('x'):rep(121))", "headline needs"), ("city.headline('a\\nb')", "headline needs"),
        ("city.window('A')", "needs a table"), ("city.window { }", "title needs"), ("city.window { title = 5 }", "title is text"), ("city.window { title = 'A', colour = 'red' }", "no 'colour'"),
        ("city.window { title = 'A', 'B' }", "no list"), ("city.window { title = 'A', text = ('x\\n'):rep(9) .. 'x' }", "lines"), ("city.window { title = 'A', figures = { 5 } }", "list of tables"),
        ("city.window { title = 'A', figures = { { label = 'B' } } }", "value needs"), ("city.window { title = 'A', figures = { { label = 'B', value = 1, money = 2 } } }", "not both"),
        ("city.window { title = 'A', figures = { { label = 'B', money = 1.5 } } }", "whole number"), ("city.window { title = 'A', figures = { { label = 'B', value = {} } } }", "text or a number"),
        ("city.window { title = 'A', buttons = { { id = 'a', text = 'A' }, { id = 'a', text = 'B' } } }", "same id"), ("city.window { title = 'A', buttons = { { id = 'a b', text = 'A' } } }", "can't name a button"),
        ("city.window { title = 'A', text = ('e' .. ('\\u{301}'):rep(10)):rep(300) }", "bytes"),
        ("city.ask('q', { title = 'A' })", "answer"), ("city.ask('q', { title = 'A', buttons = { { id = 'a', text = 'A', enabled = false } } })", "answer"),
        ("city.ask('no good', { title = 'A', buttons = { { id = 'a', text = 'A' } } })", "can't name a question"),
    ])
    func whatsWrittenWrongIsAMistake(line: String, reason: String) {
        let city = Self.city(["ear"]), notes = Notes()
        let scripts = Self.run(city, [Self.script("ear", "function on_open() \(line) end")], canAsk: true, months: 0, notes)
        scripts.catchUp()
        #expect(notes.stopped.count == 1 && notes.stopped[0].contains(reason) && notes.spoken.isEmpty && city.modQuestions.isEmpty, "\(notes.stopped)")
    }
}
