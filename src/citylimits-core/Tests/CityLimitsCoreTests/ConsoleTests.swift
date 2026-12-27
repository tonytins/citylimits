import Testing

@testable import CityLimitsCore

struct ConsoleTests {
    @Test(arguments: [
        ("help", ConsoleLine.help), (" STATUS ", .status), ("fps", .frameRate), ("clear", .clear), ("stop", .stop),
        ("testingcheats", .testingCheats(nil)), ("TestingCheats  True", .testingCheats(true)), ("testingcheats false", .testingCheats(false)),
        ("run 12", .run(months: 12)), ("Tax   9", .city(.setTaxRate(9))), ("funds -500", .city(.setFunds(-500))),
        ("disaster planecrash", .city(.strike(.planeCrash))), ("disasters fire FLOOD", .city(.setDisasters([.fire, .flood]))),
        ("rename Port Town", .city(.rename("Port Town"))), ("unlock stadium", .city(.unlock("Stadium"))), ("Unlock clock-tower", .city(.unlock("clock-tower"))), ("autorenew TRUE", .city(.setAutoRenew(true))),
    ])
    func aLineIsReadHoweverItsTyped(text: String, line: ConsoleLine) throws {
        #expect(try ConsoleLine(text) == line)
    }

    @Test(arguments: [
        "", "  ", "dance", "help me", "testingcheats yes", "testingcheats true false", "run", "run 0", "run -1", "run 1201", "run a", "run 99999999999999999999",
        "disaster", "disaster rain", "disaster fire flood", "funds", "funds lots", "rating high", "unlock", "unlock Stadium Airport", "autorenew", "autorenew maybe",
    ])
    func whatIsNoCommandIsRefused(text: String) {
        #expect(throws: FormatError.self) { try ConsoleLine(text) }
    }

    @Test func onlyWhatNoPlayCouldDoIsACheat() throws {
        for text in ["funds 5", "rating 5", "disaster fire", "run 1", "unlock stadium"] { #expect(try ConsoleLine(text).isCheat, "\(text)") }
        for text in ["tax 5", "disasters fire", "status", "testingcheats true", "stop"] { #expect(try !ConsoleLine(text).isCheat, "\(text)") }
        // A player who joins a region has none of them.
        for command in [CityCommand.setFunds(5), .setRating(5), .strike(.fire), .unlock("Stadium"), .setAutoRenew(true)] { #expect(command.isCheat && command.isHostOnly && !command.isRegionOnly) }
    }

    @Test func aCheatDoesWhatItSays() {
        let city = SimulationParityTests.scriptedTown()
        #expect(city.perform(.setFunds(-1500)) == .done && city.treasury.funds == -1500)
        #expect(city.perform(.setRating(-100)) == .done && city.rating.value == -100)
        var messages: [CityMessage] = []
        city.onEvent = { if case .message(let message) = $0 { messages.append(message) } }
        #expect(city.perform(.strike(.fire)) == .done && messages == [.fireReported])
    }

    @Test func aStrokeBeforeADisasterCantBeUndone() {
        let city = SimulationParityTests.scriptedTown()
        #expect(city.perform(.build(BuildStroke(.park, 2, 35))).wasTaken)
        #expect(city.perform(.strike(.earthquake)) == .done)
        #expect(city.perform(.undo) == .refused(.nothingToUndo))
    }

    // Looking for something to burn rolls the city's dice, which a replay wouldn't know of.
    @Test func aDisasterWithNothingToStrikeLeavesTheCityAsItWas() {
        let city = CitySimulation(map: TileMap(width: 12, height: 12, terrain: Array(repeating: .grass, count: 144)), seed: 1)
        let (checksum, random) = (city.checksum(), city.random)
        for disaster in [Disaster.fire, .flood, .meltdown, .planeCrash, .shipwreck] {
            #expect(city.perform(.strike(disaster)) == .refused(.nothingToStrike), "\(disaster)")
        }
        #expect(city.checksum() == checksum && city.random == random)
    }

    @Test func aCityThatWasCheatedInReplaysFromItsLog() throws {
        let (city, replayed) = (SimulationParityTests.scriptedTown(), SimulationParityTests.scriptedTown())
        var log = CommandLog(of: city)
        city.onCommand = { log.record($0, at: city.tickCount) }
        for command in [CityCommand.setFunds(1_000_000), .strike(.flood), .strike(.tornado), .strike(.fire), .setRating(40)] {
            city.perform(command)
            city.run(steps: 100)
        }
        log.recordChecksum(of: city)
        try CommandLog(text: log.text()).replay(on: replayed)
        #expect(CitySnapshot(of: replayed) == CitySnapshot(of: city))
    }
}
