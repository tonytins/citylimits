/// How hard a new city is: how much money it starts with, and nothing after that, so a city
/// doesn't keep it. The shares are Micropolis' own, $20,000, $10,000, and $5,000 in the base game.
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
