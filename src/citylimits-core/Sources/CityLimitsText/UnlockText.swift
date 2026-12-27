import CityLimitsCore

extension GameText {
    /// What an unlock takes, a line for each need and one for the months: `5,000 people or more`.
    public func words(for spec: UnlockSpec, in definitions: CityDefinitions) -> [String] {
        spec.needs.map { words(for: $0, in: definitions) } + (spec.months > 1 ? [string(MilestoneText.months, spec.months)] : [])
    }

    /// How a city stands on each line of what an unlock takes: `4,120 so far`. There's nothing to say of a need that's
    /// only so or not.
    public func standing(_ progress: UnlockProgress) -> [String] {
        progress.needs.map { each in
            let condition = each.need.condition
            guard !condition.isYesOrNo else { return "" }
            return string(condition == .population ? MilestoneText.soFar : .now, Self.figure(each.standing, for: condition))
        } + (progress.spec.months > 1 ? [string(MilestoneText.soFar, progress.months)] : [])
    }

    /// How far along a city is, in a word or two: by the months when it takes several, or else by the need that's
    /// furthest off. `40,800 of 60,000`.
    public func summary(_ progress: UnlockProgress) -> String {
        if progress.spec.months > 1 { return string(MilestoneText.monthsOf, progress.months, progress.spec.months) }
        guard let each = progress.needs.min(by: { $0.share < $1.share }), !each.need.condition.isYesOrNo else { return "" }
        let standing = Self.figure(each.standing, for: each.need.condition)
        guard case .above(let limit) = each.need.limit, each.need.condition == .population else { return string(MilestoneText.now, standing) }
        return string(MilestoneText.of, standing, NewsDesk.grouped(UnlockSpec.goal(above: limit)))
    }

    private func words(for need: UnlockSpec.Need, in definitions: CityDefinitions) -> String {
        let condition = need.condition
        let name = if case .cover(let id) = condition { string(MilestoneText.cover, definitions.publicService(id)?.name ?? id) } else { string(condition) }
        switch (need.limit, condition) {
        case (.isSo, _): return name
        case (.above(let limit), .population):
            let goal = UnlockSpec.goal(above: limit)
            return string(goal > limit ? MilestoneText.peopleAtLeast : .peopleAbove, NewsDesk.grouped(goal))
        case (.below(let limit), .population): return string(MilestoneText.peopleBelow, NewsDesk.grouped(limit))
        case (.above(let limit), _): return string(MilestoneText.above, name, Self.figure(limit, for: condition))
        case (.below(let limit), _): return string(MilestoneText.below, name, Self.figure(limit, for: condition))
        case (.among(let numbers), _): return string(MilestoneText.among, name, numbers.map { Self.figure($0, for: condition) }.joined(separator: ", "))
        }
    }

    // A number as the condition counts it: dollars, a share, or how many.
    private static func figure(_ value: Int, for condition: CityCondition) -> String {
        switch condition {
        case .funds: (value < 0 ? "-$" : "$") + NewsDesk.grouped(abs(value))
        case .taxRate, .roadFunding, .fireFunding, .policeFunding, .cover: "\(value)%"
        default: NewsDesk.grouped(value)
        }
    }

    /// Several names in one line: the only one, both, or the first and how many more.
    public func list(_ names: [String]) -> String {
        switch names.count {
        case 0, 1: names.first ?? ""
        case 2: string(MilestoneText.both, names[0], names[1])
        default: string(MilestoneText.oneAndMore, names[0], names.count - 1)
        }
    }
}
