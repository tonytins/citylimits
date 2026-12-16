import CityLimitsCore
import CityLimitsNetwork
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The regions the player has been let into and the name they go by, and the file they're kept in.
@MainActor
final class RegionsKeeper {
    private(set) var known = KnownRegions()
    private let file: URL
    // Set when the file is there and couldn't be read, so it's never written over.
    private var problem: String?

    init(file: URL) {
        self.file = file
        do throws(FormatError) {
            known = try KnownRegions.load(file)
        } catch {
            problem = error.message
            warn("\(error.message) Regions joined now won't be remembered.")
        }
    }

    func change(_ make: (inout KnownRegions) -> Void) {
        let before = known
        make(&known)
        guard problem == nil, known != before else { return }
        do throws(FormatError) { try known.save(to: file) } catch { warn(error.message) }
    }
}

/// A region the player wants to be in.
struct JoinRequest {
    let region: KnownRegion
    /// The invite's, for a region that hasn't let the player in yet.
    let code: String?
    let name: String
}

/// Joining a region, with an invite or from the list of those joined before. `onJoin` gets what
/// was asked for.
@MainActor
final class JoinWindow {
    let frame: WindowFrame
    private let view = Interface.view("joinregion", fallbackSize: Vector2(x: 460, y: 346))
    private let regions: RegionsKeeper
    private var picked: KnownRegion?
    var onJoin: ((JoinRequest) -> Void)?

    init(regions: RegionsKeeper) {
        self.regions = regions
        frame = WindowFrame(view: view, title: gameText.string(RegionText.joinTitle))
    }

    func open(in windows: WindowManager) {
        picked = nil
        view.setText(regions.known.name, named: "name")
        view.setText("", named: "invite")
        view.list(named: "known")?.items = regions.known.regions.map { region in
            region.city.map { gameText.string(RegionText.region, $0, region.address) } ?? gameText.string(RegionText.newRegion, region.address)
        }
        view.list(named: "known")?.selectedIndex = nil
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")):
                windows.close(frame)
            case .view(.pressed(control: "paste")):
                paste()
            case .view(.selected(control: "known", let index, item: _)):
                // An invite in the field would be the one meant, so picking a region clears it.
                picked = regions.known.regions.indices.contains(index) ? regions.known.regions[index] : nil
                view.setText("", named: "invite")
            case .view(.pressed(control: "join")), .view(.submitted(control: "known", text: _)):
                join(in: windows)
            case .view(.submitted(control: let field, let text)):
                // Enter empties a field.
                view.setText(text, named: field)
                join(in: windows)
            default:
                break
            }
        }
    }

    // Hudini's fields take no pasted text yet.
    private func paste() {
        view.setText((GetClipboardText() ?? "").trimmingCharacters(in: .whitespacesAndNewlines), named: "invite")
    }

    private enum Reading {
        case ready(JoinRequest)
        case notYet(String)
    }

    private func read() -> Reading {
        let name = (view.text(named: "name") ?? "").trimmingCharacters(in: .whitespaces)
        let text = (view.text(named: "invite") ?? "").trimmingCharacters(in: .whitespaces)
        var request: JoinRequest?
        if !text.isEmpty {
            do throws(FormatError) {
                let invite = try Invite(text: text)
                request = JoinRequest(region: KnownRegion(invite), code: invite.code, name: name)
            } catch {
                return .notYet(error.message)
            }
        } else if let picked {
            request = JoinRequest(region: picked, code: nil, name: name)
        }
        guard let request else { return .notYet(gameText.string(RegionText.needsInvite)) }
        guard CitySimulation.isValidName(name) else { return .notYet(gameText.string(RegionText.nameLength, CitySimulation.maxNameLength)) }
        return .ready(request)
    }

    private func join(in windows: WindowManager) {
        guard case .ready(let request) = read() else { return }
        windows.close(frame)
        onJoin?(request)
    }

    /// Says what's still missing. Call each frame while it's open.
    func refresh() {
        if (IsKeyDown(.leftControl) || IsKeyDown(.rightControl) || IsKeyDown(.leftSuper) || IsKeyDown(.rightSuper)), IsKeyPressed(.v) { paste() }
        // Typing an invite leaves the list.
        if view.text(named: "invite")?.isEmpty == false, picked != nil {
            picked = nil
            view.list(named: "known")?.selectedIndex = nil
        }
        switch read() {
        case .ready: view.setText("", named: "problem")
        case .notYet(let problem): view.setWrapped(problem, named: "problem", fontSize: Interface.theme.textSizes.tooltip)
        }
        view.setDisabled(view.text(named: "problem")?.isEmpty == false, named: "join")
    }
}

/// How far getting to a city in a region has come, in a small window in the middle of the screen,
/// which stays until the city is there. Visiting a city will use it too.
@MainActor
final class ProgressWindow {
    /// What it shows: how far along it is, or why it has stopped.
    enum Showing: Equatable {
        case progress(String, detail: String, share: Double)
        case stopped(String)
    }

    let frame: WindowFrame
    private let view = Interface.view("progress", fallbackSize: Vector2(x: 360, y: 118))
    private var shown: Showing?
    /// Whether it's over a city the player is in already, which its words depend on.
    var isOverCity = false
    /// The titles on the way, and once it has stopped.
    var (title, stoppedTitle) = (RegionText.progressTitle, RegionText.stoppedTitle)
    /// Whether there's a way out but to wait.
    var canLeave = true { didSet { view.setHidden(!canLeave, named: "leave") } }
    var onLeave: (() -> Void)?
    var onTryAgain: (() -> Void)?

    init() {
        frame = WindowFrame(view: view)
        frame.showsCloseButton = false
    }

    /// Shows it, opening it in the middle of the screen if it isn't open.
    func show(_ showing: Showing, in windows: WindowManager) {
        if showing != shown {
            shown = showing
            var isStopped = false
            switch showing {
            case .progress(let message, let detail, let share):
                frame.title = gameText.string(isOverCity ? RegionText.menuTitle : title)
                view.setText(message, named: "message")
                view.setText(detail, named: "detail")
                view.setValue(Float(share), named: "bar")
            case .stopped(let reason):
                isStopped = true
                frame.title = gameText.string(stoppedTitle)
                view.setWrapped(reason, named: "problem")
            }
            for name in ["message", "detail", "bar"] { view.setHidden(isStopped, named: name) }
            for name in ["problem", "tryAgain"] { view.setHidden(!isStopped, named: name) }
            view.setText(gameText.string(isStopped ? ButtonText.back : isOverCity ? .leave : .cancel), named: "leave")
        }
        guard !windows.isOpen(frame) else { return }
        windows.open(frame, at: view.middleOfScreen, modal: true, dimsBehind: true) { [unowned self] event in
            switch event {
            case .view(.pressed(control: "leave")): onLeave?()
            case .view(.pressed(control: "tryAgain")): onTryAgain?()
            default: break
            }
        }
    }
}

/// What the region's mayors say to each other. What's said while it's open is only in here; the
/// session puts the rest on the ticker.
@MainActor
final class ChatWindow {
    private static let maxLines = 200

    let frame: WindowFrame
    private let view = Interface.view("chat", fallbackSize: Vector2(x: 380, y: 246))
    private var lines: [String] = []
    /// Says something, then tells why it wasn't said, or nil when it was.
    var onSay: ((String, _ then: @escaping (String?) -> Void) -> Void)?

    init() { frame = WindowFrame(view: view, title: gameText.string(RegionText.chatTitle)) }

    /// Whether the player is typing in it, so the keys aren't the city's.
    var isTyping: Bool { view.textField(named: "text")?.isFocused == true }

    func add(_ line: String) {
        lines.append(line)
        if lines.count > Self.maxLines { lines.removeFirst() }
        view.setWrapped(lines.joined(separator: "\n"), named: "lines", fontSize: Interface.theme.textSizes.input)
    }

    func open(in windows: WindowManager) {
        view.setText("", named: "problem")
        windows.open(frame) { [unowned self, unowned windows] event in
            switch event {
            case .view(.submitted(control: "text", let text)): say(text)
            case .closeRequested: close(in: windows)
            default: closeOrMinimize(event, frame, in: windows)
            }
        }
        view.textField(named: "text")?.setFocused(true)
    }

    func close(in windows: WindowManager) {
        view.clearFocus()
        windows.close(frame)
    }

    private func say(_ text: String) {
        view.setText("", named: "problem")
        onSay?(text) { [weak self] problem in
            guard let self, let problem else { return }
            view.setText(problem, named: "problem")
            // It's there to be said again, unless something else has been begun.
            if view.text(named: "text")?.isEmpty == true { view.setText(text, named: "text") }
        }
    }
}

/// The menu Escape opens over a city in a region. What each choice does is the session's.
@MainActor
final class RegionMenuWindow {
    enum Choice: String {
        /// What the host decides, which only their menu has.
        case desk
        /// What only a player who has the region to themselves has.
        case save, settings
        case region, chat, leave, quit
    }

    let frame: WindowFrame
    private let view: UIView
    var onChoice: ((Choice) -> Void)?

    init(document: String = "regionmenu") {
        view = Interface.view(document, fallbackSize: Vector2(x: 220, y: 224))
        frame = WindowFrame(view: view, title: gameText.string(RegionText.menuTitle))
    }

    /// Opens it, saying how the connection is sealed. From the region view there's no region to go to.
    func open(isOverRegion: Bool, keyExchange: KeyExchange?, in windows: WindowManager) {
        view.setDisabled(isOverRegion, named: "region")
        let sealed = keyExchange.map { gameText.string($0 == .hybrid ? RegionText.sealedHybrid : RegionText.sealedClassical) }
        view.setText(sealed ?? "", named: "sealed")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "resume")):
                windows.close(frame)
            case .view(.pressed(control: let name)):
                guard let choice = Choice(rawValue: name) else { return }
                windows.close(frame)
                onChoice?(choice)
            default:
                break
            }
        }
    }
}

extension PublicIdentity {
    /// The start of the fingerprint, for two people to read to each other.
    var shortKey: String { Self.shortKey(fingerprint) }

    static func shortKey(_ fingerprint: String) -> String {
        let start = Array(fingerprint.prefix(16))
        return stride(from: 0, to: start.count, by: 4).map { String(start[$0..<min($0 + 4, start.count)]) }.joined(separator: " ")
    }
}

extension RegionText {
    /// What a player is told when they can't be in a region, or not any more.
    @MainActor
    static func text(for end: RegionLink.End, region: KnownRegion, version: String) -> String {
        switch end {
        case .unreachable: gameText.string(unreachable, region.address, region.port)
        case .lost, .left, .refused(.silent): gameText.string(lost)
        case .failed(let reason): reason
        case .drifted: gameText.string(drifted)
        case .refused(.version(let theirs)): gameText.string(Self.version, theirs, playingVersion(version))
        case .refused(.mods(let theirs)): theirs.isEmpty ? gameText.string(noMods) : gameText.string(mods, theirs)
        case .refused(.hybrid): gameText.string(hybrid)
        case .refused(.invite): gameText.string(notInvited)
        case .refused(.name): gameText.string(badName)
        case .refused(.busy): gameText.string(busy)
        case .refused(.denied): gameText.string(denied)
        case .refused(.removed): gameText.string(removed)
        case .refused(.replaced): gameText.string(replaced)
        case .refused(.garbled): gameText.string(garbled)
        case .refused(.closing): gameText.string(closing)
        case .refused(.other(let word)): gameText.string(otherReason, word)
        }
    }
}
