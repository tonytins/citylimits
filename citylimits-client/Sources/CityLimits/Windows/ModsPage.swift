import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// The mods folder, as the settings show it.
struct ModsFolder {
    let path: String
    /// The mods in it, with those named switched off, and any problem that isn't one mod's.
    let find: (_ off: Set<String>) -> (mods: [InstalledMod], problems: [String])
}

/// The mods missing from the city being played, and a way to take out what they left in it.
struct MissingMods {
    let find: () -> [MissingMod]
    /// Whether nothing can be taken out now.
    let isHeld: () -> Bool
    let remove: (MissingMod) -> Void
}

/// The settings' page of mods: what's installed, who made it, whether it has a script, what's wrong with
/// any left out or whose script was stopped, and a switch for each; and under them, those missing from the city. The document has a dozen places, more than show at once, and as the page scrolls
/// they move to the mods in view. One for every mod there could be would slow the window to a crawl.
@MainActor
final class ModsPage {
    nonisolated static let places = 12
    private static let wide: Float = 432
    // Beside a mod's buttons.
    private static let narrow: Float = 300
    private static let gap: Float = 14
    private static let noteTop: Float = 32
    private static let buttonTop: Float = 2
    private static let buttonHeight: Float = 26
    // A mod can say a lot, or have a long mistake.
    private static let mostLines = 6

    private struct Row {
        enum Kind {
            case installed(InstalledMod)
            case missing(MissingMod)
        }

        let kind: Kind
        let top: Float
        let name: [String]
        let about: [String]
        let problem: [String]

        @MainActor var height: Float {
            max(buttonTop + buttonHeight, ModsPage.height(of: name, size: nameSize) + ModsPage.height(of: about + problem, size: smallSize))
        }
    }

    private let view: UIView
    private var rows: [Row] = []
    private var missing: MissingMods?
    private var isHeld = false
    private var missingTop: Float = 0
    private var first = 0

    init(_ view: UIView) { self.view = view }

    private static var nameSize: Int { Interface.theme.textSizes.body }
    private static var smallSize: Int { Interface.theme.textSizes.tooltip }
    // How far apart the view draws lines of each.
    private static func height(of lines: [String], size: Int) -> Float { Float(lines.count * (size + 4)) }

    private static func wrapped(_ text: String, size: Int, width: Float) -> [String] {
        let lines = text.split(separator: "\n").flatMap { Interface.theme.wrappedLines(for: String($0), size: size, maximumWidth: Int(width)) }
        return lines.count <= mostLines ? lines : lines.prefix(mostLines - 1) + [lines[mostLines - 1] + "…"]
    }

    /// Shows what's in the folder with the mods in `off` switched off, and what's missing from a city.
    /// `stoppedScripts` says why the scripts stopped in it were, by their mods' ids.
    func show(_ folder: ModsFolder, off: Set<String>, missing: MissingMods?, stoppedScripts: [String: String]) {
        Interface.whenResized(view, "mods") { [weak self] _ in self?.show(folder, off: off, missing: missing, stoppedScripts: stoppedScripts) }
        let (mods, problems) = folder.find(off)
        let about = mods.isEmpty ? gameText.string(SettingsText.noMods, folder.path) : gameText.string(SettingsText.modsNote)
        var top = Self.noteTop
        for (name, text) in [("modsNote", about), ("modsProblem", problems.joined(separator: "\n"))] {
            top += place(Self.wrapped(text, size: Self.smallSize, width: Self.wide), size: Self.smallSize, at: top, width: Self.wide, named: name)
        }
        rows = mods.map { mod in
            let row = Self.row(for: mod, stopped: stoppedScripts[mod.folder], at: top + Self.gap)
            top = row.top + row.height
            return row
        }
        self.missing = missing
        let gone = missing?.find() ?? []
        for name in ["missingHeading", "missingNote"] { view.setHidden(gone.isEmpty, named: name) }
        if !gone.isEmpty {
            top += 2 * Self.gap
            view.setBounds(Rectangle(x: 14, y: top, width: Self.wide, height: 14), named: "missingHeading")
            missingTop = top + 18
            top = missingTop + noteMissing()
            for mod in gone {
                rows.append(Self.row(for: mod, at: top + Self.gap))
                top = rows[rows.count - 1].top + rows[rows.count - 1].height
            }
        }
        // The page is as long as the lowest thing on it, wherever the places are.
        view.setBounds(Rectangle(x: 14, y: top - 1, width: 1, height: 1), named: "modsEnd")
        first = firstInReach
        placeRows()
    }

    private static func row(for mod: InstalledMod, stopped: String?, at top: Float) -> Row {
        let about = [
            mod.info?.author.map { gameText.string(SettingsText.modBy, $0) }, mod.hasScript ? gameText.string(SettingsText.modHasScript) : nil,
            mod.info?.description,
        ].compactMap { $0 }
        let problem = if case .skipped(let problem) = mod.state { gameText.string(SettingsText.modSkipped, problem) }
            else { stopped.map { gameText.string(SettingsText.modScriptStopped, $0) } ?? "" }
        return Row(
            kind: .installed(mod), top: top, name: wrapped(mod.info?.name ?? mod.folder, size: nameSize, width: narrow),
            about: wrapped(about.joined(separator: "\n"), size: smallSize, width: narrow), problem: wrapped(problem, size: smallSize, width: narrow))
    }

    private static func row(for mod: MissingMod, at top: Float) -> Row {
        let counts: [(SettingsText, Int)] = [
            (.missingZones, mod.zones), (.missingBuildings, mod.buildings), (.missingOrdinances, mod.left.ordinances.count),
            (.missingServices, mod.left.publicServices.count),
        ]
        let left = counts.filter { $0.1 > 0 }.map { gameText.string($0.0, Figures.count($0.1)) }
            + (mod.hasMemory ? [gameText.string(SettingsText.missingMemory)] : [])
        return Row(
            kind: .missing(mod), top: top, name: wrapped(name(of: mod), size: nameSize, width: narrow),
            about: wrapped(left.isEmpty ? gameText.string(SettingsText.missingPetitions) : left.joined(separator: ", "), size: smallSize, width: narrow), problem: [])
    }

    /// What taking a missing mod out of the city would lose.
    static func losses(of mod: MissingMod) -> String {
        var losses: [SettingsText] = []
        if mod.buildings > 0 { losses.append(.removeBuildings) }
        if mod.zones > 0 { losses.append(.removeZones) }
        if !mod.left.ordinances.isEmpty { losses.append(.removeOrdinances) }
        if !mod.left.publicServices.isEmpty { losses.append(.removeFunding) }
        if mod.hasMemory { losses.append(.removeMemory) }
        if losses.isEmpty { losses.append(.removePetitions) }
        return (losses + [.removeForGood]).map { gameText.string($0) }.joined(separator: " ")
    }

    static func name(of mod: MissingMod) -> String { mod.name ?? gameText.string(SettingsText.missingUnknown) }

    // Both notes fit on a line, so nothing moves when one takes the other's place.
    private func noteMissing() -> Float {
        isHeld = missing?.isHeld() ?? false
        let note = gameText.string(isHeld ? SettingsText.missingHeld : .missingNote)
        return place(Self.wrapped(note, size: Self.smallSize, width: Self.wide), size: Self.smallSize, at: missingTop, width: Self.wide, named: "missingNote")
    }

    /// Moves the places to the mods in view, when the page has scrolled past them.
    func refresh() {
        if let missing, rows.contains(where: { if case .missing = $0.kind { true } else { false } }), missing.isHeld() != isHeld {
            _ = noteMissing()
            placeRows()
        }
        guard firstInReach != first else { return }
        first = firstInReach
        placeRows()
    }

    // The first mod with a place: one above the page's top, so that Tab can go back to it.
    private var firstInReach: Int {
        guard let page = view.bounds(named: "modsPageScroll", at: .zero), let heading = view.bounds(named: "modsHeading", at: .zero) else { return 0 }
        // The heading is at 14 on the page, so where it is now says how far that has scrolled.
        let scrolled = page.y + 14 - heading.y
        let inView = rows.firstIndex { $0.top + $0.height > scrolled } ?? 0
        return max(0, min(inView - 1, rows.count - Self.places))
    }

    // A mod keeps its place for as long as it has one, so the keyboard stays on its button.
    private func placeRows() {
        let placed = rows.indices.dropFirst(first).prefix(Self.places)
        for place in 0..<Self.places where !placed.contains(where: { $0 % Self.places == place }) {
            for part in ["Name", "About", "Problem", "Off", "On", "Remove"] { view.setHidden(true, named: "mod\(part)\(place)") }
        }
        for index in placed {
            let (row, place) = (rows[index], index % Self.places)
            var top = row.top
            top += self.place(row.name, size: Self.nameSize, at: top, width: Self.narrow, named: "modName\(place)")
            top += self.place(row.about, size: Self.smallSize, at: top, width: Self.narrow, named: "modAbout\(place)")
            _ = self.place(row.problem, size: Self.smallSize, at: top, width: Self.narrow, named: "modProblem\(place)")
            let (off, on, remove) = ("modOff\(place)", "modOn\(place)", "modRemove\(place)")
            for (button, x, width) in [(off, Float(322), Float(60)), (on, 386, 60), (remove, 322, 124)] {
                view.setBounds(Rectangle(x: x, y: row.top + Self.buttonTop, width: width, height: Self.buttonHeight), named: button)
            }
            switch row.kind {
            case .installed(let mod):
                view.setSelected(mod.state == .off, named: off)
                view.setSelected(mod.state != .off, named: on)
            case .missing:
                view.setDisabled(isHeld, named: remove)
            }
            let isMissing = if case .missing = row.kind { true } else { false }
            for button in [off, on] { view.setHidden(isMissing, named: button) }
            view.setHidden(!isMissing, named: remove)
        }
    }

    // Returns how tall the lines are. Without any, the text is hidden.
    private func place(_ lines: [String], size: Int, at top: Float, width: Float, named name: String) -> Float {
        let height = Self.height(of: lines, size: size)
        view.setText(lines.joined(separator: "\n"), named: name)
        view.setBounds(Rectangle(x: 14, y: top, width: width, height: height), named: name)
        view.setHidden(lines.isEmpty, named: name)
        return height
    }

    /// The mod a button switches, by its folder's name, and whether it's switched on, or nil for any other button.
    func choice(for button: String) -> (folder: String, isOn: Bool)? {
        for index in rows.indices.dropFirst(first).prefix(Self.places) {
            guard case .installed(let mod) = rows[index].kind else { continue }
            let place = index % Self.places
            if button == "modOn\(place)" { return (mod.folder, true) }
            if button == "modOff\(place)" { return (mod.folder, false) }
        }
        return nil
    }

    /// The missing mod whose Remove from City a button is, or nil for any other button.
    func removal(for button: String) -> MissingMod? {
        for index in rows.indices.dropFirst(first).prefix(Self.places) where button == "modRemove\(index % Self.places)" {
            if case .missing(let mod) = rows[index].kind { return mod }
        }
        return nil
    }
}
