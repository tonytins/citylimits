import Testing
@testable import CityLimitsCore

@Suite struct PathFieldTests {
    // A grid drawn in text: `#` can't be entered, and `G` is a goal.
    private static func field(_ rows: [String], diagonals: Bool = true) -> PathField {
        let grid = rows.map(Array.init)
        var goals: [(x: Int, y: Int)] = []
        for (y, row) in grid.enumerated() { for (x, tile) in row.enumerated() where tile == "G" { goals.append((x, y)) } }
        return PathField(width: grid[0].count, height: grid.count, to: goals) { x, y, way in
            guard grid[y][x] != "#", grid[y + way.dy][x + way.dx] != "#", diagonals || !way.isDiagonal else { return nil }
            return way.isDiagonal ? 3 : 2
        }
    }

    @Test func itGoesRoundWhatsInTheWay() {
        let field = Self.field([
            "..#..",
            "..#.G",
            ".....",
        ], diagonals: false)
        #expect(field.cost(from: 1, 1) == 10)
        #expect(field.path(from: 1, 1, facing: .north, most: 99).map { [$0.x, $0.y] } == [[1, 2], [2, 2], [3, 2], [4, 2], [4, 1]])
        #expect(field.path(from: 1, 1, facing: .north, most: 2).count == 2)
    }

    @Test func itMakesForTheNearestGoal() {
        let field = Self.field(["G....G"])
        #expect((0..<6).map { field.cost(from: $0, 0) } == [0, 2, 4, 4, 2, 0])
        #expect(field.step(from: 2, 0, facing: .east) == .west)
        #expect(field.step(from: 3, 0, facing: .west) == .east)
        #expect(field.step(from: 0, 0, facing: .east) == nil)
    }

    @Test func ofTwoWaysAsGoodItGoesStraightOn() {
        let field = Self.field(["....", "....", "...G"], diagonals: false)
        #expect(field.step(from: 0, 0, facing: .east) == .east)
        #expect(field.step(from: 0, 0, facing: .south) == .south)
    }

    @Test func thereMayBeNoWay() {
        let walled = Self.field([".#G"]), empty = Self.field(["..."])
        for field in [walled, empty] {
            #expect(field.cost(from: 0, 0) == nil)
            #expect(field.step(from: 0, 0, facing: .east) == nil)
            #expect(field.path(from: 0, 0, facing: .east, most: 9).isEmpty)
        }
        #expect(walled.cost(from: -1, 0) == nil && walled.cost(from: 3, 0) == nil)
        #expect(PathField(width: 2, height: 2, to: [(5, 5), (-1, 0)]) { _, _, _ in 1 }.cost(from: 0, 0) == nil)
    }

    @Test func aStepMayCostMoreOneWayThanBack() {
        // A one-way street: only east.
        let field = PathField(width: 4, height: 1, to: [(1, 0)]) { _, _, way in way == .east ? 1 : nil }
        #expect((0..<4).map { field.cost(from: $0, 0) } == [1, 0, nil, nil])
    }

    @Test func theWaysTurnRound() {
        for way in Way.allCases {
            #expect((way.opposite.dx, way.opposite.dy) == (-way.dx, -way.dy))
            #expect(way.turn(to: way.opposite) == 4 && way.turn(to: way) == 0)
        }
        #expect(Way.north.turn(to: .northWest) == 1)
    }
}
