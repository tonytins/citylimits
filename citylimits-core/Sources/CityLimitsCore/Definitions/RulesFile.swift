import Foundation

/// A region's rules: everything its cities run on in one file, `rules` version 1. It has every
/// value written out, the zone types, and the mods they came from, so it reads the same whatever
/// is installed where it's read. Art is named by its SHA-256 hash, and is kept beside it.
public enum RulesFile {
    public static let artExtension = "png"
    private static let hashDigits = 64

    /// Whether a name is one that art goes by here: 64 lowercase hexadecimal digits and `.png`.
    public static func isArtName(_ name: String) -> Bool {
        let parts = name.utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        return parts.count == 2 && parts[0].count == hashDigits && parts[1].elementsEqual(artExtension.utf8)
            && parts[0].allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }
}

extension CityDefinitions {
    /// These definitions as a rules file. `art` gives the name each art file goes by there, or nil
    /// to leave it out: a zone type then draws as its core zone does, a building as what it stands on,
    /// and an advisor has the game's portrait or none.
    public func rules(art: (_ path: String) -> String?) -> String {
        let types = zoneTypes.values.sorted { $0.id < $1.id }.map { type in
            let icon = type.icon.flatMap(art)
            let files = [("drawings", type.drawings.flatMap(art)), ("icon", icon), ("selectedIcon", icon == nil ? nil : type.selectedIcon.flatMap(art))]
            return XMLTag(
                "zoneType", [("id", type.id), ("on", SpecFormat.id(of: type.use))] + Self.numbers(of: type),
                children: (files.contains { $0.1 != nil } ? [XMLTag("art", files)] : []) + type.notes.tags)
        }
        let applied = mods.map { XMLTag("mod", [("id", $0.id), ("name", $0.name), ("author", $0.author), ("version", $0.version)] + $0.added.attributes) }
        let definitions = XMLTag("definitions", children: specTags(art: art).flatMap(\.entries) + types)
        return XMLTag("rules", SchemaLinks.attributes(for: "rules"), children: applied + [definitions]).document()
    }

    /// Reads a rules file, with its art in `folder`. Whether the art is there isn't looked at.
    public init(rules text: String, art folder: URL) throws(FormatError) {
        guard text.utf8.count <= SpecFormat.maxFileBytes else {
            throw FormatError("the rules are \(text.utf8.count) bytes; the most is \(SpecFormat.maxFileBytes).")
        }
        let ignored = IgnoredParts()
        var root = try XMLFields.root(XMLTag.parse(text), "rules", ignored: ignored)
        let applied = root.elements("mod")
        guard applied.count <= SpecFolders.maxMods else { throw FormatError("they name \(applied.count) mods; the most is \(SpecFolders.maxMods).") }
        // Every value is written out, so upkeep that isn't there is from before there was any, and
        // the region goes on without it.
        self = .base.withoutUpkeep
        for var mod in applied {
            let id = try mod.requiredString("id")
            guard SpecFormat.isValidId(id) else { throw FormatError("\(mod.at("id")): '\(id)' needs to be lowercase letters, digits, and single hyphens.") }
            guard let name = try mod.shortText("name") else { throw FormatError("\(mod.at("name")): is required.") }
            mods.append(AppliedMod(id: id, name: name, version: try mod.shortText("version"), author: try mod.shortText("author"), added: ModAdditions(of: &mod)))
            mod.finish()
        }
        guard var definitions = try root.object("definitions") else { throw FormatError("they have no <definitions>.") }
        try apply(&definitions, folder: folder)
        root.finish()
        for art in art {
            let name = URL(fileURLWithPath: art.path).lastPathComponent
            guard RulesFile.isArtName(name), folder.file(within: name)?.path == art.path else {
                throw FormatError("\(art.owner) names art that doesn't go by its hash.")
            }
        }
        ignored.log("rules")
    }

    /// A zone's or zone type's name and numbers, as its attributes.
    static func numbers(of zone: ZoneSpec) -> [(String, String?)] {
        func words(_ numbers: [Int]) -> String { numbers.map(String.init).joined(separator: " ") }
        return [
            ("name", zone.name), ("price", "\(zone.price)"), ("populations", words(zone.populations)), ("houses", "\(zone.houses)"),
            ("trips", zone.tripsTo.compactMap(SpecFormat.id).joined(separator: " ")),
        ]
    }
}

extension CityDefinitions {
    /// These, with power plants, stadiums, ports, and parks free to keep, as in Micropolis.
    var withoutUpkeep: CityDefinitions {
        var definitions = self
        for use in plants.keys { definitions.plants[use]!.upkeep = 0 }
        for use in facilities.keys { definitions.facilities[use]!.upkeep = 0 }
        definitions.infrastructure.parkUpkeep = 0
        return definitions
    }

    /// A file of art the definitions name.
    public struct Art: Sendable {
        public var path: String
        /// The name of the zone type, the building, the advisor, or the petitioner whose it is.
        public var owner: String
        /// The grid a zone type's or a building's drawings follow, or nil for an icon or a portrait.
        public var layout: ZoneArtLayout?
    }

    /// Every file of art they name, always in the same order.
    public var art: [Art] {
        zoneTypes.values.sorted { $0.id < $1.id }.flatMap { type in
            type.artFiles.map { Art(path: $0, owner: type.name, layout: $0 == type.drawings ? ZoneArtLayout(type) : nil) }
        } + buildings.compactMap { building in building.drawing.map { Art(path: $0, owner: building.name, layout: .building) } }
            + advisors.compactMap { advisor in advisor.portrait.map { Art(path: $0, owner: advisor.name) } }
            + petitioners.compactMap { petitioner in petitioner.portrait.map { Art(path: $0, owner: petitioner.name) } }
    }
}

extension ModAdditions {
    private static let names: [(String, WritableKeyPath<ModAdditions, Set<String>> & Sendable)] = [
        ("zoneTypes", \.zoneTypes), ("buildings", \.buildings), ("ordinances", \.ordinances), ("publicServices", \.publicServices),
    ]

    /// A list of ids for each kind there are any of.
    fileprivate var attributes: [(String, String?)] {
        Self.names.map { name, kind in (name, self[keyPath: kind].isEmpty ? nil : self[keyPath: kind].sorted().joined(separator: " ")) }
    }

    // A region from before 1.0.500 doesn't say.
    fileprivate init(of mod: inout XMLFields) {
        self.init()
        for (name, kind) in Self.names { self[keyPath: kind] = Set((mod.string(name) ?? "").split(separator: " ").map(String.init)) }
    }
}

extension ZoneSpec {
    /// The paths of the art it names.
    public var artFiles: [String] { [drawings, icon, selectedIcon].compactMap { $0 } }
}
