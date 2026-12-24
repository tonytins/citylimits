/// What a stroke did, as plain values: each tile it changed, as it was and as it became, and what
/// it cost. Undoing puts the one back and redoing the other, so neither works anything out again,
/// and the city is never copied.
struct StrokeChange: Sendable {
    struct Tile: Sendable {
        var x: Int
        var y: Int
        var before: TileState
        var after: TileState
        /// The traffic a road showed, which a tile forgets when it changes.
        var traffic: TrafficLevel
    }

    var tiles: [Tile]
    var cost: Int

    var changesRoads: Bool { tiles.contains { $0.before.carriesTrips || $0.after.carriesTrips } }
}

/// The strokes that can be undone, and those that can be redone. It holds for one step of the
/// city: once time moves, the city has grown around what was built. So it isn't saved.
struct StrokeHistory {
    static let capacity = 100

    private var step = 0
    private var done: [StrokeChange] = []
    private var undone: [StrokeChange] = []

    mutating func add(_ change: StrokeChange, at step: Int) {
        keep(only: step)
        undone.removeAll()
        if done.count == Self.capacity { done.removeFirst() }
        done.append(change)
    }

    mutating func clear() {
        done.removeAll()
        undone.removeAll()
    }

    /// The last stroke, now one to redo, or nil when there's none to undo.
    mutating func undo(at step: Int) -> StrokeChange? {
        keep(only: step)
        guard let change = done.popLast() else { return nil }
        undone.append(change)
        return change
    }

    /// What the next stroke to redo would cost, or nil when there's none.
    mutating func costToRedo(at step: Int) -> Int? {
        keep(only: step)
        return undone.last?.cost
    }

    /// The last stroke undone, now one to undo again.
    mutating func redo(at step: Int) -> StrokeChange? {
        keep(only: step)
        guard let change = undone.popLast() else { return nil }
        done.append(change)
        return change
    }

    private mutating func keep(only step: Int) {
        guard step != self.step else { return }
        self.step = step
        clear()
    }
}

extension CitySimulation {
    /// What a planned stroke is about to change.
    func change(planned plan: BuildPlan) -> StrokeChange {
        StrokeChange(
            tiles: plan.tiles.map { .init(x: $0.x, y: $0.y, before: map[$0.x, $0.y], after: $0.state, traffic: traffic.level($0.x, $0.y)) },
            cost: plan.cost)
    }

    /// Takes back the last stroke since time last moved, and gives its cost back.
    func undoStroke() -> CommandResult {
        guard let change = strokes.undo(at: tickCount) else { return .refused(.nothingToUndo) }
        treasury.refund(change.cost)
        for tile in change.tiles {
            map.setState(tile.x, tile.y, tile.before)
            traffic.levels[tile.y * map.width + tile.x] = tile.traffic
        }
        return finish(change)
    }

    /// Does the last stroke undone again, for what it cost.
    func redoStroke() -> CommandResult {
        guard let cost = strokes.costToRedo(at: tickCount) else { return .refused(.nothingToRedo) }
        guard treasury.spend(cost) else { return .refused(.notEnoughMoney) }
        guard let change = strokes.redo(at: tickCount) else { return .refused(.nothingToRedo) }
        for tile in change.tiles { map.setState(tile.x, tile.y, tile.after) }
        return finish(change)
    }

    private func finish(_ change: StrokeChange) -> CommandResult {
        if change.changesRoads { roads.markDirty() }
        return .built(BuildResult(status: .built, reason: .none, cost: change.cost, tilesChanged: change.tiles.count))
    }
}
