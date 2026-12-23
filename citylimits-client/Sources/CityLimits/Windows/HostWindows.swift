import CityLimitsCore
import CityLimitsNetwork
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// What the host decides: who's in the region, and how it runs. What each choice does is the
/// session's, and the window shows what came of it.
@MainActor
final class HostDeskWindow {
    enum Choice {
        case invite(RegionRole, address: String, port: Int)
        case letIn(RegionHost.Player)
        case remove(RegionHost.Player)
        case elect(RegionHost.Player)
        case speed(GameSpeed)
        case disasters(Bool)
        case agents(AgentAccess)
        case requiresHybrid(Bool)
        case play, mods, chat, close
    }

    let frame: WindowFrame
    private let view = Interface.view("hostdesk", fallbackSize: Vector2(x: 480, y: 478))
    private let me: String
    private var standing: HostedRegion.Standing?
    private var pickedKey: String?
    // What the next invite is for.
    private var invitesAs = RegionRole.mayor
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
        chooseRole(.mayor)
    }

    private func chooseRole(_ role: RegionRole) {
        invitesAs = role
        for other in RegionRole.allCases { view.setSelected(other == role, named: "as-\(other.rawValue)") }
    }

    private var picked: RegionHost.Player? { standing?.players.first { $0.fingerprint == pickedKey } }

    /// Whether something is being typed, so the keys aren't the city's.
    var isTyping: Bool { ["address", "port"].contains { view.textField(named: $0)?.isFocused == true } }

    func isShown(in windows: WindowManager) -> Bool { windows.isOpen(frame) && !windows.isMinimized(frame) }

    /// Opens it, in the middle of the screen when it's all there is of the region, and else beside
    /// the host's city, which goes on meanwhile.
    func open(isAlone: Bool, in windows: WindowManager) {
        view.setHidden(!isAlone, named: "play")
        frame.showsMinimizeButton = !isAlone
        windows.open(frame, at: isAlone ? view.middleOfScreen : Vector2(x: 8, y: 0)) { [unowned self, unowned windows] event in
            switch event {
            case .minimizeRequested: windows.minimize(frame)
            case .closeRequested: onClose?()
            case .view(.selected(control: "mayors", let index, item: _)):
                pickedKey = standing.flatMap { $0.players.indices.contains(index) ? $0.players[index].fingerprint : nil }
                showPicked()
            case .view(.submittedForm(form: "inviteForm", texts: _)): press("invite")
            case .view(.pressed(control: let name)): press(name)
            default: break
            }
        }
    }

    private func press(_ name: String) {
        switch name {
        case "invite":
            let address = (view.text(named: "address") ?? "").trimmingCharacters(in: .whitespaces)
            guard let port = RegionPort(view.trimmed("port"))?.number else { return say(gameText.string(RegionText.badPort), isProblem: true) }
            onChoice?(.invite(invitesAs, address: address, port: port))
        case "letIn": if let picked { onChoice?(.letIn(picked)) }
        case "remove": if let picked { onChoice?(.remove(picked)) }
        case "elect": if let picked { onChoice?(.elect(picked)) }
        case "disasters0", "disasters1": onChoice?(.disasters(name.hasSuffix("1")))
        case "hybrid0", "hybrid1": onChoice?(.requiresHybrid(name.hasSuffix("1")))
        case "play": onChoice?(.play)
        case "mods": onChoice?(.mods)
        case "chat": onChoice?(.chat)
        case "close": onChoice?(.close)
        default:
            if name.hasPrefix("as-"), let role = RegionRole(rawValue: String(name.dropFirst(3))) { chooseRole(role) }
            if name.hasPrefix("agents-"), let access = AgentAccess(rawValue: String(name.dropFirst(7))) { onChoice?(.agents(access)) }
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
        for access in AgentAccess.allCases { view.setSelected(new.agents == access, named: "agents-\(access.rawValue)") }
        for (name, isOn) in [("disasters", !new.disasters.isEmpty), ("hybrid", new.requiresHybrid)] {
            view.setSelected(!isOn, named: name + "0")
            view.setSelected(isOn, named: name + "1")
        }
        view.setDisabled(!new.host.hasHybrid, named: "hybrid1")
        showPicked()
    }

    private func row(_ player: RegionHost.Player) -> String {
        let role = player.role
        let place = switch role {
        case .mayor: player.city.flatMap { id in standing?.cities.first { $0.id == id }?.name } ?? gameText.string(RegionText.noCity)
        case .spectator: gameText.string(RegionText.isSpectator)
        case .agent: gameText.string(RegionText.isAgent)
        }
        if player.fingerprint == me { return role.line(.rowYou, player.name, place) }
        return switch player.state {
        case .waiting: role.waiting(player.name)
        case .here: role.line(.rowHere, player.name, place)
        case .away: role.line(.rowAway, player.name, place)
        }
    }

    // What can be done with whoever is picked. Nobody picked, nothing can.
    private func showPicked() {
        let (picked, isWaiting) = (picked, picked?.state == .waiting)
        view.setText(picked.map { gameText.string(RegionText.key, PublicIdentity.shortKey($0.fingerprint)) } ?? "", named: "key")
        view.setDisabled(!isWaiting, named: "letIn")
        view.setDisabled(picked == nil || picked?.fingerprint == me, named: "remove")
        let canElect = picked != nil && !isWaiting && picked?.role == .mayor && picked?.city == nil && standing.map { !ElectWindow.open(in: $0).isEmpty } == true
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
