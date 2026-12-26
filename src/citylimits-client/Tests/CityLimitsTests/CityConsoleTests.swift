@testable import CityLimitsCore
import CityLimitsText
import Testing

@testable import CityLimits

@MainActor
struct CityConsoleTests {
    private let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1)

    private func console(isAlone: Bool = true) -> CityConsole {
        CityConsole(city: city, isAlone: isAlone) { [city] command, answer in answer(city.perform(command)) }
    }

    private func text(_ key: ConsoleText) -> String { gameText.string(key) }

    @Test func cheatsWaitUntilTheyreAllowed() {
        let console = console()
        for line in ["funds 5", "rating 5", "disaster earthquake", "run 1"] {
            console.take(line)
            #expect(console.lines.last == text(.needsCheats), "\(line)")
        }
        #expect(city.treasury.funds != 5 && city.rating.value == 0 && !console.isRunning)
        console.take("testingcheats")
        #expect(console.lines.last == text(.cheatsOff))
        console.take("testingcheats true")
        console.take("funds 5")
        #expect(console.lines.suffix(3) == [text(.cheatsOn), "> funds 5", text(.done)] && city.treasury.funds == 5)
        console.take("testingcheats false")
        console.take("funds 6")
        #expect(console.lines.last == text(.needsCheats) && city.treasury.funds == 5)
    }

    @Test func whatIsntACheatNeedsNoLeave() {
        let console = console()
        console.take("tax 3")
        #expect(console.lines.last == text(.done) && city.budget.taxRate == 3)
        console.take("tax 99")
        #expect(console.lines.last == gameText.string(ConsoleText.refused, "taxRateOutOfRange"))
        console.take("dance")
        #expect(console.lines.last == "'dance' is not a command.")
        console.take("receive west 5")
        #expect(console.lines.last == text(.regionsAlone))
    }

    @Test func onlyAScriptGivesEffects() {
        let console = console()
        for line in ["effect fair rides none 0 none Rides", "lift fair rides"] {
            console.take(line)
            #expect(console.lines.last == text(.scriptsAlone), "\(line)")
        }
    }

    @Test func statusListsWhatModsHaveGoing() {
        var definitions = CityDefinitions.base
        definitions.mods = [AppliedMod(id: "fair", name: "County Fair")]
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1, definitions: definitions)
        let console = CityConsole(city: city, isAlone: true) { command, answer in answer(city.perform(command)) }
        for effect in [ModEffect(mod: "fair", id: "rides", name: "Rides", months: 6), ModEffect(mod: "fair", id: "tents", name: "Tents")] { #expect(city.perform(.setEffect(effect)) == .done) }
        console.take("status")
        #expect(console.lines.suffix(2) == ["Rides, from County Fair, months left: 6", "Tents, from County Fair, until it's lifted"])
    }

    @Test func aRunGoesOnUntilItsDoneOrStopped() {
        let console = console()
        console.take("testingcheats true")
        console.take("run 2")
        #expect(console.isRunning)
        for _ in 0..<1000 where console.isRunning { console.runOn() }
        #expect(!console.isRunning && city.tickCount == 2 * CityCalendar.stepsPerMonth)
        #expect(console.lines.last == gameText.string(ConsoleText.ran, city.date))
        console.take("run 1200")
        console.take("stop")
        #expect(!console.isRunning && console.lines.last == gameText.string(ConsoleText.stopped, city.date))
        console.take("stop")
        #expect(console.lines.last == text(.notRunning))
    }

    /// A mod's script needs no `testingcheats`, and its run doesn't cut short one that's going.
    @Test func aScriptMayRunTheCityOnAndIsHeard() {
        let console = console()
        #expect(console.run(months: 1) == nil && console.isRunning && console.lines.last == gameText.string(ConsoleText.running, 1))
        #expect(console.run(months: 5) == "alreadyRunning")
        for _ in 0..<1000 where console.isRunning { console.runOn() }
        #expect(city.tickCount == CityCalendar.stepsPerMonth && self.console(isAlone: false).run(months: 1) == "notHere")
        console.say("Thrift's script: one\ntwo")
        #expect(console.lines.suffix(2) == ["Thrift's script: one", "two"])
        for _ in 0..<600 { console.say("a\nb") }
        #expect(console.lines.count == 500 && console.lines.last == "b")
    }

    @Test func inARegionTheClockIsEveryones() {
        let console = console(isAlone: false)
        console.take("testingcheats true")
        for line in ["run 1", "undo", "mayor Ann"] {
            console.take(line)
            #expect(console.lines.last == text(.notHere), "\(line)")
        }
        console.take("rating 60")
        #expect(city.rating.value == 60)
    }

    @Test func helpListsEveryLineAndTheLogHasAnEnd() {
        let console = console()
        console.take("help")
        #expect(console.lines.count == 2 + gameText.lines(ConsoleText.help).count)
        for _ in 0..<400 { console.take("status") }
        #expect(console.lines.count == 500)
        console.take("clear")
        #expect(console.lines.isEmpty)
    }
}
