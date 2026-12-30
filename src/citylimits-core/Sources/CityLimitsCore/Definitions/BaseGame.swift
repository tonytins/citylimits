import CityLimitsContent
import Foundation

/// The base game's own content: its numbers, words, art, and news, which it keeps as mods are kept,
/// a folder each in `GameContent.baseGame`, and reads with the same code.
///
/// What a city runs on, `CityDefinitions.base`, has none of the words or art, so a mod's stand out
/// as the mod's. The game's are here, for whoever shows them.
public struct BaseGame: Sendable {
    /// The game's own, as it was installed.
    public static let bundled = BaseGame(folder: GameContent.bundled.baseGame)

    let folder: URL
    /// What a city runs on.
    let definitions: CityDefinitions
    /// When the game's news is told, and how often, without its lines.
    let ticker: ModTicker
    /// Both again, with everything the game says and how it looks.
    let told: CityDefinitions
    let toldTicker: ModTicker
    /// What's wrong with the game's own files, when any are missing or damaged. None of them count then: a city
    /// runs on the engine's numbers, with no ordinances, advisors, or news.
    public let problem: String?

    init(folder: URL) {
        self.folder = folder
        var (told, toldTicker) = (CityDefinitions.engine, ModTicker.blank)
        guard FileManager.default.fileExists(atPath: folder.path) else {
            (problem, self.told, self.toldTicker) = ("The game's own files are missing: '\(folder.path)' isn't there.", told, toldTicker)
            (definitions, ticker) = (told, toldTicker)
            return
        }
        do throws(FormatError) {
            for name in GameContent.baseGameFolders {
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
    public func neighbour(_ id: String) -> NeighbourSpec? { told.neighbour(id) }
    public func topic(_ id: String) -> AdvisorTopic? { told.advisorTopics.first { $0.id == id } }

    /// The game's drawings of its buildings and its advisors' portraits, by their ids.
    public var drawings: [(id: String, name: String, file: URL)] { told.buildings.compactMap { each in each.drawing.map { (each.id, each.name, URL(fileURLWithPath: $0)) } } }
    public var portraits: [(id: String, name: String, file: URL)] { told.advisors.compactMap { each in each.portrait.map { (each.id, each.name, URL(fileURLWithPath: $0)) } } }

    /// The ticker's running stories, by their names, in the order of their table.
    public var stories: [(name: String, lines: [String])] { toldTicker.storyNames.map { ($0, toldTicker.stories[$0] ?? []) } }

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
        case .aside(let id, let aside): advisor(id)?.asides.first { $0.id == aside }?.words
        case .petitioner(let id, let part): petitioner(id)?[keyPath: part]
        case .neighbour(let id, let part): neighbour(id)?[keyPath: part]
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
        case aside(String, id: String)
        case petitioner(String, KeyPath<PetitionerSpec, String?>)
        case neighbour(String, KeyPath<NeighbourSpec, String?>)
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
            result.advisors[index].asides.removeAll { isLeftOut(.words($0.words, .aside(id, id: $0.id))) }
        }
        for index in petitioners.indices {
            let id = petitioners[index].id
            for part in [\PetitionerSpec.group, \.plea, \.thanks, \.grumble] {
                if let words = petitioners[index][keyPath: part], isLeftOut(.words(words, .petitioner(id, part))) { result.petitioners[index][keyPath: part] = nil }
            }
            if let file = petitioners[index].portrait, isLeftOut(.art(file, .petitioner(id, \.portrait))) { result.petitioners[index].portrait = nil }
        }
        for index in neighbours.indices {
            let id = neighbours[index].id
            for part in [\NeighbourSpec.greeting, \.grudge] {
                if let words = neighbours[index][keyPath: part], isLeftOut(.words(words, .neighbour(id, part))) { result.neighbours[index][keyPath: part] = nil }
            }
            if let file = neighbours[index].portrait, isLeftOut(.art(file, .neighbour(id, \.portrait))) { result.neighbours[index].portrait = nil }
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

    /// What the engine itself has: Micropolis' numbers for everything it builds, which the game's files are
    /// applied to. It's what a city runs on when they're missing. The game is changed in the files, and these
    /// needn't follow.
    static let engine = CityDefinitions(
        // How many levels and land-value classes a zone has goes by the drawings on the tile sheet.
        zones: [
            ZoneSpec(
                id: "residential", use: .residential, name: "Residential zone", price: 100,
                populations: [16, 24, 32, 40], valueClasses: 4, houses: 8, tripsTo: [.commercial, .industrial]),
            ZoneSpec(
                id: "commercial", use: .commercial, name: "Commercial zone", price: 100,
                populations: [1, 2, 3, 4, 5], valueClasses: 4, houses: 0, tripsTo: [.residential, .commercial, .industrial]),
            ZoneSpec(
                id: "industrial", use: .industrial, name: "Industrial zone", price: 100,
                populations: [1, 2, 3, 4], valueClasses: 2, houses: 0, tripsTo: [.residential]),
        ],
        plants: [
            PlantSpec(id: "coal", use: .coalPowerPlant, name: "Coal power plant", price: 3000, upkeep: 60, capacity: 700),
            PlantSpec(id: "nuclear", use: .nuclearPowerPlant, name: "Nuclear power plant", price: 5000, upkeep: 100, capacity: 2000),
        ],
        services: [
            ServiceSpec(id: "fire", use: .fireStation, name: "Fire station", price: 500, upkeep: 100),
            ServiceSpec(id: "police", use: .policeStation, name: "Police station", price: 500, upkeep: 100),
        ],
        facilities: [
            FacilitySpec(
                id: "stadium", use: .stadium, name: "Stadium", price: 5000, upkeep: 50, demandCap: 500, pollution: 0,
                influences: [InfluenceSpec(effect: .landValue, strength: 20, reach: 2)]),
            FacilitySpec(
                id: "seaport", use: .seaport, name: "Seaport", price: 3000, upkeep: 50, demandCap: 70, pollution: 100,
                influences: [InfluenceSpec(effect: .landValue, strength: -20, reach: 2)]),
            FacilitySpec(
                id: "airport", use: .airport, name: "Airport", price: 10000, upkeep: 150, demandCap: 100, pollution: 100,
                influences: [InfluenceSpec(effect: .landValue, strength: -30, reach: 3)]),
        ],
        // Micropolis' roads carry no power, but a city built on ones that do would go dark.
        infrastructure: InfrastructureSpec(
            road: 10, bridge: 50, rail: 20, tunnel: 100, powerLine: 5, underwaterPowerLine: 25, park: 10, parkUpkeep: 5,
            bulldozer: 1, clearing: 1, roadCarriesPower: true, railCarriesPower: false),
        // The tax cut residents ask for is only in the files, with the rest of what they ask for.
        economy: EconomySpec(
            startingFunds: 25000, taxRate: 7,
            lenders: [
                LenderSpec(id: "acorn", name: "Acorn Savings", amount: 1000, interest: 20, years: 10),
                LenderSpec(id: "burrow", name: "Burrow & Sons", amount: 2500, interest: 20, years: 10),
                LenderSpec(id: "hoard", name: "Hoard Capital", amount: 5000, interest: 20, years: 10),
            ]),
        ordinances: [])
}
