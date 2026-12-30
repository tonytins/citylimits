import Foundation
import Testing

@testable import CityLimitsCore

private func stroke(_ action: BuildAction, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int, type: String? = nil) -> BuildStroke {
    var stroke = BuildStroke(action, x1, y1, type: type)
    stroke.drag(to: x2, y2)
    return stroke
}

struct CityCommandTests {
    static let commands: [(CityCommand, String)] = [
        (.borrow("acorn"), "borrow acorn"), (.payOff("acorn"), "payoff acorn"),
        (.build(stroke(.road, 2, 10, 61, 10)), "build Road 2 10 61 10"),
        (.build(stroke(.zoneResidential, -1, 4, 9, 4, type: "row-houses")), "build ZoneResidential -1 4 9 4 row-houses"),
        (.undo, "undo"), (.redo, "redo"),
        (.setFunds(-20_000), "funds -20000"), (.setRating(-60), "rating -60"), (.strike(.planeCrash), "disaster PlaneCrash"), (.unlock("clock-tower"), "unlock clock-tower"), (.setAutoRenew(true), "autorenew true"),
        (.setTaxRate(9), "tax 9"), (.cutTax(to: 8), "taxcut 8"),
        (.setFunding(roads: 100, fire: 0, police: 50), "funding 100 0 50"),
        (.setPublicServiceFunding("night-school", 60), "funding night-school 60"),
        (.setOrdinance("smoke-detectors", enacted: true), "ordinance smoke-detectors on"),
        (.setOrdinance("smoke-detectors", enacted: false), "ordinance smoke-detectors off"),
        (.setOrdinanceLevel("bikeLanes", "protected"), "level bikeLanes protected"),
        (.declinePetition("smokeDetectors"), "petition smokeDetectors decline"), (.allowPetition("smokeDetectors"), "petition smokeDetectors allow"),
        (.acceptOffer, "offer accept"),
        (.declineOffer, "offer decline"),
        (.makeDeal(.south, .citySells, power: 150), "deal south sell 150"),
        (.withdrawOffer, "offer withdraw"),
        (.breakDeal(.west), "breakdeal west"),
        (.rename("New  Port Town"), "rename New  Port Town"),
        // A name that starts with a combining mark, which joins the space before it.
        (.rename("\u{301}abc"), "rename \u{301}abc"),
        (.setMayor("Ann  Lee"), "mayor Ann  Lee"), (.setMayor(nil), "mayor"),
        (.removeMod("education"), "removemod education"), (.removeMod(MissingMod.unknownID), "removemod ?"),
        (.setDisasters([]), "disasters none"),
        (.setDisasters([.monster, .fire]), "disasters Fire Monster"),
        (.setNextDoor(.east, CityNextDoor(name: "New  Port Town", people: 19_660, joined: [.power, .road])), "nextdoor east 19660 road,power New  Port Town"),
        (.setNextDoor(.north, CityNextDoor(name: "none", people: 0, joined: [])), "nextdoor north 0 none none"),
        (.setNextDoor(.west, nil), "nextdoor west none"),
        (.sendMoney(.east, total: 5000), "send east 5000"),
        (.receiveMoney(.west, total: 0), "receive west 0"),
        (.power(.east, .offer(PowerTerms(.cityBuys, power: 300, money: 180, years: 10))), "power east offer buy 300 180 10"),
        (.power(.east, .accept(PowerTerms(.citySells, power: 300, money: 0, years: 1))), "power east accept sell 300 0 1"),
        (.power(.east, .withdraw), "power east withdraw"), (.power(.north, .decline), "power north decline"),
        (.power(.east, .asked(nil)), "power east asked none"), (.power(.east, .declined), "power east declined"),
        (.power(.east, .asked(PowerTerms(.citySells, power: 1, money: 2, years: 3))), "power east asked sell 1 2 3"),
        (.power(.west, .agreed(4, PowerTerms(.citySells, power: 1, money: 2, years: 3))), "power west agreed 4 sell 1 2 3"),
        (.power(.west, .broken(4)), "power west broken 4"), (.power(.west, .bill(month: 11, tiles: 250)), "power west bill 11 250"),
        (.power(.west, .supply(tiles: 250, paid: 99)), "power west supply 250 99"),
    ]

    @Test(arguments: commands)
    func aCommandReadsBackFromItsLine(command: CityCommand, line: String) throws {
        #expect(command.line == line)
        #expect(try CityCommand(line: line) == command)
    }

    @Test(arguments: [
        "", " ", "tax", "tax ", "tax 7 8", "tax  7", "tax seven", "undo 2", "redo all", "tax 99999999999999999999", "TAX 7", "build", "build Road 1 2 3",
        "build Castle 1 2 3 4", "build Road 1 2 3 x", "build Road 1 2 3 4 row-houses", "build ZoneResidential 1 2 3 4 a b",
        "funding 1 2", "funding a", "funding a b", "funding A 5", "funding a 1 2 3", "ordinance a", "ordinance a yes", "level", "level a", "level a b c", "petition", "petition a", "petition a maybe", "petition a decline now", "taxcut", "taxcut low", "offer", "offer take", "breakdeal up", "rename", "rename ",
        "rename abcdefghijklmnopqrstuvwxyz0123456789", "rename a\tb", "mayor ", "mayor a\tb", "mayor abcdefghijklmnopqrstuvwxyz0123456789", "removemod", "removemod a b", "disasters", "disasters none Fire", "disasters Locusts", "quit",
        "nextdoor", "nextdoor up none", "nextdoor east", "nextdoor east 5 none", "nextdoor east 5 none ", "nextdoor east -1 none Hill",
        "nextdoor east 99999999999 none Hill", "nextdoor east 5 road,road Hill", "nextdoor east 5 road, Hill", "nextdoor east 5 path Hill",
        "send", "send east", "send up 5", "send east 5 6", "send east $5", "receive west",
        "power", "power east", "power up withdraw", "power east cheat", "power east offer", "power east offer buy 1 2", "power east offer take 1 2 3",
        "power east offer buy 1 2 3 4", "power east withdraw 5", "power east decline now", "power east agreed buy 1 2 3", "power east broken", "power east bill 1",
        "power east supply 1 2 3", "power east asked",
    ])
    func aLineThatIsNoCommandIsRefused(line: String) {
        #expect(throws: FormatError.self) { try CityCommand(line: line) }
    }

    @Test func aCityTakesWhatItCanAndTellsOfItAlone() throws {
        let city = SimulationParityTests.scriptedTown()
        var taken: [CityCommand] = []
        city.onCommand = { taken.append($0) }
        let ordinance = try #require(city.ordinances.all.first?.id)
        let wanted: [CityCommand] = [
            .setTaxRate(9), .setFunding(roads: 90, fire: 80, police: 70), .setOrdinance(ordinance, enacted: true), .rename("Port Town"),
            .setDisasters([.fire]), .build(stroke(.road, 2, 35, 20, 35)),
        ]
        for command in wanted { #expect(city.perform(command).wasTaken, "\(command.line)") }
        #expect(taken == wanted)
        #expect(city.budget.taxRate == 9 && city.budget.roadFunding == 90 && city.budget.fireFunding == 80 && city.budget.policeFunding == 70)
        #expect(city.ordinances.isEnacted(ordinance) && city.name == "Port Town" && city.randomDisasters == [.fire])
        #expect(city.map[10, 35].isRoad)
    }

    @Test(arguments: [
        (CityCommand.setTaxRate(-1), CommandRefusal.taxRateOutOfRange), (.setTaxRate(.max), .taxRateOutOfRange), (.cutTax(to: 5), .noPetition),
        (.undo, .nothingToUndo), (.redo, .nothingToRedo), (.removeMod("education"), .modNotMissing), (.removeMod("?"), .modNotMissing),
        (.setFunds(.max), .fundsOutOfRange), (.setFunds(.min), .fundsOutOfRange), (.setRating(101), .ratingOutOfRange), (.strike(.meltdown), .nothingToStrike), (.unlock("FireStation"), .notLocked), (.unlock("moon-base"), .notLocked),
        (.borrow("shark"), .noLender), (.payOff("acorn"), .noLoan),
        (.setFunding(roads: 100, fire: 101, police: 100), .fundingOutOfRange), (.setPublicServiceFunding("education", 50), .noService), (.setPublicServiceFunding("fire", 50), .noService), (.setOrdinance("free-cake", enacted: true), .ordinanceUnchanged),
        (.setOrdinance("smokeDetectors", enacted: false), .ordinanceUnchanged), (.setOrdinanceLevel("smokeDetectors", "loud"), .ordinanceUnchanged),
        (.setOrdinanceLevel("smokeDetectors", "base"), .ordinanceUnchanged), (.setOrdinanceLevel("free-cake", "base"), .ordinanceUnchanged), (.declinePetition("free-cake"), .noPetition), (.allowPetition("smokeDetectors"), .noPetition), (.acceptOffer, .noOffer), (.declineOffer, .noOffer), (.withdrawOffer, .noOffer),
        (.breakDeal(.north), .noDeal), (.rename("a\nb"), .badName), (.setMayor("a\nb"), .badName), (.setMayor(" "), .badName),
        (.setNextDoor(.east, CityNextDoor(name: "", people: 5, joined: [])), .badNeighbour), (.setNextDoor(.east, CityNextDoor(name: "Hill", people: -1, joined: [])), .badNeighbour),
        (.sendMoney(.east, total: 5), .noCityThere), (.receiveMoney(.east, total: -1), .badAmount), (.receiveMoney(.east, total: .max), .badAmount),
    ])
    func aRefusedCommandChangesNothing(command: CityCommand, refusal: CommandRefusal) {
        let city = SimulationParityTests.scriptedTown()
        let before = city.checksum()
        city.onCommand = { _ in Issue.record("a refused command was told of") }
        #expect(city.perform(command) == .refused(refusal))
        #expect(city.checksum() == before)
    }

    @Test(arguments: [
        stroke(.road, .min, 0, .max, 0), stroke(.bulldoze, 0, .min, 0, .max), stroke(.zoneResidential, .max, .max, .min, .min),
        stroke(.airport, .min, .min, .min, .min), stroke(.park, 0, 0, 1000, 1000), stroke(.road, -1, 5, 3, 5),
    ])
    func aStrokeOffTheMapIsRefused(stroke: BuildStroke) {
        let city = SimulationParityTests.scriptedTown()
        let before = city.checksum()
        #expect(city.perform(.build(stroke)) == .built(BuildResult(status: .refused, reason: .offTheMap)))
        #expect(city.checksum() == before)
    }
}

struct CommandLogTests {
    /// Plays a town for six years as a player might, with the log of it. Nothing here is struck by
    /// hand, so all that happens comes from the commands and the city's own dice.
    private static func play(_ city: CitySimulation) -> CommandLog {
        var log = CommandLog(of: city)
        city.onCommand = { log.record($0, at: city.tickCount) }
        defer { city.onCommand = nil }
        let played: [(steps: Int, command: CityCommand)] = [
            (0, .rename("Port Town")), (5, .setTaxRate(5)), (0, .build(stroke(.road, 45, 2, 45, 34))),
            (700, .build(stroke(.zoneResidential, 47, 15, 47, 15))), (300, .setOrdinance("smokeDetectors", enacted: true)),
            (401, .setFunding(roads: 100, fire: 100, police: 60)), (97, .build(stroke(.bulldoze, 8, 22, 12, 24))),
            (900, .setDisasters([.fire, .tornado, .earthquake])), (13, .build(stroke(.park, 8, 22, 12, 24))),
            (600, .setTaxRate(20)), (600, .setOrdinance("smokeDetectors", enacted: false)), (500, .setTaxRate(7)),
        ]
        for (steps, command) in played {
            city.run(steps: steps)
            #expect(city.perform(command).wasTaken, "\(command.line)")
            log.recordChecksum(of: city)
        }
        city.run(steps: 492)
        log.recordChecksum(of: city)
        return log
    }

    /// The scripted town played once for the tests that only read it.
    private static let town: (log: CommandLog, snapshot: CitySnapshot) = {
        let city = SimulationParityTests.scriptedTown()
        return (play(city), CitySnapshot(of: city))
    }()

    @Test func aCityReplayedFromItsLogIsTheCityThatWasPlayed() throws {
        let replayed = SimulationParityTests.scriptedTown()
        try CommandLog(text: Self.town.log.text()).replay(on: replayed)
        #expect(replayed.tickCount == 6 * CityCalendar.stepsPerYear)
        #expect(CitySnapshot(of: replayed) == Self.town.snapshot)
    }

    /// The same numbers on every machine: these were written on ARM, and CI runs on x86.
    @Test func checksumsAreTheSameOnEveryMachine() {
        #expect(Self.town.log.startChecksum.hex == "4e2ac3af7d923697")
        guard case .checksum(let end)? = Self.town.log.entries.last?.entry else {
            Issue.record("the log ends with no checksum")
            return
        }
        // It has unlocked the stadium and the seaport by then, and the rating counts, as there's a grant for it.
        #expect(end.hex == "d8fce8750904fc6f")
    }

    /// A region compares its logs with what older versions wrote, so a city that pays no upkeep for
    /// power plants and venues, and isn't paid for growing, and has nothing locked, has the checksum it had before there was any.
    @Test func aCityWithoutUpkeepHasTheChecksumItAlwaysHad() {
        let log = Self.play(SimulationParityTests.scriptedTown(definitions: .base.withoutUpkeep.withoutGrowthCash.withoutGameLocks))
        guard case .checksum(let end)? = log.entries.last?.entry else {
            Issue.record("the log ends with no checksum")
            return
        }
        #expect(end.hex == "c8c92f4ec9f035db")
    }

    @Test func aLogReadsBackFromItsText() throws {
        let log = Self.town.log
        #expect(try CommandLog(text: log.text()) == log)
    }

    /// A client that joins opens the last save and replays what came after it.
    @Test func aCityOpenedFromItsFileReplaysWhatCameAfter() throws {
        let played = SimulationParityTests.scriptedTown(fullSize: true)
        played.run(steps: 2 * CityCalendar.stepsPerYear)
        let file = try CityFiles.bytes(played)
        let log = Self.play(played)
        let joined = try CityFiles.read(bytes: file).city
        try log.replay(on: joined)
        #expect(joined.checksum() == played.checksum())
    }

    /// A deal a neighbour offered once a power line reached the edge, taken and then broken.
    @Test func dealsReplayToo() throws {
        let played = SimulationParityTests.scriptedTown(nuclear: true)
        var log = CommandLog(of: played)
        played.onCommand = { log.record($0, at: played.tickCount) }
        #expect(played.perform(.build(stroke(.powerLine, 58, 12, 63, 12))).wasTaken)
        for _ in 0..<(12 * CityCalendar.stepsPerYear) where played.neighbours.offer == nil { played.tick() }
        let side = try #require(played.neighbours.offer?.side)
        #expect(played.perform(.acceptOffer).wasTaken)
        played.run(steps: 1000)
        #expect(played.perform(.breakDeal(side)).wasTaken)
        played.run(steps: 1000)
        log.recordChecksum(of: played)
        #expect(log.entries.count == 5)
        try CommandLog(text: log.text()).replay(on: SimulationParityTests.scriptedTown(nuclear: true))
    }

    @Test func aLogHoldsWhatScriptsRemember() throws {
        let city = CitySimulation(map: TileMap(width: 120, height: 100, terrain: Array(repeating: .grass, count: 12000)), seed: 1)
        let start = CommandLog(of: city).text()
        let text = start + """
            0 memory aid {"string":"a memory b"}
            0 memory night-edition 1
            3 memory night-edition none

            """
        let log = try CommandLog(text: text)
        #expect(log.entries.dropFirst().map(\.entry) == [.memory(mod: "aid", #"{"string":"a memory b"}"#), .memory(mod: "night-edition", "1"), .memory(mod: "night-edition", nil)])
        #expect(log.text() == text && !log.isFresh)
        try log.replay(on: city)
        #expect(city.scriptMemories == ["aid": #"{"string":"a memory b"}"#])
        let sent = CommandLog.withoutMemories(Data((text + "4 rename A memory of it\n").utf8))
        #expect(String(decoding: sent, as: UTF8.self) == start + "4 rename A memory of it\n")
        #expect(CommandLog.withoutMemories(Data(start.utf8)) == Data(start.utf8))
    }

    @Test func aReplaySaysWhenACityIsNotAsItWasPlayed() throws {
        let log = Self.town.log
        func problem(_ text: String, on city: CitySimulation = SimulationParityTests.scriptedTown()) -> String? {
            do throws(FormatError) {
                try CommandLog(text: text).replay(on: city)
                return nil
            } catch { return error.message }
        }
        #expect(problem(log.text()) == nil)
        #expect(problem(log.text().replacing("5 tax 5", with: "5 tax 6")) == "By step 5, the city isn't as it was played.")
        #expect(problem(log.text().replacing("5 tax 5", with: "5 tax 50")) == "At step 5, the city refused a command it took before: tax 50")
        #expect(problem(log.text(), on: SimulationParityTests.scriptedTown(nuclear: true)) == "The city isn't the one the log begins from.")
        let started = SimulationParityTests.scriptedTown()
        started.tick()
        #expect(problem(log.text(), on: started) == "The log begins at step 0, but the city is at step 1.")
        #expect(problem(log.text() + "3 tax 5\n") == "The log goes back from step 4608 to step 3.")
        #expect(problem(log.text() + "2147483647 tax 5\n") == "The log runs over 100000 steps.")
    }

    @Test(arguments: [
        "", "citylimits-log 2\n0 checksum 0000000000000000\n", "citylimits-log 1\n", "citylimits-log 1\n0 tax 5\n",
        "citylimits-log 1\n0 checksum 12\n", "citylimits-log 1\n0 checksum +00000000000000f\n", "citylimits-log 1\n-1 checksum 0000000000000000\n",
        "citylimits-log 1\n0 checksum 0000000000000000\n\n0 tax 5\n", "citylimits-log 1\n0 checksum 0000000000000000\n99999999999999999999 tax 5\n",
        "citylimits-log 1\n0 checksum 0000000000000000\n1 quit\n",
        "citylimits-log 1\n0 checksum 0000000000000000\n1 memory aid\n", "citylimits-log 1\n0 checksum 0000000000000000\n1 memory ../x 1\n",
    ])
    func textThatIsNoLogIsRefused(text: String) {
        #expect(throws: FormatError.self) { try CommandLog(text: text) }
    }

    /// What the checksum covers is what a save keeps: a city opened from its file has the same one,
    /// after a disaster too.
    @Test(arguments: [Disaster.fire, .flood, .earthquake, .meltdown, .tornado, .monster])
    func aCityOpenedFromItsFileHasTheSameChecksum(after disaster: Disaster) throws {
        let city = SimulationParityTests.scriptedTown(nuclear: true, fullSize: true)
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        #expect(city.strike(disaster))
        var steps = 0
        while city.holdsSaving, steps < 20_000 {
            city.tick()
            steps += 1
        }
        let opened = try CityFiles.read(bytes: CityFiles.bytes(city)).city
        #expect(opened.checksum() == city.checksum())
        city.run(steps: CityCalendar.stepsPerYear)
        opened.run(steps: CityCalendar.stepsPerYear)
        #expect(opened.checksum() == city.checksum(), "a year on")
    }
}
