import CityLimitsNetwork
import CityLimitsText

extension RegionRole {
    /// The icon that goes before what a person or an agent is called: a bust for anyone who plays
    /// or watches, and a robot for a program. They're characters of the game's own font, drawn from
    /// `docs/design/icons`, so they go wherever text does.
    private var icon: Character { self == .agent ? "\u{E001}" : "\u{E000}" }

    /// A line that begins with someone's name, after the icon for what they are. An icon that's in
    /// a name or in what someone said is left out, so nobody passes for what they aren't.
    func line(_ text: RegionText, _ first: String, _ second: String? = nil) -> String {
        let words = second.map { gameText.string(text, Self.withoutIcons(first), Self.withoutIcons($0)) } ?? gameText.string(text, Self.withoutIcons(first))
        return "\(icon) \(words)"
    }

    static func withoutIcons(_ text: String) -> String { text.filter { $0.unicodeScalars.allSatisfy { $0.properties.generalCategory != .privateUse } } }

    /// Something one of them said.
    func saying(_ text: String, by name: String) -> String {
        switch self {
        case .mayor: line(.said, name, text)
        case .spectator: line(.spectatorSaid, name, text)
        case .agent: line(.agentSaid, name, text)
        }
    }

    /// That one of them wants to come in.
    func waiting(_ name: String) -> String {
        switch self {
        case .mayor: line(.rowWaiting, name)
        case .spectator: line(.spectatorWaiting, name)
        case .agent: line(.agentWaiting, name)
        }
    }
}
