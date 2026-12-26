import Testing

@testable import CityLimitsCore

struct UndoTests {
    private static func stroke(_ action: BuildAction, _ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) -> CityCommand {
        var stroke = BuildStroke(action, x1, y1)
        stroke.drag(to: x2, y2)
        return .build(stroke)
    }

    // A town that has run a while, so its roads are busy and its zones have grown.
    private static func town() -> CitySimulation {
        let city = SimulationParityTests.scriptedTown()
        city.run(steps: 2 * CityCalendar.stepsPerYear)
        return city
    }

    @Test func strokesAreUndoneAndRedoneOneByOne() {
        let city = Self.town()
        #expect(city.traffic.levels.contains { $0 != .none })
        var checksums = [city.checksum()]
        // The first clears the whole map, busy roads and grown zones with it.
        for command in [Self.stroke(.bulldoze, 0, 0, city.map.width - 1, city.map.height - 1), Self.stroke(.park, 8, 22, 12, 24), Self.stroke(.road, 45, 2, 45, 34)] {
            #expect(city.perform(command).wasTaken, "\(command.line)")
            checksums.append(city.checksum())
        }
        #expect(Set(checksums).count == 4)
        for expected in checksums.dropLast().reversed() {
            #expect(city.perform(.undo).wasTaken)
            #expect(city.checksum() == expected)
        }
        #expect(city.perform(.undo) == .refused(.nothingToUndo))
        for expected in checksums.dropFirst() {
            #expect(city.perform(.redo).wasTaken)
            #expect(city.checksum() == expected)
        }
        #expect(city.perform(.redo) == .refused(.nothingToRedo))
    }

    /// An undone stroke leaves no trace: the city goes on as one where it was never made.
    @Test func aCityGoesOnAsIfTheStrokeWasNeverMade() {
        let (city, untouched) = (Self.town(), Self.town())
        #expect(city.perform(Self.stroke(.bulldoze, 0, 0, 30, 30)).wasTaken)
        #expect(city.perform(.undo).wasTaken)
        for each in [city, untouched] { each.run(steps: CityCalendar.stepsPerYear) }
        #expect(city.checksum() == untouched.checksum())
    }

    @Test func onceTimeMovesThereIsNothingToUndoOrRedo() {
        let city = Self.town()
        for undoes in [false, true] {
            #expect(city.perform(Self.stroke(.park, 8, 22, 12, 24)).wasTaken || undoes)
            if undoes { #expect(city.perform(Self.stroke(.bulldoze, 8, 22, 12, 24)).wasTaken && city.perform(.undo).wasTaken) }
            city.tick()
            #expect(city.perform(.undo) == .refused(.nothingToUndo))
            #expect(city.perform(.redo) == .refused(.nothingToRedo))
        }
    }

    @Test func aNewStrokeEndsWhatCouldBeRedone() {
        let city = Self.town()
        #expect(city.perform(Self.stroke(.bulldoze, 8, 22, 12, 24)).wasTaken && city.perform(.undo).wasTaken)
        #expect(city.perform(Self.stroke(.road, 45, 2, 45, 34)).wasTaken)
        #expect(city.perform(.redo) == .refused(.nothingToRedo))
    }

    @Test func redoingNeedsTheMoney() {
        let city = Self.town()
        #expect(city.perform(Self.stroke(.road, 45, 2, 45, 34)).wasTaken && city.perform(.undo).wasTaken)
        let funds = city.treasury.funds
        #expect(city.treasury.spend(funds))
        #expect(city.perform(.redo) == .refused(.notEnoughMoney))
        city.treasury.refund(funds)
        #expect(city.perform(.redo).wasTaken)
    }

    @Test func theHistoryHasAnEnd() {
        let city = Self.town()
        city.builder.buildsForFree = true
        for index in 0...StrokeHistory.capacity {
            #expect(city.perform(Self.stroke(index.isMultiple(of: 2) ? .bulldoze : .park, 8, 22, 12, 24)).wasTaken)
        }
        var undone = 0
        while city.perform(.undo).wasTaken { undone += 1 }
        #expect(undone == StrokeHistory.capacity)
    }

    @Test func undoReplaysFromTheLog() throws {
        let played = Self.town()
        var log = CommandLog(of: played)
        played.onCommand = { log.record($0, at: played.tickCount) }
        for command in [Self.stroke(.bulldoze, 0, 0, 30, 30), .undo, .redo, .undo, Self.stroke(.road, 45, 2, 45, 34)] {
            #expect(played.perform(command).wasTaken)
        }
        played.run(steps: 500)
        log.recordChecksum(of: played)
        try CommandLog(text: log.text()).replay(on: Self.town())
    }

    @Test func onlyACityOutsideARegionUndoes() {
        #expect(CityCommand.undo.isOfflineOnly && CityCommand.redo.isOfflineOnly)
    }
}
