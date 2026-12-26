import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The mods folder, as the settings show it.
struct ModsFolder {
    let path: String
    /// The mods in it, as they're switched, and any problem that isn't one mod's.
    let find: (_ switches: ModSwitches) -> (mods: [InstalledMod], problems: [String])
}

/// The mods missing from the city being played, and a way to take out what they left in it.
struct MissingMods {
    let find: () -> [MissingMod]
    /// Whether nothing can be taken out now.
    let isHeld: () -> Bool
    let remove: (MissingMod) -> Void
}

/// The settings' page of mods: a card for each that's installed, with a switch and how it's doing, which
/// opens to who made it, what it does and adds, and what's wrong with one left out or whose script was
/// stopped; and under them, those missing from the city. The document has a few cards, more than show at
/// once, and as the page scrolls they move to the mods in view. One for every mod there could be would slow
/// the window to a crawl.
@MainActor
final class ModsPage {
    nonisolated static let places = 14
    nonisolated static let parts = ["Card", "Head", "Switch", "Open", "Name", "State", "About", "Problem", "Remove", "Settings"]
    private static let wide: Float = 432
    private static let left: Float = 14
    private static let headHeight: Float = 30
    private static let padding: Float = 8
    // Where the words in an open card begin, under its name, and in a missing mod's, which has no switch.
    private static let indent: Float = 32
    private static let missingIndent: Float = 10
    private static let removeWidth: Float = 124
    private static let removeHeight: Float = 26
    private static let settingsWidth: Float = 100
    private static let gap: Float = 4
    private static let noteTop: Float = 126
    // Where the first checkbox is on the page.
    private static let firstTop: Float = 12
    // A mod can say a lot, or have a long mistake.
    private static let mostLines = 6

    private struct Row {
        enum Kind {
            case installed(InstalledMod)
            case missing(MissingMod)
        }

        let kind: Kind
        let top: Float
        let name: String
        let state: String
        var isWrong = false
        var isOpen = true
        let about: [String]
        var problem: [String] = []

        // A missing mod's has a button in it.
        @MainActor private var leastInside: Float { if case .missing = kind { ModsPage.removeHeight } else { 0 } }

        @MainActor var height: Float {
            headHeight + (isOpen ? max(leastInside, ModsPage.height(of: about + problem, size: smallSize)) + 2 * padding + (hasSettings ? removeHeight + padding : 0) : 0)
        }

        /// Only a script knows what they're for, so a mod with none has none to pick.
        var hasSettings: Bool {
            guard case .installed(let mod) = kind else { return false }
            return mod.hasScript && mod.info?.settings.isEmpty == false
        }
    }

    private let view: UIView
    // The folders of the mods whose cards are open.
    private var open: Set<String> = []
    private var folder: ModsFolder?
    private var launcher: Launcher?
    private var rows: [Row] = []
    private var mods: [InstalledMod] = []
    private var problems: [String] = []
    private var switches = ModSwitches()
    private var stoppedScripts: [String: String] = [:]
    private var missing: MissingMods?
    private var isHeld = false
    private var missingTop: Float = 0
    private var first = 0

    init(_ view: UIView) {
        self.view = view
        view.drawButton = { [unowned self] name, bounds, _ in
            drawArrow(on: name, in: bounds)
            return false
        }
    }

    private static var smallSize: Int { Interface.theme.textSizes.tooltip }
    // How far apart the view draws lines of each.
    private static func height(of lines: [String], size: Int) -> Float { Float(lines.count * (size + 4)) }

    private static func wrapped(_ text: String, size: Int, width: Float) -> [String] {
        let lines = text.split(separator: "\n").flatMap { Interface.theme.wrappedLines(for: String($0), size: size, maximumWidth: Int(width)) }
        return lines.count <= mostLines ? lines : lines.prefix(mostLines - 1) + [lines[mostLines - 1] + "…"]
    }

    func closeAll() { open = [] }

    /// Shows what's in the folder as it's switched, and what's missing from a city. `stoppedScripts` says
    /// why the scripts stopped in it were, by their mods' ids.
    func show(_ folder: ModsFolder, _ switches: ModSwitches, missing: MissingMods?, stoppedScripts: [String: String]) {
        Interface.whenResized(view, "mods") { [weak self] _ in self?.show(folder, switches, missing: missing, stoppedScripts: stoppedScripts) }
        (self.folder, self.switches, self.missing, self.stoppedScripts) = (folder, switches, missing, stoppedScripts)
        (mods, problems) = folder.find(switches)
        layOut()
    }

    private func layOut() {
        let about = mods.isEmpty ? gameText.string(SettingsText.noMods, folder?.path ?? "") : gameText.string(SettingsText.modsNote)
        var top = Self.noteTop
        for (name, text) in [("modsNote", about), ("modsProblem", problems.joined(separator: "\n"))] {
            top += place(Self.wrapped(text, size: Self.smallSize, width: Self.wide), size: Self.smallSize, x: Self.left, at: top, width: Self.wide, named: name)
        }
        top += Self.gap
        rows = mods.map { mod in
            let row = row(for: mod, at: top)
            top += row.height + Self.gap
            return row
        }
        let gone = missing?.find() ?? []
        for name in ["missingHeading", "missingNote"] { view.setHidden(gone.isEmpty, named: name) }
        if !gone.isEmpty {
            top += 3 * Self.gap
            view.setBounds(Rectangle(x: Self.left, y: top, width: Self.wide, height: 14), named: "missingHeading")
            missingTop = top + 18
            top = missingTop + noteMissing() + Self.gap
            for mod in gone {
                rows.append(Self.row(for: mod, at: top))
                top += rows[rows.count - 1].height + Self.gap
            }
        }
        // The page is as long as the lowest thing on it, wherever the cards are.
        view.setBounds(Rectangle(x: Self.left, y: top - 1, width: 1, height: 1), named: "modsEnd")
        first = firstInReach
        placeRows()
    }

    private func row(for mod: InstalledMod, at top: Float) -> Row {
        let added = [(SettingsText.missingZones, mod.added.zoneTypes), (.missingBuildings, mod.added.buildings), (.missingOrdinances, mod.added.ordinances), (.addsServices, mod.added.publicServices)]
            .filter { !$0.1.isEmpty }.map { gameText.string($0.0, Figures.count($0.1.count)) }
        let (state, problem) = state(of: mod)
        let whole = mod.info?.name ?? mod.folder, name = Self.fitted(whole, beside: state)
        let about = [
            name == whole ? nil : whole, mod.info?.author.map { gameText.string(SettingsText.modBy, $0) }, mod.info?.description,
            added.isEmpty ? nil : added.joined(separator: ", "), mod.hasScript ? gameText.string(SettingsText.modHasScript) : nil,
        ].compactMap { $0 }
        let width = Self.wide - Self.indent - Self.padding
        return Row(
            kind: .installed(mod), top: top, name: name, state: state, isWrong: problem != nil, isOpen: open.contains(mod.folder),
            about: Self.wrapped(about.joined(separator: "\n"), size: Self.smallSize, width: width),
            problem: Self.wrapped(problem ?? "", size: Self.smallSize, width: width))
    }

    // A name gives way to how the mod is doing, and to the arrow. An open card has it whole.
    private static func fitted(_ name: String, beside state: String) -> String {
        Interface.theme.fitted(name, size: Interface.theme.textSizes.body, in: wide - indent - (state.isEmpty ? 40 : 172))
    }

    // How a mod is doing, in a word or two, and what's wrong with it.
    private func state(of mod: InstalledMod) -> (String, problem: String?) {
        switch mod.state {
        case .off: (gameText.string(SettingsText.off), nil)
        case .skipped(let problem): (gameText.string(SettingsText.modIsSkipped), gameText.string(SettingsText.modSkipped, problem))
        case .on where !mod.hasScript: ("", nil)
        case .on where !switches.scripts: (gameText.string(SettingsText.modScriptOff), nil)
        case .on:
            if let reason = stoppedScripts[mod.folder] {
                (gameText.string(SettingsText.modScriptFailed), gameText.string(SettingsText.modScriptStopped, reason))
            } else {
                (gameText.string(SettingsText.modHasScript), nil)
            }
        }
    }

    private static func row(for mod: MissingMod, at top: Float) -> Row {
        let counts: [(SettingsText, Int)] = [
            (.missingZones, mod.zones), (.missingBuildings, mod.buildings), (.missingOrdinances, mod.left.ordinances.count),
            (.missingServices, mod.left.publicServices.count),
        ]
        let left = counts.filter { $0.1 > 0 }.map { gameText.string($0.0, Figures.count($0.1)) }
            + (mod.effects > 0 ? [gameText.string(SettingsText.missingEffects, Figures.count(mod.effects))] : [])
            + (mod.hasMemory ? [gameText.string(SettingsText.missingMemory)] : [])
        return Row(
            kind: .missing(mod), top: top, name: fitted(name(of: mod), beside: ""), state: "",
            about: wrapped(
                left.isEmpty ? gameText.string(SettingsText.missingPetitions) : left.joined(separator: ", "), size: smallSize,
                width: wide - missingIndent - removeWidth - 2 * padding))
    }

    /// What taking a missing mod out of the city would lose.
    static func losses(of mod: MissingMod) -> String {
        var losses: [SettingsText] = []
        if mod.buildings > 0 { losses.append(.removeBuildings) }
        if mod.zones > 0 { losses.append(.removeZones) }
        if !mod.left.ordinances.isEmpty { losses.append(.removeOrdinances) }
        if !mod.left.publicServices.isEmpty { losses.append(.removeFunding) }
        if mod.effects > 0 { losses.append(.removeEffects) }
        if mod.hasMemory { losses.append(.removeMemory) }
        if losses.isEmpty { losses.append(.removePetitions) }
        return (losses + [.removeForGood]).map { gameText.string($0) }.joined(separator: " ")
    }

    static func name(of mod: MissingMod) -> String { mod.name ?? gameText.string(SettingsText.missingUnknown) }

    // Both notes fit on a line, so nothing moves when one takes the other's place.
    private func noteMissing() -> Float {
        isHeld = missing?.isHeld() ?? false
        let note = gameText.string(isHeld ? SettingsText.missingHeld : .missingNote)
        return place(Self.wrapped(note, size: Self.smallSize, width: Self.wide), size: Self.smallSize, x: Self.left, at: missingTop, width: Self.wide, named: "missingNote")
    }

    /// Moves the places to the mods in view, when the page has scrolled past them.
    func refresh() {
        if launcher?.hasFailed == true { sayFolderFailed("its launcher failed") }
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
        guard let page = view.bounds(named: "modsPageScroll", at: .zero), let firstBox = view.bounds(named: "mods", at: .zero) else { return 0 }
        // Where the first checkbox is now says how far the page has scrolled.
        let scrolled = page.y + Self.firstTop - firstBox.y
        let inView = rows.firstIndex { $0.top + $0.height > scrolled } ?? 0
        return max(0, min(inView - 1, rows.count - Self.places))
    }

    // A mod keeps its place for as long as it has one, so the keyboard stays on its button.
    private func placeRows() {
        let placed = rows.indices.dropFirst(first).prefix(Self.places)
        for place in 0..<Self.places where !placed.contains(where: { $0 % Self.places == place }) {
            for part in Self.parts { view.setHidden(true, named: "mod\(part)\(place)") }
        }
        for index in placed { placeRow(rows[index], at: index % Self.places) }
    }

    private func placeRow(_ row: Row, at place: Int) {
        func named(_ part: String) -> String { "mod\(part)\(place)" }
        func set(_ part: String, x: Float, y: Float, width: Float, height: Float, isShown: Bool = true) {
            view.setBounds(Rectangle(x: x, y: row.top + y, width: width, height: height), named: named(part))
            view.setHidden(!isShown, named: named(part))
        }
        let isInstalled = if case .installed = row.kind { true } else { false }
        set("Card", x: Self.left, y: 0, width: Self.wide, height: row.height, isShown: row.isOpen)
        set("Head", x: Self.left, y: 0, width: Self.wide, height: Self.headHeight)
        set("Switch", x: Self.left + 8, y: 5, width: 24, height: 20, isShown: isInstalled)
        // As far as the other words let it.
        set("Open", x: Self.left + Self.indent, y: 1, width: Self.wide - Self.indent, height: Self.headHeight - 2, isShown: isInstalled)
        set("Name", x: Self.left + Self.missingIndent, y: 7, width: Self.wide - 2 * Self.missingIndent, height: 14, isShown: !isInstalled)
        set("State", x: Self.left + Self.wide - 164, y: 9, width: 134, height: 12, isShown: isInstalled)
        view.setText(row.name, named: named(isInstalled ? "Open" : "Name"))
        view.setText(row.state, named: named("State"))
        view.setStyle(row.isWrong ? "smallWarning" : "small", named: named("State"))

        let indent = isInstalled ? Self.indent : Self.missingIndent
        let width = Self.wide - indent - Self.padding
        let inside = row.top + Self.headHeight + Self.padding
        let aboutHeight = self.place(row.isOpen ? row.about : [], size: Self.smallSize, x: Self.left + indent, at: inside, width: width, named: named("About"))
        _ = self.place(row.isOpen ? row.problem : [], size: Self.smallSize, x: Self.left + indent, at: inside + aboutHeight, width: width, named: named("Problem"))
        set("Settings", x: Self.left + indent, y: row.height - Self.removeHeight - Self.padding, width: Self.settingsWidth, height: Self.removeHeight, isShown: row.isOpen && row.hasSettings)
        set("Remove", x: Self.left + Self.wide - Self.removeWidth - Self.padding, y: Self.headHeight + Self.padding, width: Self.removeWidth, height: Self.removeHeight, isShown: !isInstalled)
        view.setDisabled(isHeld, named: named("Remove"))
        if case .installed(let mod) = row.kind {
            // Its own switch, whatever the one over them all says.
            view.setSelected(!switches.off.contains(mod.folder), named: named("Switch"))
            view.setDisabled(!switches.mods, named: named("Switch"))
            view.setStyle(mod.state == .off ? "cardTitleOff" : "cardTitle", named: named("Open"))
        }
    }

    // At the right of a card's top: down when it's closed, and up when it's open.
    private func drawArrow(on button: String, in bounds: Rectangle) {
        guard let row = installedRow(for: button, "Open") else { return }
        let middle = Vector2(x: bounds.x + bounds.width - 16, y: bounds.y + bounds.height / 2)
        let tip: Float = row.isOpen ? -2.5 : 2.5
        let color = Interface.theme.secondaryText
        DrawLineEx(Vector2(x: middle.x - 5, y: middle.y - tip), Vector2(x: middle.x, y: middle.y + tip), 2, color)
        DrawLineEx(Vector2(x: middle.x, y: middle.y + tip), Vector2(x: middle.x + 5, y: middle.y - tip), 2, color)
    }

    // Returns how tall the lines are. Without any, the text is hidden.
    private func place(_ lines: [String], size: Int, x: Float, at top: Float, width: Float, named name: String) -> Float {
        let height = Self.height(of: lines, size: size)
        view.setText(lines.joined(separator: "\n"), named: name)
        view.setBounds(Rectangle(x: x, y: top, width: width, height: height), named: name)
        view.setHidden(lines.isEmpty, named: name)
        return height
    }

    // The installed mod in view that this part of a card is for.
    private func installedRow(for control: String, _ part: String) -> Row? {
        rows.indices.dropFirst(first).prefix(Self.places).first { control == "mod\(part)\($0 % Self.places)" }.map { rows[$0] }
    }

    /// The mod a checkbox switches, by its folder's name, or nil for any other checkbox.
    func mod(switchedBy checkbox: String) -> String? {
        guard case .installed(let mod)? = installedRow(for: checkbox, "Switch")?.kind else { return nil }
        return mod.folder
    }

    /// The mod whose Settings a button is, or nil for any other button.
    func settings(for button: String) -> InstalledMod? {
        guard case .installed(let mod)? = installedRow(for: button, "Settings")?.kind else { return nil }
        return mod
    }

    /// Opens or closes the card a button is the top of, and returns false for any other button.
    func turn(_ button: String) -> Bool {
        guard case .installed(let mod)? = installedRow(for: button, "Open")?.kind else { return false }
        open.formSymmetricDifference([mod.folder])
        layOut()
        return true
    }

    /// Opens the mods folder in the desktop's own window for it, made first if there's none.
    func openFolder() {
        guard let path = folder?.path else { return }
        do {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            launcher = try Launcher(opening: path)
        } catch {
            sayFolderFailed("\(error)")
        }
    }

    private func sayFolderFailed(_ reason: String) {
        launcher = nil
        warn("the mods folder couldn't be opened: \(reason)")
        let line = gameText.string(SettingsText.modsFolderProblem, folder?.path ?? "")
        if !problems.contains(line) { problems.append(line) }
        layOut()
    }

    /// The missing mod whose Remove from City a button is, or nil for any other button.
    func removal(for button: String) -> MissingMod? {
        for index in rows.indices.dropFirst(first).prefix(Self.places) where button == "modRemove\(index % Self.places)" {
            if case .missing(let mod) = rows[index].kind { return mod }
        }
        return nil
    }
}
