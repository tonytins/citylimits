import CityLimitsText
import Foundation
import Hudini
import Raylib

/// Work the game is built with, and the file in `Resources/Licences` its licence is in.
enum ThankedWork: String, CaseIterable {
    case cityLimits = "CityLimits"
    case micropolis = "Micropolis"
    case raylib
    case raylibSwift = "raylib-swift"
    case hudini = "Hudini"
    case gitVersion = "GitVersion"
    case swiftCST = "swift-cst"
    case apple = "Apple"
    case figtree = "Figtree"

    var name: String { self == .apple ? gameText.string(AboutText.appleName) : rawValue }

    /// What the game uses it for, who made it, and its licence's name.
    var use: AboutText {
        switch self {
        case .cityLimits: .cityLimits
        case .micropolis: .micropolis
        case .raylib: .raylib
        case .raylibSwift: .raylibSwift
        case .hudini: .hudini
        case .gitVersion: .gitVersion
        case .swiftCST: .swiftCST
        case .apple: .apple
        case .figtree: .figtree
        }
    }

    func licence() throws -> String {
        guard let folder = Bundle.module.resourceURL else { throw CocoaError(.fileNoSuchFile) }
        // The form feeds the GPL has between its pages have no shape in the font.
        return try String(contentsOf: folder.appendingPathComponent("Licences/\(rawValue).txt"), encoding: .utf8)
            .replacingOccurrences(of: "\u{0C}", with: "")
    }
}

/// About CityLimits: the version and the licence, who worked on it, and the work it's built with.
@MainActor
final class AboutWindow {
    let frame: WindowFrame
    private static let site = "github.com/tonytins/citylimits"
    // What each tab shows.
    private static let tabs = [
        "aboutTab": ["tower", "gameName", "version", "summary", "licence", "copyright", "site"],
        "creditsTab": ["peopleHeading", "people", "modelsHeading", "models"],
        "thanksTab": ["works", "use", "terms"],
    ]
    private let view = Interface.view("about", fallbackSize: Vector2(x: 700, y: 420))
    private let assets: GameAssets

    init(version: String, assets: GameAssets) {
        self.assets = assets
        frame = WindowFrame(view: view, title: gameText.string(AboutText.title))
        view.setText(gameText.string(AboutText.version, version), named: "version")
        view.setText(Self.site, named: "site")
        view.textArea(named: "people")?.text = Self.lines(GitCredits.people)
        view.textArea(named: "models")?.text = Self.lines(GitCredits.models)
        view.list(named: "works")?.items = ThankedWork.allCases.map(\.name)
    }

    private static func lines(_ credits: [(name: String, commits: Int)]) -> String {
        guard !credits.isEmpty else { return gameText.string(AboutText.nobody) }
        return credits.map { credit in
            credit.commits == 1
                ? gameText.string(AboutText.oneCommit, credit.name)
                : gameText.string(AboutText.commits, credit.name, Figures.count(credit.commits))
        }.joined(separator: "\n")
    }

    func open(in windows: WindowManager) {
        view.setImage(assets.tower, named: "tower")
        show(tab: "aboutTab")
        show(.cityLimits)
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested: windows.close(frame)
            case .view(.pressed(control: "site")): openSite()
            case .view(.pressed(control: let tab)): show(tab: tab)
            case .view(.selected(control: "works", let index, item: _)) where ThankedWork.allCases.indices.contains(index):
                show(ThankedWork.allCases[index])
            default: break
            }
        }
    }

    // raylib's OpenURL waits for the browser's launcher, and the game with it.
    private func openSite() {
        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        #if os(macOS)
        launcher.arguments = ["open", "https://" + Self.site]
        #else
        launcher.arguments = ["xdg-open", "https://" + Self.site]
        #endif
        launcher.terminationHandler = { ended in
            guard ended.terminationStatus != 0 else { return }
            let status = ended.terminationStatus
            Task { @MainActor in warn("the browser couldn't be opened: its launcher ended with \(status)") }
        }
        do { try launcher.run() } catch { warn("the browser couldn't be opened: \(error)") }
    }

    private func show(tab: String) {
        guard Self.tabs[tab] != nil else { return }
        for (name, controls) in Self.tabs {
            view.setSelected(name == tab, named: name)
            for control in controls { view.setHidden(name != tab, named: control) }
        }
    }

    private func show(_ work: ThankedWork) {
        view.list(named: "works")?.selectedIndex = ThankedWork.allCases.firstIndex(of: work)
        view.setText(gameText.string(work.use), named: "use")
        guard let terms = view.textArea(named: "terms") else { return }
        do {
            terms.text = try work.licence()
        } catch {
            warn("\(work.rawValue)'s licence couldn't be read: \(error)")
            terms.text = gameText.string(AboutText.licenceMissing)
        }
        terms.scroll(toFraction: 0)
    }
}
