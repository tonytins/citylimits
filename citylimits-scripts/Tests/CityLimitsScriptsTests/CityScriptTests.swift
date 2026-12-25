import CityLimitsCore
import CityLimitsScripts
import Testing

struct CityScriptTests {
    private static let taxes = """
        memory = memory or { years = 0 }
        function on_year(year)
          memory.years = memory.years + 1
          if year.funds < 1000 then
            city.order("tax 9")
            city.order("funding 100 60 60")
          end
        end
        """

    @Test func aScriptAnswersWhatItsToldWithCommands() {
        let script = CityScript(name: "taxes.lua", source: Self.taxes)
        #expect(script.tell("year", ["funds": 5000]) == [])
        #expect(script.tell("year", ["funds": 500]) == [.setTaxRate(9), .setFunding(roads: 100, fire: 60, police: 60)])
        #expect(script.tell("fire") == [], "it doesn't listen for that")
        #expect(script.failure == nil && script.memory == ["years": 2])

        // Another reads what it remembered, and goes on from there.
        let again = CityScript(name: "taxes.lua", source: Self.taxes, memory: script.memory)
        #expect(again.memory == ["years": 2])
        _ = again.tell("year", ["funds": 0])
        #expect(again.memory == ["years": 3])
    }

    /// A copy of the city that's given the commands, and has no script, is the same city.
    @Test func aCityNeedsOnlyTheCommands() throws {
        func city() -> CitySimulation {
            CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 7, funds: 900)
        }
        let played = city(), script = CityScript(name: "taxes.lua", source: Self.taxes)
        var log = CommandLog(of: played)
        played.onCommand = { log.record($0, at: played.tickCount) }
        for _ in 0..<2 {
            for _ in 0..<768 { played.tick() }
            for command in script.tell("year", ["funds": .integer(played.treasury.funds)]) { played.perform(command) }
        }
        #expect(script.failure == nil && script.memory == ["years": 2])
        #expect(played.budget.taxRate == 9 && played.budget.fireFunding == 60)
        let copy = city()
        try CommandLog(text: log.text()).replay(on: copy)
        while copy.tickCount < played.tickCount { copy.tick() }
        #expect(copy.checksum() == played.checksum())
    }

    @Test(arguments: [
        ("function on_year(", "expected"),
        ("error('no thanks')", "no thanks"),
        ("while true do end", "steps"),
        ("local s = ('x'):rep(1 << 21)", "steps"),
        ("local s = ('a'):rep(50000) s:find(('a*'):rep(30) .. 'b')", "steps"),
        ("local function f() return f() + 1 end f()", "o"),
        ("city.order('tax 9')", "told of something"),
        ("io.open('/etc/passwd')", "io"),
        ("memory = { f = print }", "memory"),
        ("memory = {} memory.me = memory", "memory"),
    ])
    func oneThatCantBeReadIsStopped(source: String, reason: String) {
        let script = CityScript(name: "bad.lua", source: source + "\nfunction on_year() city.order('tax 9') end", memory: ["kept": 1])
        let failure = script.failure ?? ""
        #expect(failure.hasPrefix("bad.lua") && failure.contains(reason), "\(failure)")
        #expect(script.tell("year") == [] && script.memory == ["kept": 1])
    }

    @Test(arguments: [
        "error('oh no')", "while true do end", "city.order('tax seven')", "city.order('')", "city.order('taxes 9')", "city.order()", "city.order({})",
        "city.order('funds 5000')", "city.order('disaster Fire')", "city.order('undo')", "for i = 1, 101 do city.order('tax 8') end", "memory = print",
        "city.order('tax 8\\ntax 9')",
    ])
    func oneThatFailsIsStoppedAndNothingItAskedForIsDone(failing: String) {
        let script = CityScript(name: "bad.lua", source: """
            memory = { good = 0 }
            function on_good() memory.good = memory.good + 1 city.order('tax 9') end
            function on_bad() memory.good = -1 city.order('tax 9') \(failing) end
            """)
        #expect(script.tell("good") == [.setTaxRate(9)])
        #expect(script.tell("bad") == [])
        #expect(script.failure?.hasPrefix("bad.lua") == true, "\(script.failure ?? "")")
        #expect(script.memory == ["good": 1], "what it had before it failed")
        #expect(script.tell("good") == [], "it stays stopped")
    }

    @Test func oneThatGrowsALittleEachTimeIsStoppedToo() {
        let script = CityScript(name: "hoarder.lua", source: "local kept = {} function on_year(year) kept[year] = ('x'):rep(50000) .. year end")
        let years = (1...100).prefix { _ = script.tell("year", .integer($0)); return script.failure == nil }.count
        #expect((10..<30).contains(years) && script.failure == "hoarder.lua: not enough memory", "\(years) \(script.failure ?? "")")
    }

    @Test func oneCanCatchItsOwnMistake() {
        let script = CityScript(name: "careful.lua", source: """
            function on_year()
              local ok, why = pcall(city.order, 'tax seven')
              if not ok then memory = why city.order('tax 7') end
            end
            """)
        #expect(script.tell("year") == [.setTaxRate(7)] && script.failure == nil)
        #expect(script.memory != nil)
    }

    @Test func whatItPrintsIsHeardAndHasAnEnd() {
        var lines: [String] = []
        let script = CityScript(name: "chatty.lua", source: """
            print('hello', 7)
            function on_year() print(('x'):rep(2000)) for i = 1, 500 do print(i) end end
            """) { lines.append($0) }
        #expect(lines == ["hello\t7"])
        lines = []
        _ = script.tell("year")
        #expect(script.failure == nil && lines.count == CityScript.mostLines && lines[0].count == CityScript.longestLine && lines.last == "99")
        lines = []
        _ = script.tell("year")
        #expect(lines.count == CityScript.mostLines, "each answer has its own")
    }

    @Test func scriptsCantReachEachOther() {
        let first = CityScript(name: "a.lua", source: "shared = 1 string.rep = nil memory = 1")
        let second = CityScript(name: "b.lua", source: "memory = { shared == nil, string.rep ~= nil }")
        #expect(first.failure == nil && second.memory == [true, true])
    }
}
