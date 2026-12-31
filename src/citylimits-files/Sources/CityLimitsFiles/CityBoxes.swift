/// The boxes a city's file holds, what each is called, and its fields. None is critical: a city
/// opens without any of them, as a plain Micropolis city does. A box with nothing to say isn't
/// written. None holds a disaster under way, since a city isn't saved during one.
public enum CityBoxes {
    /// What the city is: its name, the seed its map grew from, the year it was founded, which city it
    /// is, the mods it was played with, and what its mayor is called.
    public static let city = BoxShape("CITY", "city", fields: BoxFields.city)
    /// The budget beyond the tax rate and the three funding levels, which the Micropolis city holds,
    /// and the ordinances.
    public static let budget = BoxShape("BUDG", "budget", fields: BoxFields.budget)
    /// The neighbours' deals, and what there is between it and a region's cities next door.
    public static let neighbours = BoxShape("NBRS", "neighbours", fields: BoxFields.neighbours)
    /// The challenge it's played as.
    public static let challenge = BoxShape("CHAL", "challenge", fields: BoxFields.challenge)
    /// The zones of a type beyond their core zone, which the map holds them as, each type with
    /// its zones' centres as x and y in turn.
    public static let zoneTypes = BoxShape("ZTYP", "zoneTypes", fields: [("types", .list(.group(BoxFields.zoneType, sameBy: ["id", "core"])))])
    /// The definitions' buildings, which the map holds as hospitals, each kind with its centres as x
    /// and y in turn, and the ones whose deal was turned down.
    public static let buildings = BoxShape("BLDG", "buildings", fields: [
        ("kinds", .list(.group(BoxFields.building, sameBy: ["id", "core"]))), ("turnedDown", .added(.list(.string), default: .array([]))),
    ])
    /// What residents make of the mayor, and what they still hold against them, in tenths of a point.
    public static let rating = BoxShape("RATE", "rating", fields: [("value", .int32), ("petitions", .int32), ("deals", .int32), ("loans", .int32), ("lowest", .added(.optional(.int32), default: .null))])
    /// What the city has unlocked, by name, and how many months in a row it has met what the rest need.
    public static let unlocks = BoxShape("UNLK", "unlocks", fields: [("earned", .list(.string)), ("months", .list(.group(BoxFields.unlock, sameBy: ["name"])))])
    /// The mods the city has used, the ids of what each adds, and what its script remembers and has asked, so a mod
    /// that's missing can be named, and what it left taken out.
    public static let mods = BoxShape("USED", "usedMods", fields: [("mods", .list(.group(BoxFields.usedMod, sameBy: ["id"])))])
    /// Where the simulation had got to, so the city runs on step for step. Without it, what it
    /// holds is worked out again.
    public static let resume = BoxShape("RSME", "resume", fields: BoxFields.resume)

    public static let all = [city, budget, neighbours, challenge, zoneTypes, buildings, rating, unlocks, mods, resume]

    /// The challenge a `.scn` is, as the XML a test script is written in. The rest of the file is
    /// the city it starts from, so the XML doesn't say. Critical: without it, it's only a city.
    public static let scenario = BoxShape("SCEN", "scenario", isCritical: true, fields: [("xml", .string)])

    /// The boxes each kind of file can hold.
    public static func shapes(of kind: CityContainer.Kind) -> [BoxShape] { kind == .city ? all : [scenario] + all }

    /// The city's boxes as JSON by their names, and what this version doesn't know of: whole boxes,
    /// and the fields added to one it knows, by its name. `notes` is what the player should be told.
    public struct Contents {
        public var values: [String: JSON] = [:]
        public var unknown: [CityContainer.Box] = []
        public var newer: [String: NewerFields] = [:]
        public var notes: [String] = []
    }

    public static func read(_ file: CityContainer) throws(FormatError) -> Contents {
        var contents = Contents()
        contents.unknown = try file.unknownBoxes(knowing: Set(shapes(of: file.kind).map(\.type)))
        for shape in all {
            guard let box = file[shape.type] else { continue }
            let read = try shape.read(box)
            contents.values[shape.name] = read.value
            contents.newer[shape.name] = read.newer
        }
        let parts = contents.unknown.map(\.type) + all.filter { contents.newer[$0.name] != nil }.map(\.type)
        if !parts.isEmpty {
            contents.notes = ["A newer City Limits saved this \(file.kind.name) with more than this version uses (\(parts.joined(separator: ", "))). It's kept when you save it."]
        }
        return contents
    }
}
