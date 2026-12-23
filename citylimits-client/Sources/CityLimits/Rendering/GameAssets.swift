import CityLimitsCore
import Foundation
import Raylib

/// The images the game draws with, loaded once after the window opens and unloaded before it
/// closes. They're read from their files in the background and handed to the graphics card a few
/// at a time, so the loading screen keeps moving. A missing image is reported, and the game draws
/// without it: the map in flat colours, a tool by its label, a sprite not at all.
@MainActor
final class GameAssets {
    private(set) var tileSheet: Texture2D?
    private(set) var tower: Texture2D?
    private(set) var newsHelicopter: Texture2D?
    private var icons: [Tool: Texture2D] = [:]
    private var selectedIcons: [Tool: Texture2D] = [:]
    private var stripIcons: [String: Texture2D] = [:]
    private var portraits: [String: Texture2D] = [:]
    private var buildings: [String: Texture2D] = [:]
    private var train: [Texture2D?] = Array(repeating: nil, count: 5)
    // Micropolis' sprites: frame n of each is drawing n - 1.
    private var plane: [Texture2D?] = Array(repeating: nil, count: 11)
    private var helicopter: [Texture2D?] = Array(repeating: nil, count: 8)
    private var ship: [Texture2D?] = Array(repeating: nil, count: 8)
    private var monster: [Texture2D?] = Array(repeating: nil, count: 16)
    private var tornado: [Texture2D?] = Array(repeating: nil, count: 3)
    private var loaded: [Texture2D] = []

    /// What couldn't be loaded, for the log and the news ticker.
    private(set) var problems: [String] = []

    /// An image to load, and where it goes.
    struct Wanted {
        let file: URL
        /// What it is, to say if it can't be loaded.
        let name: String
        /// Whether it's drawn smaller than it's kept, and so needs smoothing. Pixel art stays sharp
        /// when the camera zooms.
        var isSmooth = false
        let keep: (GameAssets, Texture2D) -> Void
    }

    // As long as a frame can spare for handing images over, in seconds.
    private static let share = 0.004

    let wanted: [Wanted]
    private var handedOver = 0
    private let reading: InBackground<[Image?]>

    /// Starts reading everything from `folder`.
    init(folder: URL) {
        let wanted = Self.everything(in: folder)
        self.wanted = wanted
        let files = wanted.map { (path: $0.file.path, isSmooth: $0.isSmooth) }
        reading = InBackground { files.map { Self.read($0.path, isSmooth: $0.isSmooth) } }
    }

    // The smaller copies smoothing needs are made here too: for the tower, that's slow enough to see.
    private nonisolated static func read(_ path: String, isSmooth: Bool) -> Image? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        var image = LoadImage(path)
        if isSmooth, IsImageValid(image) { ImageMipmaps(&image) }
        return image
    }

    private static func everything(in folder: URL) -> [Wanted] {
        var wanted = [
            Wanted(file: folder.appendingPathComponent("tiles.png"), name: "The tile sheet") { $0.tileSheet = $1 },
            Wanted(file: folder.appendingPathComponent("tower.png"), name: "The main menu's tower", isSmooth: true) { $0.tower = $1 },
            Wanted(file: folder.appendingPathComponent("fnn-helicopter.png"), name: "The main menu's helicopter", isSmooth: true) { $0.newsHelicopter = $1 },
        ]
        let tools = folder.appendingPathComponent("tools")
        for tool in Tool.allCases {
            guard let icon = tool.iconName else { continue }
            wanted.append(Wanted(file: tools.appendingPathComponent("\(icon).png"), name: "The \(tool.name) tool's icon") { $0.icons[tool] = $1 })
            wanted.append(
                Wanted(file: tools.appendingPathComponent("\(icon)hi.png"), name: "The \(tool.name) tool's highlighted icon") { $0.selectedIcons[tool] = $1 })
        }
        let groups = folder.appendingPathComponent("groups")
        for name in ["query", "bulldozer", "meet", "camera", "album", "neighbours", "hosting", "data", "settings"] + ToolGroup.allCases.map(\.rawValue) {
            wanted.append(Wanted(file: groups.appendingPathComponent("\(name).png"), name: "The \(name) button's icon", isSmooth: true) { $0.stripIcons[name] = $1 })
        }
        let advisors = folder.appendingPathComponent("advisors")
        for advisor in CityDefinitions.base.advisors {
            wanted.append(Wanted(file: advisors.appendingPathComponent("\(advisor.id).png"), name: "\(advisor.name)'s portrait") { $0.portraits[advisor.id] = $1 })
        }
        let buildings = folder.appendingPathComponent("buildings")
        for building in CityDefinitions.base.buildings {
            wanted.append(Wanted(file: buildings.appendingPathComponent("\(building.id).png"), name: "The \(building.name)'s drawing") { $0.buildings[building.id] = $1 })
        }
        let sprites = folder.appendingPathComponent("sprites")
        func frames(_ prefix: String, _ name: String, _ path: ReferenceWritableKeyPath<GameAssets, [Texture2D?]>, _ count: Int) {
            for index in 0..<count {
                wanted.append(Wanted(file: sprites.appendingPathComponent("\(prefix)\(index).png"), name: "The \(name)'s drawing \(index)") { $0[keyPath: path][index] = $1 })
            }
        }
        frames("obj1-", "train", \.train, 5)
        frames("obj3-", "plane", \.plane, 11)
        frames("obj2-", "helicopter", \.helicopter, 8)
        frames("obj4-", "ship", \.ship, 8)
        frames("obj5-", "monster", \.monster, 16)
        frames("obj6-", "tornado", \.tornado, 3)
        return wanted
    }

    /// Hands over as many of the images that have been read as a frame has time for, and says
    /// whether that's all of them. Call after `InitWindow`, each frame until it's true.
    func loadMore() -> Bool {
        guard handedOver < wanted.count else { return true }
        guard let images = reading.value else { return false }
        let start = GetTime()
        repeat {
            load(wanted[handedOver], from: images[handedOver])
            handedOver += 1
        } while handedOver < wanted.count && GetTime() - start < Self.share
        return handedOver == wanted.count
    }

    private func load(_ wanted: Wanted, from image: Image?) {
        guard let image else {
            problems.append("\(wanted.name) is missing: \(wanted.file.path)")
            return
        }
        defer { UnloadImage(image) }
        let texture = IsImageValid(image) ? LoadTextureFromImage(image) : Texture2D()
        guard IsTextureValid(texture) else {
            problems.append("\(wanted.name) couldn't be loaded: \(wanted.file.path)")
            return
        }
        SetTextureFilter(texture, wanted.isSmooth ? .trilinear : .point)
        loaded.append(texture)
        wanted.keep(self, texture)
    }

    func icon(_ tool: Tool, selected: Bool) -> Texture2D? {
        selected ? selectedIcons[tool] ?? icons[tool] : icons[tool]
    }

    /// The icon of a button on the strip of tools, white, to be tinted.
    func stripIcon(_ name: String) -> Texture2D? { stripIcons[name] }

    /// An advisor's portrait, by their id.
    func portrait(_ advisor: String) -> Texture2D? { portraits[advisor] }

    /// The drawing of one of the game's own buildings, by its id, as wide as its tiles.
    func building(_ id: String) -> Texture2D? { buildings[id] }

    func trainFrame(_ frame: TrainFrame) -> Texture2D? {
        let index = switch frame {
        case .down: 0
        case .across: 1
        case .turningNorthwest: 2
        case .turningNortheast: 3
        case .tunnel: 4
        }
        return train[index]
    }

    private func frame(_ frames: [Texture2D?], _ number: Int) -> Texture2D? {
        (1...frames.count).contains(number) ? frames[number - 1] : nil
    }

    func planeFrame(_ number: Int) -> Texture2D? { frame(plane, number) }
    func helicopterFrame(_ number: Int) -> Texture2D? { frame(helicopter, number) }
    func shipFrame(_ number: Int) -> Texture2D? { frame(ship, number) }
    func monsterFrame(_ number: Int) -> Texture2D? { frame(monster, number) }
    func tornadoFrame(_ number: Int) -> Texture2D? { frame(tornado, number) }

    /// Releases every texture. Call before `CloseWindow`.
    func unload() {
        for texture in loaded { UnloadTexture(texture) }
        loaded.removeAll()
        tileSheet = nil
        tower = nil
        newsHelicopter = nil
        icons.removeAll()
        selectedIcons.removeAll()
        stripIcons.removeAll()
        portraits.removeAll()
        buildings.removeAll()
        for index in train.indices { train[index] = nil }
        plane = plane.map { _ in nil }
        helicopter = helicopter.map { _ in nil }
        ship = ship.map { _ in nil }
        monster = monster.map { _ in nil }
        tornado = tornado.map { _ in nil }
    }
}
