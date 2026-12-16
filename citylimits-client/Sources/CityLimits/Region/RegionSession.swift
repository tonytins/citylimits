import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Playing a city in a region over a network, from connecting to leaving. The host has the city
/// and the clock, and this is the player's copy of it, so there's nothing here to save or to open,
/// and the host answers every order. The city's screen is the one play and the editor share.
@MainActor
final class RegionSession {
    enum Leave {
        case toMenu
        case quit
    }

    // How long the progress window stays over the city once it's there, so a connection that
    // breaks on the way in is seen to.
    private static let arrivalSeconds: Float = 1

    private let request: JoinRequest
    private let identity: Identity
    private let regions: RegionsKeeper
    private let assets: GameAssets
    private let version: String
    private let definitions: CityDefinitions
    private(set) var leaving: Leave?

    private var link: RegionLink
    private var screen: CityScreen?
    // Before there's a city, the windows have only the menu's colour behind them.
    private let ownWindows = WindowManager()
    private let progress = ProgressWindow()
    private let founding = NewCityWindow()
    private let notice = NoticeWindow()
    private let menu = RegionMenuWindow()
    // The name of the city asked for, until the host has answered.
    private var foundingName: String?
    private var hasFounded = false
    private var arrivalLeft: Float = 0

    private var windows: WindowManager { screen?.windows ?? ownWindows }

    init(_ request: JoinRequest, identity: Identity, regions: RegionsKeeper, assets: GameAssets, version: String, definitions: CityDefinitions) {
        (self.request, self.identity, self.regions, self.assets, self.version, self.definitions) = (request, identity, regions, assets, version, definitions)
        link = Self.link(request, identity, version, definitions)
        progress.onLeave = { [unowned self] in leave(.toMenu) }
        progress.onTryAgain = { [unowned self] in
            windows.close(progress.frame)
            link = Self.link(request, identity, version, definitions)
        }
        founding.onStart = { [unowned self] name, seed in found(name, seed: seed ?? Int32.random(in: 0...Int32.max)) }
        founding.onBack = { [unowned self] in leave(.toMenu) }
        menu.onChoice = { [unowned self] choice in leave(choice == .quit ? .quit : .toMenu) }
        regions.change { $0.name = request.name }
        gameLog.info("Joining the region at \(request.region.address), port \(request.region.port)")
    }

    private static func link(_ request: JoinRequest, _ identity: Identity, _ version: String, _ definitions: CityDefinitions) -> RegionLink {
        RegionLink(request.region, identity, code: request.code, name: request.name, version: version, definitions: definitions)
    }

    /// Lets go of the region, and releases what the session drew with. Call before `CloseWindow`.
    func unload() {
        link.leave()
        founding.unload()
        screen?.unload()
    }

    private func leave(_ leave: Leave) {
        if let city = link.city { remember(city: city.name) }
        leaving = leave
    }

    private func remember(city: String?) {
        var region = request.region
        region.city = city
        regions.change { $0.remember(region) }
    }

    // MARK: Founding

    private func found(_ name: String, seed: Int32) {
        foundingName = name
        hasFounded = true
        link.found(name: name, seed: seed) { [weak self] answer in
            guard let self else { return }
            foundingName = nil
            if case .refused(let reason) = answer {
                hasFounded = false
                notice.show(gameText.string(RegionText.notFounded), reason, in: windows)
            }
        }
    }

    // MARK: Each frame

    func update() {
        let elapsed = GetFrameTime()
        link.update(Double(elapsed))
        showCity()
        showProgress(elapsed)
        guard let screen else {
            ownWindows.update()
            if ownWindows.isOpen(founding.frame) { founding.refresh() }
            if IsKeyPressed(.escape) { leave(.toMenu) }
            return
        }
        screen.handleInput(elapsed)
        if screen.takesKeys {
            let control = IsKeyDown(.leftControl) || IsKeyDown(.rightControl)
            if control, IsKeyPressed(.s) { screen.advise(gameText.string(RegionText.hostKeepsCity)) }
            if control, IsKeyPressed(.o) { screen.advise(gameText.string(RegionText.hostOpensCities)) }
        }
        screen.run(elapsed)
    }

    // Puts the city on the screen, or the copy the host sent in place of it, looked at from the
    // same spot.
    private func showCity() {
        guard let city = link.city, city !== screen?.city else { return }
        let old = screen
        let orders = CityOrders(city: city) { [unowned self] command, answer in order(command, then: answer) }
        let pace = HostPace(link: link) { [unowned self] in screen?.advise(gameText.string(RegionText.hostSetsSpeed)) }
        let opened = CityScreen(orders: orders, pace: pace, assets: assets)
        opened.add(progress.frame, dims: true, closesWithEscape: false)
        opened.add(menu.frame, dims: true)
        opened.onEscape = { [unowned self] in menu.open(keyExchange: link.keyExchange, in: windows) }
        opened.cityPanel.mayor = request.name
        screen = opened
        arrivalLeft = Self.arrivalSeconds
        remember(city: city.name)
        if let old {
            opened.look(as: old)
            old.unload()
        } else {
            opened.advise(gameText.string(hasFounded ? RegionText.took : .back, request.name, city.name))
            gameLog.info("Playing \(city.name) in the region, over the \(link.keyExchange?.rawValue ?? "unknown") key exchange")
        }
    }

    private func showProgress(_ elapsed: Float) {
        guard let showing = showing() else {
            windows.close(progress.frame)
            return
        }
        if link.stage == .playing { arrivalLeft -= elapsed }
        // What was open over the city waits behind, and an unanswered stroke is dropped.
        if !windows.isOpen(progress.frame) { screen?.view.cancelStroke() }
        progress.isOverCity = screen != nil
        progress.show(showing, in: windows)
    }

    // The steps on the way, each with its share of the bar. Waiting for the host to decide can't
    // be measured, so the bar stands still for it.
    private func showing() -> ProgressWindow.Showing? {
        func step(_ text: RegionText, _ share: Double) -> ProgressWindow.Showing {
            .progress(gameText.string(text), detail: screen == nil ? "" : gameText.string(RegionText.keepTrying), share: share)
        }
        switch link.stage {
        case .connecting: return .progress(gameText.string(RegionText.connecting, request.region.address), detail: step(.broken, 0).detail, share: 0.05)
        case .securing: return step(.securing, 0.15)
        case .waitingForTrust: return .progress(gameText.string(RegionText.waitingForTrust, request.name), detail: "", share: 0.25)
        case .withoutCity:
            if let foundingName { return .progress(gameText.string(RegionText.founding, foundingName), detail: "", share: 0.35) }
            remember(city: nil)
            if !windows.isOpen(founding.frame), !windows.isOpen(notice.frame) {
                founding.open(title: gameText.string(RegionText.foundTitle), seed: nil, in: windows)
            }
            return nil
        case .receiving(let share): return step(.receiving, 0.4 + 0.3 * share)
        case .catchingUp(let share): return step(.catchingUp, 0.7 + 0.3 * share)
        case .playing: return arrivalLeft > 0 ? .progress(gameText.string(RegionText.arrived, request.name), detail: "", share: 1) : nil
        case .broken: return step(.broken, 0)
        case .ended(.left): return nil
        case .ended(let end): return .stopped(RegionText.text(for: end, region: request.region, version: version))
        }
    }

    private func order(_ command: CityCommand, then answer: @escaping CityOrders.Answer) {
        link.request(command) { [weak self] heard in
            switch heard {
            case .city(let result): answer(result)
            case .refused(let reason):
                let isTooFast = reason == "tooFast"
                self?.screen?.advise(isTooFast ? gameText.string(RegionText.tooFast) : gameText.string(RegionText.notDone, reason))
                answer(nil)
            // The connection broke first, which the progress window says.
            case nil: answer(nil)
            }
        }
    }

    // MARK: Drawing

    func draw() {
        if let screen { return screen.draw() }
        BeginDrawing()
        ClearBackground(Palette.splash)
        for frame in ownWindows.windows {
            guard let bounds = ownWindows.bounds(of: frame) else { continue }
            DrawRectangle(0, 0, GetScreenWidth(), GetScreenHeight(), Interface.theme.overlay)
            if frame === founding.frame { founding.draw(in: bounds) } else { frame.draw(in: bounds) }
        }
        ownWindows.drawTooltip()
        EndDrawing()
    }
}

extension ProgressWindow.Showing {
    fileprivate var detail: String { if case .progress(_, let detail, _) = self { detail } else { "" } }
}

/// The host's clock, which a window doesn't stop and a player doesn't set. `RegionLink` runs the
/// city as the host says, so there's nothing left to do here each frame.
@MainActor
final class HostPace: CityPace {
    private let link: RegionLink
    private let onAsked: () -> Void
    let waitsForWindows = false

    init(link: RegionLink, onAsked: @escaping () -> Void) {
        (self.link, self.onAsked) = (link, onAsked)
    }

    var speed: GameSpeed { link.speed }
    var resumeSpeed: GameSpeed { speed == .paused ? .normal : speed }
    func choose(_ speed: GameSpeed) { onAsked() }
    func run(_ city: CitySimulation, _ elapsed: Float) {}
}
