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
    case nightwing = "Nightwing"
    case apple = "Apple"
    case figtree = "Figtree"
    case overpass = "Overpass"

    var name: String {
        switch self {
        case .cityLimits: gameText.string(MenuText.gameName)
        case .apple: gameText.string(AboutText.appleName)
        default: rawValue
        }
    }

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
        case .nightwing: .nightwing
        case .apple: .apple
        case .figtree: .figtree
        case .overpass: .overpass
        }
    }

    func licence() throws -> String {
        // The form feeds the GPL has between its pages have no shape in the font.
        return try String(contentsOf: resources.appendingPathComponent("Licences/\(rawValue).txt"), encoding: .utf8)
            .replacingOccurrences(of: "\u{0C}", with: "")
    }
}

/// About CityLimits: the version and the licence, who worked on it, and the work it's built with.
@MainActor
final class AboutWindow {
    let frame: WindowFrame
    private static let site = "github.com/tonytins/citylimits"
    private let view = Interface.view("about", fallbackSize: Vector2(x: 700, y: 420))
    private let assets: GameAssets

    init(version: String, assets: GameAssets) {
        self.assets = assets
        frame = Interface.frame(view, title: gameText.string(AboutText.title))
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
        view.setSelected(true, named: "aboutTab")
        show(.cityLimits)
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested: windows.close(frame)
            case .view(.pressed(control: "site")): openSite()
            case .view(.selected(control: "works", let index, item: _)) where ThankedWork.allCases.indices.contains(index):
                show(ThankedWork.allCases[index])
            default: break
            }
        }
    }

    private func openSite() {
        do { _ = try Launcher(opening: "https://" + Self.site) } catch { warn("the browser couldn't be opened: \(error)") }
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
