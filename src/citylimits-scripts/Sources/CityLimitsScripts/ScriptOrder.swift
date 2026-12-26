import CityLimitsCore

/// Something a script asks for as it answers what it's told, for whoever runs the city to do.
public enum ScriptOrder: Hashable, Sendable {
    /// A command for the city, as a player or the console would give it.
    case city(CityCommand)
    /// Runs the city on by some months.
    case run(Int)
    /// Puts a line on the news ticker.
    case headline(String)
    /// Asks the mayor something, which its mod knows by its id.
    case ask(ModQuestion)
    /// Takes a question back.
    case withdraw(String)
    /// Shows this in the mod's window from now on, or takes the window away for nil.
    case window(ModSheet?)
}
