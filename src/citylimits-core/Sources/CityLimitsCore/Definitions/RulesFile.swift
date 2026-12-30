import Foundation

/// A region's rules: everything its cities run on in one file, `rules` version 1. It has every
/// value written out, the zone types, and the mods they came from, so it reads the same whatever
/// is installed where it's read. Art and scripts are named by their SHA-256 hashes, and kept beside it.
public enum RulesFile {
    public static let artExtension = "png"
    public static let scriptExtension = "lua"
    private static let hashDigits = 64

    /// Whether a name is one that art goes by here: 64 lowercase hexadecimal digits and `.png`.
    public static func isArtName(_ name: String) -> Bool { isHash(name, artExtension) }

    /// The same for a script, with `.lua`.
    public static func isScriptName(_ name: String) -> Bool { isHash(name, scriptExtension) }

    private static func isHash(_ name: String, _ type: String) -> Bool {
        let parts = name.utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        return parts.count == 2 && parts[0].count == hashDigits && parts[1].elementsEqual(type.utf8)
            && parts[0].allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }
}

extension CityDefinitions {
    /// These definitions as a rules file. `art` gives the name each art file goes by there, or nil
    /// to leave it out: a zone type then draws as its core zone does, a building as what it stands on,
    /// and an advisor has the game's portrait or none. `script` gives the name each mod's script goes by,
    /// or nil to leave it out.
    public func rules(art: (_ path: String) -> String?, script: (_ source: String) -> String? = { _ in nil }) -> String {
        let types = zoneTypes.values.sorted { $0.id < $1.id }.map { type in
            let icon = type.icon.flatMap(art)
            let files = [("drawings", type.drawings.flatMap(art)), ("icon", icon), ("selectedIcon", icon == nil ? nil : type.selectedIcon.flatMap(art))]
            return XMLTag(
                "zoneType", [("id", type.id), ("on", SpecFormat.id(of: type.use))] + Self.numbers(of: type),
                children: (files.contains { $0.1 != nil } ? [XMLTag("art", files)] : []) + type.notes.tags)
        }
        let applied = mods.map { XMLTag("mod", [("id", $0.id), ("name", $0.name), ("author", $0.author), ("version", $0.version), ("script", $0.script.flatMap(script))] + $0.added.attributes, children: Self.tags(of: $0, script: script)) }
        let definitions = XMLTag("definitions", children: specTags(art: art).flatMap(\.entries) + types)
        return XMLTag("rules", SchemaLinks.attributes(for: "rules"), children: applied + [definitions]).document()
    }

    /// Reads a rules file, with its art in `folder`. Whether the art is there isn't looked at. `script`
    /// gives a mod's script by its name, for whoever is to run it.
    public init(rules text: String, art folder: URL, script: (_ name: String) -> String? = { _ in nil }) throws(FormatError) {
        guard text.utf8.count <= SpecFormat.maxFileBytes else {
            throw FormatError("the rules are \(text.utf8.count) bytes; the most is \(SpecFormat.maxFileBytes).")
        }
        let ignored = IgnoredParts()
        var root = try XMLFields.root(XMLTag.parse(text), "rules", ignored: ignored)
        let applied = root.elements("mod")
        guard applied.count <= SpecFolders.maxMods else { throw FormatError("they name \(applied.count) mods; the most is \(SpecFolders.maxMods).") }
        // Every value is written out, so upkeep that isn't there is from before there was any, and
        // the region goes on without it. So does a building that isn't there.
        self = .base.withoutUpkeep
        buildings.removeAll { $0.id == Self.solarPanel }
        // What the rules lock is all that's locked: a region from before the game locked anything goes on without.
        unlocks = [:]
        // And so does one from before the rating was worth a grant.
        economy.grant = nil
        for var mod in applied {
            let id = try mod.requiredString("id")
            guard SpecFormat.isValidId(id) else { throw FormatError("\(mod.at("id")): '\(id)' needs to be lowercase letters, digits, and single hyphens.") }
            guard let name = try mod.shortText("name") else { throw FormatError("\(mod.at("name")): is required.") }
            let file = mod.string("script")
            guard file.map(RulesFile.isScriptName) != false else { throw FormatError("\(mod.at("script")): doesn't go by its hash.") }
            var applied = AppliedMod(
                id: id, name: name, version: try mod.shortText("version"), author: try mod.shortText("author"), added: ModAdditions(of: &mod), script: file.flatMap(script))
            try applied.readParts(&mod, script: script)
            mods.append(applied)
            mod.finish()
        }
        guard var definitions = try root.object("definitions") else { throw FormatError("they have no <definitions>.") }
        // In the rules' own order, as that's what picks a city's. Without any, every town deals as they all did.
        neighbours = definitions.elements("neighbour").isEmpty ? NeighbourSpec.first : []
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

    // The other files of a mod's script, and its settings.
    private static func tags(of mod: AppliedMod, script: (_ source: String) -> String?) -> [XMLTag] {
        mod.scriptParts.sorted { $0.key < $1.key }.compactMap { name, source in script(source).map { XMLTag("part", [("name", name), ("file", $0)]) } }
            + mod.settings.sorted { $0.key < $1.key }.map { XMLTag("setting", [("id", $0.key), ("value", $0.value)]) }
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
        /// The name of the zone type, the building, the advisor, the petitioner, or the neighbour whose it is.
        public var owner: String
        /// The grid a zone type's or a building's drawings follow, or nil for an icon or a portrait.
        public var layout: ZoneArtLayout?
    }

    /// Every file of art they name, always in the same order.
    public var art: [Art] {
        zoneTypes.values.sorted { $0.id < $1.id }.flatMap { type in
            type.artFiles.map { Art(path: $0, owner: type.name, layout: $0 == type.drawings ? ZoneArtLayout(type) : nil) }
        } + buildings.compactMap { building in building.drawing.map { Art(path: $0, owner: building.name, layout: .building(on: building.standsOn)) } }
            + advisors.compactMap { advisor in advisor.portrait.map { Art(path: $0, owner: advisor.name) } }
            + petitioners.compactMap { petitioner in petitioner.portrait.map { Art(path: $0, owner: petitioner.name) } }
            + neighbours.compactMap { neighbour in neighbour.portrait.map { Art(path: $0, owner: neighbour.name) } }
    }
}

extension AppliedMod {
    // One missing a part of its script plays without it, as one missing the first file does.
    fileprivate mutating func readParts(_ fields: inout XMLFields, script read: (_ name: String) -> String?) throws(FormatError) {
        let parts = fields.elements("part"), values = fields.elements("setting")
        guard parts.count <= SpecFolders.maxScriptParts, values.count <= ModSetting.mostPerMod else {
            throw FormatError("\(fields.path): has more parts or settings than a mod can.")
        }
        for var part in parts {
            let name = try part.requiredString("name"), file = try part.requiredString("file")
            guard SpecFolders.isScriptPart(name), scriptParts[name] == nil else { throw FormatError("\(part.at("name")): '\(name)' can't name a part of a script, or is there twice.") }
            guard RulesFile.isScriptName(file) else { throw FormatError("\(part.at("file")): doesn't go by its hash.") }
            part.finish()
            guard script != nil else { continue }
            if let source = read(file) { scriptParts[name] = source } else { script = nil }
        }
        if script == nil { scriptParts = [:] }
        for var value in values {
            settings[try value.requiredString("id")] = try value.requiredString("value")
            value.finish()
        }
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
