import CityLimitsCore
import CityLimitsNetwork
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// A region the player wants to host.
struct HostRequest {
    let place: HostedRegion.Place
    let port: Int
    /// What the host goes by when they play in it.
    let name: String

    var regionName: String { place.folder.lastPathComponent }
}

/// Choosing a region to host: one in the player's Regions folder, or a new one.
@MainActor
final class HostRegionWindow {
    static let usualPort = 4321

    let frame: WindowFrame
    private let view = Interface.view("hostregion", fallbackSize: Vector2(x: 460, y: 346))
    private let regions: RegionsKeeper
    private let folder: URL
    private var folders: [URL] = []
    private var picked: URL?
    /// Where a region that needs land gets its seed.
    let land = LandWindow()
    var onHost: ((HostRequest) -> Void)?

    init(regions: RegionsKeeper, folder: URL) {
        (self.regions, self.folder) = (regions, folder)
        frame = WindowFrame(view: view, title: gameText.string(RegionText.hostTitle))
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
            case .view(.pressed(control: "host")), .view(.submitted(control: "regions", text: _)):
                host(in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
                host(in: windows)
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
        let port: Int
        let name: String
    }

    private func read() -> Reading {
        func field(_ name: String) -> String { (view.text(named: name) ?? "").trimmingCharacters(in: .whitespaces) }
        let (name, new) = (field("name"), field("new"))
        guard CitySimulation.isValidName(name) else { return .notYet(gameText.string(RegionText.nameLength, CitySimulation.maxNameLength)) }
        let (place, isNew): (URL, Bool)
        if !new.isEmpty {
            // A folder is named by the rules a city's file is.
            guard let file = CityFiles.fileName(for: new) else { return .notYet(gameText.string(RegionText.needsRegion)) }
            let wanted = folder.appendingPathComponent((file as NSString).deletingPathExtension)
            guard !FileManager.default.fileExists(atPath: wanted.path) else { return .notYet(gameText.string(RegionText.regionExists, new)) }
            (place, isNew) = (wanted, true)
        } else if let picked {
            (place, isNew) = (picked, false)
        } else {
            return .notYet(gameText.string(RegionText.needsRegion))
        }
        guard let port = Int(field("port")), (1...65535).contains(port) else { return .notYet(gameText.string(RegionText.badPort)) }
        return .ready(Wanted(folder: place, isNew: isNew, port: port, name: name))
    }

    private func host(in windows: WindowManager) {
        guard case .ready(let wanted) = read() else { return }
        let start = { [unowned self, unowned windows] (start: HostedRegion.Start) in
            windows.close(frame)
            regions.change { $0.name = wanted.name }
            onHost?(HostRequest(place: .init(wanted.folder, start), port: wanted.port, name: wanted.name))
        }
        let isOld = !wanted.isNew && Region.needsNewLand(wanted.folder)
        guard wanted.isNew || isOld else { return start(.asItIs) }
        land.open(for: wanted.folder.lastPathComponent, isMoving: isOld, in: windows) { seed in start(isOld ? .newLand(seed: seed) : .new(seed: seed)) }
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
        view.setText(problem, named: "problem")
        view.setDisabled(!problem.isEmpty, named: "host")
    }
}

/// What the host decides: who's in the region, and how it runs. What each choice does is the
/// session's, and the window shows what came of it.
@MainActor
final class HostDeskWindow {
    enum Choice {
        case invite(address: String, port: Int)
        case letIn(RegionHost.Player)
        case remove(RegionHost.Player)
        case elect(RegionHost.Player)
        case speed(GameSpeed)
        case disasters(Bool)
        case requiresHybrid(Bool)
        case play, chat, close
    }

    let frame: WindowFrame
    private let view = Interface.view("hostdesk", fallbackSize: Vector2(x: 480, y: 412))
    private let me: String
    private var standing: HostedRegion.Standing?
    private var pickedKey: String?
    var onChoice: ((Choice) -> Void)?
    /// Told when its close button is pressed.
    var onClose: (() -> Void)?

    /// For a region called `name`, whose host has the key `me`.
    init(name: String, port: Int, me: String) {
        self.me = me
        frame = WindowFrame(view: view, title: gameText.string(RegionText.deskTitle, name, port))
        view.setText(LocalAddresses.all().first ?? "", named: "address")
        view.setText(String(port), named: "port")
        view.setWrapped(gameText.string(RegionText.hybridAbout), named: "hybridAbout", fontSize: Interface.theme.textSizes.tooltip)
        say(gameText.string(RegionText.inviteAbout))
    }

    private var picked: RegionHost.Player? { standing?.players.first { $0.fingerprint == pickedKey } }

    /// Opens it. Alone it's all there is of the region, and leaves the chat its turn in front.
    func open(isAlone: Bool, in windows: WindowManager) {
        view.setHidden(!isAlone, named: "play")
        windows.open(frame, at: isAlone ? view.middleOfScreen : nil, modal: !isAlone, dimsBehind: !isAlone) { [unowned self] event in
            switch event {
            case .closeRequested: onClose?()
            case .view(.selected(control: "mayors", let index, item: _)):
                pickedKey = standing.flatMap { $0.players.indices.contains(index) ? $0.players[index].fingerprint : nil }
                showPicked()
            case .view(.submitted(control: let field, let text)) where field != "mayors": view.setText(text, named: field)
            case .view(.pressed(control: let name)): press(name)
            default: break
            }
        }
    }

    private func press(_ name: String) {
        switch name {
        case "invite":
            let address = (view.text(named: "address") ?? "").trimmingCharacters(in: .whitespaces)
            guard let port = Int(view.text(named: "port") ?? ""), (1...65535).contains(port) else { return say(gameText.string(RegionText.badPort), isProblem: true) }
            onChoice?(.invite(address: address, port: port))
        case "letIn": if let picked { onChoice?(.letIn(picked)) }
        case "remove": if let picked { onChoice?(.remove(picked)) }
        case "elect": if let picked { onChoice?(.elect(picked)) }
        case "disasters0", "disasters1": onChoice?(.disasters(name.hasSuffix("1")))
        case "hybrid0", "hybrid1": onChoice?(.requiresHybrid(name.hasSuffix("1")))
        case "play": onChoice?(.play)
        case "chat": onChoice?(.chat)
        case "close": onChoice?(.close)
        default:
            if name.hasPrefix("speed"), let speed = Int(name.dropFirst(5)).flatMap(GameSpeed.init(rawValue:)) { onChoice?(.speed(speed)) }
        }
    }

    /// Says what came of a choice, in place of what was said before.
    func say(_ text: String, isProblem: Bool = false) {
        view.setText(isProblem ? "" : text, named: "note")
        view.setText(isProblem ? text : "", named: "problem")
    }

    /// Shows how the region is now.
    func show(_ new: HostedRegion.Standing) {
        guard new != standing else { return }
        standing = new
        let list = view.list(named: "mayors")
        list?.items = new.players.map(row)
        list?.selectedIndex = new.players.firstIndex { $0.fingerprint == pickedKey }
        for speed in GameSpeed.allCases { view.setSelected(new.speed == speed, named: "speed\(speed.rawValue)") }
        for (name, isOn) in [("disasters", !new.disasters.isEmpty), ("hybrid", new.requiresHybrid)] {
            view.setSelected(!isOn, named: name + "0")
            view.setSelected(isOn, named: name + "1")
        }
        view.setDisabled(!new.host.hasHybrid, named: "hybrid1")
        showPicked()
    }

    private func row(_ player: RegionHost.Player) -> String {
        let city = player.city.flatMap { id in standing?.cities.first { $0.id == id }?.name } ?? gameText.string(RegionText.noCity)
        if player.fingerprint == me { return gameText.string(RegionText.rowYou, player.name, city) }
        return switch player.state {
        case .waiting: gameText.string(RegionText.rowWaiting, player.name)
        case .here: gameText.string(RegionText.rowHere, player.name, city)
        case .away: gameText.string(RegionText.rowAway, player.name, city)
        }
    }

    // What can be done with whoever is picked. Nobody picked, nothing can.
    private func showPicked() {
        let (picked, isWaiting) = (picked, picked?.state == .waiting)
        view.setText(picked.map { gameText.string(RegionText.key, PublicIdentity.shortKey($0.fingerprint)) } ?? "", named: "key")
        view.setDisabled(!isWaiting, named: "letIn")
        view.setDisabled(picked == nil || picked?.fingerprint == me, named: "remove")
        let canElect = picked != nil && !isWaiting && picked?.city == nil && standing.map { !ElectWindow.open(in: $0).isEmpty } == true
        view.setDisabled(!canElect, named: "elect")
    }
}

/// Which city a player is elected mayor of, among those whose mayor isn't here.
@MainActor
final class ElectWindow {
    let frame: WindowFrame
    private let view = Interface.view("elect", fallbackSize: Vector2(x: 380, y: 214))

    init() { frame = WindowFrame(view: view) }

    /// The cities with no mayor here, and the mayor each would lose.
    static func open(in standing: HostedRegion.Standing) -> [(city: HostedRegion.City, mayor: RegionHost.Player?)] {
        standing.cities.compactMap { city in
            let mayor = standing.players.first { $0.city == city.id }
            return mayor?.state == .here ? nil : (city, mayor)
        }
    }

    func open(for player: RegionHost.Player, _ standing: HostedRegion.Standing, in windows: WindowManager, then elect: @escaping (HostedRegion.City) -> Void) {
        let cities = Self.open(in: standing)
        frame.title = gameText.string(RegionText.electTitle, player.name)
        let list = view.list(named: "cities")
        list?.items = cities.map { city, mayor in
            mayor.map { gameText.string(RegionText.rowMayorAway, city.name, $0.name) } ?? gameText.string(RegionText.rowVacant, city.name)
        }
        list?.selectedIndex = nil
        var picked: Int?
        view.setText("", named: "cost")
        view.setDisabled(true, named: "elect")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "cancel")):
                windows.close(frame)
            case .view(.selected(control: "cities", let index, item: _)) where cities.indices.contains(index):
                picked = index
                view.setText(cities[index].mayor.map { gameText.string(RegionText.electCost, $0.name) } ?? "", named: "cost")
                view.setDisabled(false, named: "elect")
            case .view(.pressed(control: "elect")):
                guard let picked else { return }
                windows.close(frame)
                elect(cities[picked].city)
            default:
                break
            }
        }
    }
}
