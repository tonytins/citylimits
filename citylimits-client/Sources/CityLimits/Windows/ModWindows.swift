import CityLimitsCore
import CityLimitsNetwork
import CityLimitsServer
import CityLimitsText
import Foundation
import Hudini
import Raylib

extension UIView {
    /// Lists mods with who made them, or says there are none.
    fileprivate func list(_ mods: [AppliedMod], named name: String) {
        list(named: name)?.items = mods.isEmpty ? [gameText.string(RegionText.noMods)] : mods.map { mod in
            let title = mod.version.map { "\(mod.name) \($0)" } ?? mod.name
            return mod.author.map { gameText.string(RegionText.modBy, title, $0) } ?? title
        }
    }
}

/// The mods of the region the player is in.
@MainActor
final class ModsWindow {
    let frame: WindowFrame
    private let view = Interface.view("mods", fallbackSize: Vector2(x: 380, y: 172))

    init() { frame = WindowFrame(view: view) }

    func open(_ mods: [AppliedMod], of region: String, in windows: WindowManager) {
        frame.title = gameText.string(RegionText.modsTitle, region)
        view.list(mods, named: "mods")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "ok")): windows.close(frame)
            default: break
            }
        }
    }
}

/// The mods of a region that's closed, beside the host's own, which it can be given.
@MainActor
final class ChangeModsWindow {
    let frame: WindowFrame
    private let view = Interface.view("changemods", fallbackSize: Vector2(x: 460, y: 352))
    private let confirm = ConfirmWindow()
    // The definitions with the mods installed now, and what was wrong with any left out.
    private let installed: () -> (definitions: CityDefinitions, problems: [String])
    private var region: URL?
    private var yours: (definitions: CityDefinitions, problems: [String]) = (.base, [])
    private var theirs: [AppliedMod] = []
    private var change: RulesChange?

    /// Whether the region is being changed, so nothing else can be done with it.
    var isWorking: Bool { change != nil }

    init(installed: @escaping () -> (definitions: CityDefinitions, problems: [String])) {
        self.installed = installed
        frame = WindowFrame(view: view)
    }

    func open(for region: URL, in windows: WindowManager) {
        guard !isWorking else { return }
        self.region = region
        yours = installed()
        yours.problems.forEach { warn($0) }
        frame.title = gameText.string(RegionText.modsTitle, region.lastPathComponent)
        view.list(yours.definitions.mods, named: "yours")
        say(skipped(yours.problems), isProblem: true)
        showRegion()
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "back")): if !isWorking { windows.close(frame) }
            case .view(.pressed(control: "use")): use(in: windows)
            default: break
            }
        }
    }

    // What the region runs on now. One that keeps no rules yet has nothing to change.
    private func showRegion() {
        guard let region else { return }
        theirs = []
        var (about, canChange) = (RegionText.modsWhenOpened, false)
        do throws(FormatError) {
            if let kept = try RegionRules.kept(in: region) {
                (theirs, about, canChange) = (kept.definitions.mods, .changeModsAbout, true)
            }
        } catch {
            say(error.message, isProblem: true)
        }
        view.list(theirs, named: "mods")
        view.setWrapped(gameText.string(about), named: "about", fontSize: Interface.theme.textSizes.tooltip)
        view.setDisabled(!canChange, named: "use")
    }

    private func use(in windows: WindowManager) {
        let mine = Set(yours.definitions.mods.map(\.id))
        let lost = theirs.filter { !mine.contains($0.id) }.map(\.name)
        guard !lost.isEmpty else { return start() }
        confirm.ask(
            gameText.string(RegionText.loseModsTitle), gameText.string(RegionText.loseMods, lost.joined(separator: ", ")),
            yes: gameText.string(RegionText.useMyMods), no: gameText.string(ButtonText.cancel), in: windows
        ) { [unowned self] isYes in if isYes { start() } }
    }

    private func start() {
        guard let region, !isWorking else { return }
        change = RulesChange(of: region, to: yours.definitions)
        setWorking(true)
        say(gameText.string(RegionText.changingMods))
    }

    private func setWorking(_ isWorking: Bool) {
        frame.showsCloseButton = !isWorking
        for name in ["back", "use"] { view.setDisabled(isWorking, named: name) }
    }

    /// Sees whether a change is done. Call each frame.
    func refresh() {
        guard let result = change?.result else { return }
        change = nil
        setWorking(false)
        switch result {
        case .success(let done):
            done.warnings.forEach { warn($0) }
            let problems = yours.problems + done.leftOut
            if problems.isEmpty { say(gameText.string(RegionText.modsChanged)) } else { say(skipped(problems), isProblem: true) }
        case .failure(let problem):
            warn(problem.message)
            say(problem.message, isProblem: true)
        }
        showRegion()
    }

    private func skipped(_ problems: [String]) -> String {
        problems.count > 1 ? gameText.string(AlertText.modsSkipped, problems.count) : problems.first ?? ""
    }

    private func say(_ text: String, isProblem: Bool = false) {
        for name in ["note", "problem"] {
            view.setWrapped((name == "problem") == isProblem ? text : "", named: name, fontSize: Interface.theme.textSizes.tooltip)
        }
    }
}
