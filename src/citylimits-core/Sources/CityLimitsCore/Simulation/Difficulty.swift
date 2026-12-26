/// How hard a new city is: how much money it starts with, and nothing after that, so a city
/// doesn't keep it. The shares are Micropolis' own, and the base game's are $25,000, $12,500, and $6,250.
public enum Difficulty: Int, CaseIterable, Sendable {
    case easy, medium, hard

    /// The money a new city starts with, given what the definitions start one with.
    public func funds(from startingFunds: Int) -> Int {
        switch self {
        case .easy: startingFunds
        case .medium: startingFunds / 2
        case .hard: startingFunds / 4
        }
    }
}
