/// Something about a mod that the player picks, from its `mod.xml`: a switch, or one of a few options. Only the
/// mod's script knows what it's for.
public struct ModSetting: Hashable, Sendable {
    public struct Option: Hashable, Sendable {
        public var id: String
        public var name: String

        public init(id: String, name: String) { (self.id, self.name) = (id, name) }
    }

    public static let mostPerMod = 8
    public static let optionCounts = 2...8
    /// How long its name, and an option's, may be, to fit beside each other.
    public static let maxNameLength = 32
    /// How long its description may be, to fit in two lines.
    public static let maxDescriptionLength = 120
    /// What a switch is, on or off. No option goes by either.
    public static let on = "on"
    public static let off = "off"

    public var id: String
    public var name: String
    public var description: String?
    /// What it can be. A switch has none.
    public var options: [Option] = []
    /// What it is until the player picks: `on` or `off`, or an option's id.
    public var standard: String

    public var isSwitch: Bool { options.isEmpty }

    /// Whether it can be this.
    public func allows(_ value: String) -> Bool { isSwitch ? [Self.on, Self.off].contains(value) : options.contains { $0.id == value } }

    /// What it is with the player's pick, which may be from another version of the mod.
    public func value(picked: String?) -> String { picked.flatMap { allows($0) ? $0 : nil } ?? standard }

    static func read(_ fields: inout XMLFields) throws(FormatError) -> [ModSetting] {
        var settings: [ModSetting] = []
        for var entry in fields.elements("setting") {
            let setting = try ModSetting(&entry)
            guard !settings.contains(where: { $0.id == setting.id }) else { throw FormatError("\(entry.at("id")): '\(setting.id)' is there twice.") }
            guard settings.count < mostPerMod else { throw FormatError("\(entry.path): a mod can have \(mostPerMod) settings.") }
            settings.append(setting)
        }
        return settings
    }

    private init(_ entry: inout XMLFields) throws(FormatError) {
        id = try Self.id(&entry)
        name = try Self.name(&entry)
        description = try entry.prose("description")?.trimmingWhitespace
        if let description, !(1...Self.maxDescriptionLength).contains(description.count) {
            throw FormatError("\(entry.at("description")): needs 1 to \(Self.maxDescriptionLength) characters, not \(description.count).")
        }
        standard = try entry.requiredString("default")
        for var option in entry.elements("option") {
            let read = Option(id: try Self.id(&option), name: try Self.name(&option))
            guard read.id != Self.on, read.id != Self.off, !options.contains(where: { $0.id == read.id }) else {
                throw FormatError("\(option.at("id")): '\(read.id)' is \([Self.on, Self.off].contains(read.id) ? "a switch's" : "there twice").")
            }
            option.finish()
            options.append(read)
        }
        guard isSwitch || Self.optionCounts.contains(options.count) else {
            throw FormatError("\(entry.path): has \(options.count) options; it needs \(Self.optionCounts.lowerBound) to \(Self.optionCounts.upperBound), or none for a switch.")
        }
        guard allows(standard) else {
            throw FormatError("\(entry.at("default")): '\(standard)' isn't \(isSwitch ? "on or off" : "one of its options").")
        }
        entry.finish()
    }

    private static func id(_ fields: inout XMLFields) throws(FormatError) -> String {
        let id = try fields.requiredString("id")
        guard SpecFormat.isValidOrdinanceId(id) else { throw FormatError("\(fields.at("id")): '\(id)' needs to be 1 to 64 letters and digits, starting with a letter.") }
        return id
    }

    private static func name(_ fields: inout XMLFields) throws(FormatError) -> String {
        let name = try fields.requiredString("name").trimmingWhitespace
        guard (1...maxNameLength).contains(name.count) else { throw FormatError("\(fields.at("name")): needs 1 to \(maxNameLength) characters, not \(name.count).") }
        return name
    }
}
