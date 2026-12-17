import CityLimitsCore
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// One of the player's own regions, to play alone or to host.
struct OwnRegion {
    let place: HostedRegion.Place
    /// What the player goes by in it.
    let name: String

    var regionName: String { place.folder.lastPathComponent }

    /// Opens it, on a port if it's given one. It's made, moved, or brought together only once, so this
    /// can be called again after something went wrong.
    @MainActor
    func open(port: Int?, version: String, definitions: CityDefinitions) -> HostedRegion {
        let folder = place.folder
        let isDone = switch place.start {
        case .asItIs: true
        case .new: Region.folders(in: folder.deletingLastPathComponent()).contains { $0.lastPathComponent == regionName }
        case .newLand: !Region.needsNewLand(folder)
        case .together: Region.datesApart(folder) == nil
        }
        return HostedRegion(isDone ? .init(folder, .asItIs) : place, port: port, version: version, definitions: definitions)
    }
}

/// The regions in the player's Regions folder, to play alone or to host, and a place to start a
/// new one.
@MainActor
final class RegionsWindow {
    static let usualPort = 4321

    let frame: WindowFrame
    private let view = Interface.view("regions", fallbackSize: Vector2(x: 460, y: 366))
    private let regions: RegionsKeeper
    private let folder: URL
    private var folders: [URL] = []
    private var picked: URL?
    /// Where a region that needs land gets its seed.
    let land = LandWindow()
    private let confirm = ConfirmWindow()
    let mods: ChangeModsWindow
    var onPlay: ((OwnRegion) -> Void)?
    var onHost: ((OwnRegion, _ port: Int) -> Void)?

    init(regions: RegionsKeeper, folder: URL, installed: @escaping () -> (definitions: CityDefinitions, problems: [String])) {
        mods = ChangeModsWindow(installed: installed)
        (self.regions, self.folder) = (regions, folder)
        frame = WindowFrame(view: view, title: gameText.string(RegionText.regionsTitle))
    }

    func open(in windows: WindowManager) {
        folders = Region.folders(in: folder)
        picked = folders.count == 1 ? folders[0] : nil
        view.setText(regions.known.name, named: "name")
        view.setText("", named: "new")
        view.setText(String(Self.usualPort), named: "port")
        view.list(named: "regions")?.items = folders.map(\.lastPathComponent)
        view.list(named: "regions")?.selectedIndex = picked == nil ? nil : 0
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.selected(control: "regions", let index, item: _)):
                picked = folders.indices.contains(index) ? folders[index] : nil
                view.setText("", named: "new")
            case .view(.pressed(control: "mods")):
                if let picked { mods.open(for: picked, in: windows) }
            case .view(.pressed(control: "host")):
                host(in: windows)
            case .view(.pressed(control: "play")), .view(.submitted(control: "regions", text: _)):
                play(in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
                if field == "port" { host(in: windows) } else { play(in: windows) }
            default:
                break
            }
        }
    }

    private enum Reading {
        case ready(Wanted)
        case notYet(String)
    }

    private struct Wanted {
        let folder: URL
        let isNew: Bool
        let name: String
    }

    private func field(_ name: String) -> String { (view.text(named: name) ?? "").trimmingCharacters(in: .whitespaces) }

    private func read() -> Reading {
        let (name, new) = (field("name"), field("new"))
        guard CitySimulation.isValidName(name) else { return .notYet(gameText.string(RegionText.nameLength, CitySimulation.maxNameLength)) }
        if !new.isEmpty {
            // A folder is named by the rules a city's file is.
            guard let file = CityFiles.fileName(for: new) else { return .notYet(gameText.string(RegionText.needsRegion)) }
            let wanted = folder.appendingPathComponent((file as NSString).deletingPathExtension)
            guard !FileManager.default.fileExists(atPath: wanted.path) else { return .notYet(gameText.string(RegionText.regionExists, new)) }
            return .ready(Wanted(folder: wanted, isNew: true, name: name))
        }
        guard let picked else { return .notYet(gameText.string(RegionText.needsRegion)) }
        return .ready(Wanted(folder: picked, isNew: false, name: name))
    }

    // Only hosting needs one.
    private var port: Int? { Int(field("port")).flatMap { (1...65535).contains($0) ? $0 : nil } }

    private func play(in windows: WindowManager) { start(in: windows, isHosting: false) { [unowned self] region in onPlay?(region) } }

    private func host(in windows: WindowManager) {
        guard let port else { return }
        start(in: windows, isHosting: true) { [unowned self] region in onHost?(region, port) }
    }

    private func start(in windows: WindowManager, isHosting: Bool, _ go: @escaping (OwnRegion) -> Void) {
        guard case .ready(let wanted) = read() else { return }
        let start = { [unowned self, unowned windows] (start: HostedRegion.Start) in
            windows.close(frame)
            regions.change { $0.name = wanted.name }
            go(OwnRegion(place: .init(wanted.folder, start), name: wanted.name))
        }
        let isOld = !wanted.isNew && Region.needsNewLand(wanted.folder)
        guard wanted.isNew || isOld else {
            guard isHosting, let apart = Region.datesApart(wanted.folder) else { return start(.asItIs) }
            let dates = [apart.lowerBound, apart.upperBound].map { "\(CityCalendar.date(at: $0 / CityCalendar.stepsPerCount))" }
            return confirm.ask(
                gameText.string(RegionText.togetherTitle, wanted.folder.lastPathComponent), gameText.string(RegionText.togetherAbout, dates[0], dates[1]),
                yes: gameText.string(RegionText.host), no: gameText.string(ButtonText.cancel), in: windows
            ) { isYes in if isYes { start(.together) } }
        }
        land.open(for: wanted.folder.lastPathComponent, isMoving: isOld, isHosting: isHosting, in: windows) { seed in start(isOld ? .newLand(seed: seed) : .new(seed: seed)) }
    }

    /// Says what's still missing. Call each frame while it's open.
    func refresh() {
        // Naming a new one leaves the list.
        if view.text(named: "new")?.isEmpty == false, picked != nil {
            picked = nil
            view.list(named: "regions")?.selectedIndex = nil
        }
        var problem = ""
        if case .notYet(let missing) = read() { problem = missing }
        view.setText(problem.isEmpty && port == nil ? gameText.string(RegionText.badPort) : problem, named: "problem")
        view.setDisabled(picked == nil, named: "mods")
        view.setDisabled(!problem.isEmpty, named: "play")
        view.setDisabled(!problem.isEmpty || port == nil, named: "host")
    }
}
