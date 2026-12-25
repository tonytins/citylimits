import Foundation

/// The base game's own content: its numbers, words, art, and news, which it keeps as mods are kept,
/// a folder each in `Resources/Common`, and reads with the same code.
///
/// What a city runs on, `CityDefinitions.base`, has none of the words or art, so a mod's stand out
/// as the mod's. The game's are here, for whoever shows them.
public struct BaseGame: Sendable {
    /// The folders, in the order they're read. Something can only be changed or named by one after it.
    static let folderNames = [
        "zones", "infrastructure", "power", "services", "facilities", "economy", "ordinances", "petitioners", "advisors", "tpaw", "solar-panels", "news",
    ]
    static let readme = "README.md"

    /// The game's own, as it was installed.
    public static let bundled = BaseGame(folder: (Bundle.module.resourceURL ?? Bundle.module.bundleURL).appendingPathComponent("Common"))

    let folder: URL
    /// What a city runs on.
    let definitions: CityDefinitions
    /// When the game's news is told, and how often, without its lines.
    let ticker: ModTicker
    /// Both again, with everything the game says and how it looks.
    let told: CityDefinitions
    let toldTicker: ModTicker
    /// Why the game can't open a city, when its own files are missing or damaged.
    public let problem: String?

    init(folder: URL) {
        self.folder = folder
        var (told, toldTicker) = (CityDefinitions.engine, ModTicker.blank)
        do throws(FormatError) {
            for name in Self.folderNames {
                do throws(FormatError) {
                    let mod = folder.appendingPathComponent(name)
                    _ = try SpecFolders.readManifest(mod)
                    guard try !SpecFolders.read(mod).isEmpty else { throw FormatError("it has no spec files.") }
                    (told, toldTicker) = try SpecFolders.applying(mod, to: told, toldTicker)
                } catch {
                    throw FormatError("\(name): \(error.message)")
                }
            }
        } catch {
            (problem, self.told, self.toldTicker) = ("The game's own files in '\(folder.path)' are damaged: \(error.message)", .engine, .blank)
            (definitions, ticker) = (.engine, .blank)
            return
        }
        (problem, self.told, self.toldTicker) = (nil, told, toldTicker)
        definitions = told.withoutWords { _ in true }
        ticker = toldTicker.withoutLines
    }

    // MARK: What it says, and how it looks

    /// One of the game's advisors, with their words, their portrait, and what they think of the game's ordinances and deals.
    public func advisor(_ id: String) -> AdvisorSpec? { told.advisors.first { $0.id == id } }
    public func petitioner(_ id: String) -> PetitionerSpec? { told.petitioners.first { $0.id == id } }
    public func topic(_ id: String) -> AdvisorTopic? { told.advisorTopics.first { $0.id == id } }

    /// The game's drawings of its buildings and its advisors' portraits, by their ids.
    public var drawings: [(id: String, name: String, file: URL)] { told.buildings.compactMap { each in each.drawing.map { (each.id, each.name, URL(fileURLWithPath: $0)) } } }
    public var portraits: [(id: String, name: String, file: URL)] { told.advisors.compactMap { each in each.portrait.map { (each.id, each.name, URL(fileURLWithPath: $0)) } } }

    /// The folder of a table of the ticker's lines, for the game's text to read.
    public var newsTables: URL { folder.appendingPathComponent("news/english.dir") }

    // MARK: A copy of one of its folders

    /// Definitions with a copy of one of the game's folders applied, without the words and art the
    /// copy leaves as the game has them, so only what was changed is the copy's.
    func withoutUnchanged(_ definitions: CityDefinitions) -> CityDefinitions {
        definitions.withoutWords { change in
            switch change {
            case .words(let words, let path): words == self.words(at: path)
            case .art(let file, let path): Self.isSame(file, self.words(at: path))
            }
        }
    }

    private func words(at path: CityDefinitions.WordsPath) -> String? {
        switch path {
        case .advisor(let id, let part): advisor(id)?[keyPath: part]
        case .opinion(let id, let ordinance): advisor(id)?.opinions.first { $0.ordinance == ordinance }?.words
        case .petitioner(let id, let part): petitioner(id)?[keyPath: part]
        case .topic(let id): topic(id)?.words.map { "\($0.headline)\n\($0.advice)" }
        case .building(let id): told.building(id)?.drawing
        }
    }

    private static func isSame(_ file: String, _ game: String?) -> Bool {
        guard let game, let theirs = FileManager.default.contents(atPath: file) else { return false }
        return theirs == FileManager.default.contents(atPath: game)
    }
}

extension CityDefinitions {
    /// Where words or art are, that aren't part of what a city runs on.
    enum WordsPath {
        case advisor(String, KeyPath<AdvisorSpec, String?>)
        case opinion(String, of: String?)
        case petitioner(String, KeyPath<PetitionerSpec, String?>)
        case topic(String)
        case building(String)
    }

    enum Saying {
        case words(String, WordsPath)
        case art(String, WordsPath)
    }

    /// These without the words and art `isLeftOut` says.
    func withoutWords(_ isLeftOut: (Saying) -> Bool) -> CityDefinitions {
        var result = self
        for index in advisors.indices {
            let id = advisors[index].id
            for part in [\AdvisorSpec.role, \.introduction] {
                if let words = advisors[index][keyPath: part], isLeftOut(.words(words, .advisor(id, part))) { result.advisors[index][keyPath: part] = nil }
            }
            if let file = advisors[index].portrait, isLeftOut(.art(file, .advisor(id, \.portrait))) { result.advisors[index].portrait = nil }
            result.advisors[index].opinions.removeAll { isLeftOut(.words($0.words, .opinion(id, of: $0.ordinance))) }
        }
        for index in petitioners.indices {
            let id = petitioners[index].id
            for part in [\PetitionerSpec.group, \.plea, \.thanks, \.grumble] {
                if let words = petitioners[index][keyPath: part], isLeftOut(.words(words, .petitioner(id, part))) { result.petitioners[index][keyPath: part] = nil }
            }
            if let file = petitioners[index].portrait, isLeftOut(.art(file, .petitioner(id, \.portrait))) { result.petitioners[index].portrait = nil }
        }
        for index in advisorTopics.indices {
            if let words = advisorTopics[index].words, isLeftOut(.words("\(words.headline)\n\(words.advice)", .topic(advisorTopics[index].id))) {
                result.advisorTopics[index].words = nil
            }
        }
        for index in buildings.indices {
            if let file = buildings[index].drawing, isLeftOut(.art(file, .building(buildings[index].id))) { result.buildings[index].drawing = nil }
        }
        return result
    }

    /// What the engine itself has, before the game's files say what any of it costs or does. A city
    /// isn't run on this: it's what the files are applied to, and all there is when they're damaged.
    static let engine = CityDefinitions(
        // How many levels and land-value classes a zone has goes by the drawings on the tile sheet.
        zones: [(TileUse.residential, 4, 4), (.commercial, 5, 4), (.industrial, 4, 2)].map { use, levels, classes in
            ZoneSpec(
                id: id(of: use), use: use, name: id(of: use), price: 0, populations: Array(repeating: 0, count: levels), valueClasses: classes, houses: 0,
                tripsTo: [use])
        },
        plants: [TileUse.coalPowerPlant, .nuclearPowerPlant].map { PlantSpec(id: id(of: $0), use: $0, name: id(of: $0), price: 0, capacity: 1) },
        services: [TileUse.fireStation, .policeStation].map { ServiceSpec(id: id(of: $0), use: $0, name: id(of: $0), price: 0, upkeep: 0) },
        facilities: [TileUse.stadium, .seaport, .airport].map { FacilitySpec(id: id(of: $0), use: $0, name: id(of: $0), price: 0, demandCap: 0, pollution: 0) },
        infrastructure: InfrastructureSpec(
            road: 0, bridge: 0, rail: 0, tunnel: 0, powerLine: 0, underwaterPowerLine: 0, park: 0, bulldozer: 0, clearing: 0),
        economy: EconomySpec(
            startingFunds: 0, taxRate: 0, lenders: ["acorn", "burrow", "hoard"].map { LenderSpec(id: $0, name: $0, amount: 1, interest: 0, years: 1) }),
        ordinances: [])

    private static func id(of use: TileUse) -> String { SpecFormat.id(of: use) ?? "\(use)" }
}
