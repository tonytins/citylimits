import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The mods folder, as the settings show it.
struct ModsFolder {
    let path: String
    /// The mods in it, with those named switched off, and any problem that isn't one mod's.
    let find: (_ off: Set<String>) -> (mods: [InstalledMod], problems: [String])
}

/// The settings' page of mods: what's installed, who made it, what's wrong with any left out, and a
/// switch for each. The document has places for as many as show at once, and a mod that shows takes
/// the next one, as tall as its text.
@MainActor
final class ModsPage {
    private static let places = 8
    private static let wide: Float = 432
    // Beside a mod's buttons.
    private static let narrow: Float = 300
    private static let gap: Float = 14
    // A mod can say a lot, or have a long mistake.
    private static let mostLines = 6

    private struct Entry {
        let mod: InstalledMod
        let name: [String]
        let about: [String]
        let problem: [String]
    }

    private let view: UIView
    private var entries: [Entry] = []
    private var rows: [ClosedRange<Float>] = []
    // The mod in each place, of those that show.
    private var shown: [InstalledMod] = []
    private(set) lazy var scrolling = ScrollingPage(view) { [unowned self] in place($0) }

    init(_ view: UIView) { self.view = view }

    private static var nameSize: Int { Interface.theme.textSizes.body }
    private static var smallSize: Int { Interface.theme.textSizes.tooltip }
    // How far apart the view draws lines of each.
    private static func height(of lines: [String], size: Int) -> Float { Float(lines.count * (size + lineSpacing)) }
    private static let lineSpacing = 4

    private static func wrapped(_ text: String, size: Int, width: Float) -> [String] {
        let lines = text.split(separator: "\n").flatMap { Interface.theme.wrappedLines(for: String($0), size: size, maximumWidth: Int(width)) }
        return lines.count <= mostLines ? lines : lines.prefix(mostLines - 1) + [lines[mostLines - 1] + "…"]
    }

    /// Shows what's in the folder with the mods in `off` switched off.
    func show(_ folder: ModsFolder, off: Set<String>) {
        let (mods, problems) = folder.find(off)
        let note = Self.wrapped(
            mods.isEmpty ? gameText.string(SettingsText.noMods, folder.path) : gameText.string(SettingsText.modsNote), size: Self.smallSize, width: Self.wide)
        let problem = Self.wrapped(problems.joined(separator: "\n"), size: Self.smallSize, width: Self.wide)
        view.setText(note.joined(separator: "\n"), named: "modsNote")
        view.setText(problem.joined(separator: "\n"), named: "modsProblem")
        entries = mods.map(Self.entry)

        // The heading, with the note and any problem under it, is the first row.
        var top = Self.noteTop + Self.height(of: note + problem, size: Self.smallSize)
        noteHeight = Self.height(of: note, size: Self.smallSize)
        rows = [Self.headingTop...top]
        for entry in entries {
            top += Self.gap
            rows.append(top...(top + Self.height(of: entry)))
            top += Self.height(of: entry)
        }
        scrolling.setRows(rows)
    }

    private static let headingTop: Float = 14
    private static let noteTop: Float = 32
    private static let buttonTop: Float = 2
    private static let buttonHeight: Float = 26
    private var noteHeight: Float = 0

    private static func entry(for mod: InstalledMod) -> Entry {
        let about = [mod.info?.author.map { gameText.string(SettingsText.modBy, $0) }, mod.info?.description].compactMap { $0 }
        let problem = if case .skipped(let problem) = mod.state { gameText.string(SettingsText.modSkipped, problem) } else { "" }
        return Entry(
            mod: mod, name: wrapped(mod.info?.name ?? mod.folder, size: nameSize, width: narrow),
            about: wrapped(about.joined(separator: "\n"), size: smallSize, width: narrow), problem: wrapped(problem, size: smallSize, width: narrow))
    }

    private static func height(of entry: Entry) -> Float {
        max(buttonTop + buttonHeight, height(of: entry.name, size: nameSize) + height(of: entry.about + entry.problem, size: smallSize))
    }

    private func place(_ scroll: RowScroll) {
        for name in ["modsHeading", "modsNote", "modsProblem"] { view.setHidden(!scroll.shows(0), named: name) }
        // They only show with the page scrolled to its top.
        view.setBounds(Rectangle(x: 14, y: Self.noteTop + noteHeight, width: Self.wide, height: 12), named: "modsProblem")

        let showing = entries.indices.filter { scroll.shows($0 + 1) }.prefix(Self.places)
        shown = showing.map { entries[$0].mod }
        for place in 0..<Self.places {
            for part in ["Name", "About", "Problem", "Off", "On"] { view.setHidden(place >= showing.count, named: "mod\(part)\(place)") }
        }
        for (place, index) in showing.enumerated() {
            let entry = entries[index]
            var y = rows[index + 1].lowerBound - scroll.offset
            for (button, x) in [("Off", Float(322)), ("On", 386)] {
                view.setBounds(Rectangle(x: x, y: y + Self.buttonTop, width: 60, height: Self.buttonHeight), named: "mod\(button)\(place)")
                view.setSelected((entry.mod.state == .off) == (button == "Off"), named: "mod\(button)\(place)")
            }
            for (part, lines, size) in [("Name", entry.name, Self.nameSize), ("About", entry.about, Self.smallSize), ("Problem", entry.problem, Self.smallSize)] {
                let name = "mod\(part)\(place)"
                view.setText(lines.joined(separator: "\n"), named: name)
                view.setBounds(Rectangle(x: 14, y: y, width: Self.narrow, height: Self.height(of: lines, size: size)), named: name)
                y += Self.height(of: lines, size: size)
            }
        }
    }

    /// The mod a button switches, by its folder's name, and whether it's switched on, or nil for any other button.
    func choice(for button: String) -> (folder: String, isOn: Bool)? {
        for (place, mod) in shown.enumerated() {
            if button == "modOn\(place)" { return (mod.folder, true) }
            if button == "modOff\(place)" { return (mod.folder, false) }
        }
        return nil
    }
}
