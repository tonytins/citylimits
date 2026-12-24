import CityLimitsCore
import CityLimitsNetwork
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Everything the main menu has for playing online (`Interface/online.uix`): the player's own
/// regions, which they host, and those they've been let into, which they join, on one tab, and an
/// invite to another on the other. A new region has a window of its own over it.
@MainActor
final class OnlineWindow {
    private enum Tab: String {
        case regions = "regionsTab"
        case invite = "inviteTab"
    }

    private enum Listed {
        case own(URL)
        case known(KnownRegion)

        var row: String {
            switch self {
            case .own(let folder): gameText.string(RegionText.ownRegion, folder.lastPathComponent)
            case .known(let region):
                region.city.map { gameText.string(RegionText.region, $0, region.address) } ?? gameText.string(RegionText.newRegion, region.address)
            }
        }
    }

    let frame: WindowFrame
    let mods: ChangeModsWindow
    private let view = Interface.view("online", fallbackSize: Vector2(x: 460, y: 352))
    private let regions: RegionsKeeper
    private let folder: URL
    private let newRegion: NewRegionWindow
    private let confirm = ConfirmWindow()
    private var listed: [Listed] = []
    private var picked: Listed?

    var onJoin: ((JoinRequest) -> Void)?
    var onHost: ((OwnRegion, _ port: Int) -> Void)?
    /// Asked to shape the land of a region before it's hosted.
    var onShape: ((RegionToShape) -> Void)?

    /// The regions the player knows, and their own, which are in `folder`.
    init(regions: RegionsKeeper, folder: URL, installed: @escaping () -> (definitions: CityDefinitions, problems: [String])) {
        mods = ChangeModsWindow(installed: installed)
        newRegion = NewRegionWindow(folder: folder)
        (self.regions, self.folder) = (regions, folder)
        frame = Interface.frame(view, title: gameText.string(MenuText.online))
    }

    func open(in windows: WindowManager) {
        view.setText(regions.known.name, named: "name")
        view.setText(String(RegionPort.usual), named: "port")
        view.setText("", named: "invite")
        listed = Region.folders(in: folder).map(Listed.own) + regions.known.regions.map(Listed.known)
        view.list(named: "regionList")?.items = listed.map(\.row)
        view.setHidden(!listed.isEmpty, named: "noRegions")
        view.setSelected(true, named: Tab.regions.rawValue)
        // With only one there's nothing to choose.
        pick(listed.count == 1 ? 0 : nil)
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.pressed(control: "paste")):
                paste()
            case .view(.pressed(control: "mods")):
                if case .own(let folder) = picked { mods.open(for: folder, in: windows) }
            case .view(.pressed(control: "newRegion")):
                newRegion.open(in: windows) { [unowned self, unowned windows] folder, size, port in
                    shape(folder, isMoving: false, size: size, port: port, in: windows)
                }
            case .view(.selected(control: "regionList", let index, item: _)):
                pick(listed.indices.contains(index) ? index : nil)
            case .view(.pressed(control: "go")), .view(.submittedForm(form: _, texts: _)):
                go(in: windows)
            default:
                break
            }
        }
    }

    /// Opens it again on the new region it led to the land of, for a player who came back from that.
    func reopenNew(in windows: WindowManager) {
        open(in: windows)
        // Older land that was to be moved has no new region to go back to.
        guard newRegion.isUnderWay else { return }
        newRegion.reopen(in: windows)
    }

    private func pick(_ index: Int?) {
        picked = index.map { listed[$0] }
        view.list(named: "regionList")?.selectedIndex = index
    }

    private var isInviting: Bool { view.isSelected(named: Tab.invite.rawValue) }

    // An invite as it was copied, without clicking in the field first.
    private func paste() {
        view.setText((GetClipboardText() ?? "").trimmingCharacters(in: .whitespacesAndNewlines), named: "invite")
    }

    // Ctrl+V on the regions goes to the invite when one was copied. Anything else is for the field.
    private func pasteByKey() {
        if !isInviting {
            guard (try? Invite(text: (GetClipboardText() ?? "").trimmingCharacters(in: .whitespacesAndNewlines))) != nil else { return }
            view.setSelected(true, named: Tab.invite.rawValue)
        }
        paste()
    }

    // MARK: What was asked for

    private enum Wanted {
        case host(URL, port: Int)
        case join(KnownRegion, code: String?)
        case notYet(String)
    }

    private var name: String { view.trimmed("name") }

    private func wanted() -> Wanted {
        guard CitySimulation.isValidName(name) else { return .notYet(gameText.string(RegionText.nameLength, CitySimulation.maxNameLength)) }
        if isInviting {
            let text = view.trimmed("invite")
            guard !text.isEmpty else { return .notYet(gameText.string(RegionText.needsInvite)) }
            do throws(FormatError) {
                let invite = try Invite(text: text)
                return .join(KnownRegion(invite), code: invite.code)
            } catch {
                return .notYet(error.message)
            }
        }
        switch picked {
        case .own(let folder):
            return RegionPort(view.trimmed("port")).map { .host(folder, port: $0.number) } ?? .notYet(gameText.string(RegionText.badPort))
        case .known(let region): return .join(region, code: nil)
        case nil: return .notYet(listed.isEmpty ? "" : gameText.string(RegionText.needsPick))
        }
    }

    private func go(in windows: WindowManager) {
        switch wanted() {
        case .notYet: break
        case .join(let region, let code):
            let request = JoinRequest(region: region, code: code, name: name)
            windows.close(frame)
            onJoin?(request)
        case .host(let folder, let port): host(folder, port: port, in: windows)
        }
    }

    private func host(_ folder: URL, port: Int, in windows: WindowManager) {
        let start = { [unowned self, unowned windows] (start: HostedRegion.Start) in
            leave(windows)
            onHost?(OwnRegion(place: .init(folder, start), name: name), port)
        }
        if Region.needsNewLand(folder) {
            return confirm.ask(
                gameText.string(RegionText.newLandTitle, folder.lastPathComponent), gameText.string(RegionText.newLandAbout),
                yes: gameText.string(RegionText.chooseLand), no: gameText.string(ButtonText.cancel), in: windows
            ) { [unowned self, unowned windows] isYes in if isYes { shape(folder, isMoving: true, size: .four, port: port, in: windows) } }
        }
        guard let apart = Region.datesApart(folder) else { return start(.asItIs) }
        let dates = [apart.lowerBound, apart.upperBound].map { "\(CityCalendar.date(at: $0 / CityCalendar.stepsPerCount))" }
        confirm.ask(
            gameText.string(RegionText.togetherTitle, folder.lastPathComponent), gameText.string(RegionText.togetherAbout, dates[0], dates[1]),
            yes: gameText.string(RegionText.host), no: gameText.string(ButtonText.cancel), in: windows
        ) { isYes in if isYes { start(.together) } }
    }

    private func shape(_ folder: URL, isMoving: Bool, size: RegionLand.Size, port: Int, in windows: WindowManager) {
        newRegion.isUnderWay = !isMoving
        leave(windows)
        onShape?(RegionToShape(folder: folder, isMoving: isMoving, size: size, name: name, port: port))
    }

    // The player goes by the same name next time.
    private func leave(_ windows: WindowManager) {
        windows.close(frame)
        regions.change { $0.name = name }
    }

    // MARK: Each frame

    /// Says what's still missing, and what the main button does. Call each frame while it's open.
    func refresh(in windows: WindowManager) {
        if windows.isOpen(newRegion.frame) { newRegion.refresh() }
        let isInFront = windows.frontWindow === frame
        if isInFront, [KeyboardKey.leftControl, .rightControl, .leftSuper, .rightSuper].contains(where: { IsKeyDown($0) }), IsKeyPressed(.v) { pasteByKey() }
        var isOwn = false
        if case .own = picked { isOwn = true }
        var problem = "", isReady = true
        if case .notYet(let missing) = wanted() { (problem, isReady) = (missing, false) }
        view.setWrapped(problem, named: "problem", fontSize: Interface.theme.textSizes.tooltip)
        view.setText(gameText.string(isOwn && !isInviting ? RegionText.host : .join), named: "go")
        view.setDisabled(!isReady, named: "go")
        view.setDisabled(!isOwn, named: "mods")
        view.setDisabled(!CitySimulation.isValidName(name), named: "newRegion")
        for control in ["portLabel", "port"] { view.setHidden(!isOwn, named: control) }
    }
}

/// A new region's name, port, and size, before its land is shaped (`Interface/newregion.uix`).
@MainActor
private final class NewRegionWindow {
    let frame: WindowFrame
    private let view = Interface.view("newregion", fallbackSize: Vector2(x: 360, y: 176))
    private let folder: URL
    private var onNext: ((URL, RegionLand.Size, _ port: Int) -> Void)?
    private var size = RegionLand.Size.four
    /// Whether it led to the land being shaped now.
    var isUnderWay = false

    init(folder: URL) {
        self.folder = folder
        frame = Interface.frame(view, title: gameText.string(RegionText.newRegionTitle))
    }

    /// Opens it, and tells the folder the region is to have, its size, and its port.
    func open(in windows: WindowManager, _ onNext: @escaping (URL, RegionLand.Size, _ port: Int) -> Void) {
        self.onNext = onNext
        view.setText("", named: "new")
        view.setText(String(RegionPort.usual), named: "port")
        choose(.four)
        reopen(in: windows)
    }

    private func choose(_ size: RegionLand.Size) {
        self.size = size
        for each in RegionLand.Size.allCases { view.setSelected(each == size, named: "\(each)") }
    }

    /// Opens it as it was left.
    func reopen(in windows: WindowManager) {
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.pressed(control: "four")): choose(.four)
            case .view(.pressed(control: "nine")): choose(.nine)
            case .view(.submittedForm(form: "newRegionForm", texts: _)):
                guard case .ready(let folder, let port) = reading() else { return }
                windows.close(frame)
                onNext?(folder, size, port)
            default:
                break
            }
        }
    }

    private enum Reading {
        case ready(URL, port: Int)
        case notYet(String)
    }

    private func reading() -> Reading {
        let new = view.trimmed("new")
        // A folder is named by the rules a city's file is.
        guard !new.isEmpty, let file = CityFiles.fileName(for: new) else { return .notYet(gameText.string(RegionText.needsRegion)) }
        let wanted = folder.appendingPathComponent((file as NSString).deletingPathExtension)
        guard !FileManager.default.fileExists(atPath: wanted.path) else { return .notYet(gameText.string(RegionText.regionExists, new)) }
        guard let port = RegionPort(view.trimmed("port")) else { return .notYet(gameText.string(RegionText.badPort)) }
        return .ready(wanted, port: port.number)
    }

    /// Says what's still missing. Call each frame while it's open.
    func refresh() {
        var problem = ""
        if case .notYet(let missing) = reading() { problem = missing }
        view.setText(problem, named: "problem")
        view.setDisabled(!problem.isEmpty, named: "next")
    }
}

/// A port a region can be hosted on.
struct RegionPort {
    static let usual = 4321
    let number: Int

    /// Nil for text that isn't one.
    init?(_ text: String) {
        guard let number = Int(text), (1...65535).contains(number) else { return nil }
        self.number = number
    }
}
