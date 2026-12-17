/// What someone is in a region. The host decides it with the invite, and it's what others are told.
public enum RegionRole: String, CaseIterable, Sendable {
    /// Plays a city of their own.
    case mayor
    /// Looks at every city and plays none.
    case spectator
    /// A spectator that's a program, such as an AI model's.
    case agent
}

/// What an agent may do in a region, which is its host's choice.
public enum AgentAccess: String, CaseIterable, Sendable {
    case off
    case watch
    /// Watches, and may talk.
    case chat
}
