import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// Where a city's screen gets what mods' scripts have to say to its mayor, and sends what the mayor makes of it.
/// Whoever runs the scripts fills it in: the session of a city played alone, or a region's host.
@MainActor
struct ModTalk {
    /// What each mod's window shows, by the mod's id.
    var windows: () -> [String: ModSheet]
    var press: (_ button: String, _ mod: String) -> Void
    /// The questions that wait for an answer. There are none in a region.
    var questions: () -> [ModQuestion] = { [] }
    var answer: (_ question: ModQuestion, _ button: String) -> Void = { _, _ in }
}

/// Shows the mayor what mods' scripts have to say: their headlines, their questions, and a window for each mod that
/// has one. Neither opens by itself: a line on the ticker and the Meet window open them.
@MainActor
final class ModDesk {
    /// Something of a mod's that the Meet window lists, with the link that opens it.
    struct Row: Equatable {
        var text: String
        var link: String
    }

    // What a link starts with, before a mod's id and, for a question, its own.
    private static let windowLink = "modwindow:"
    private static let questionLink = "modquestion:"

    private let city: CitySimulation
    private let portraits: AdvisorPortraits
    private let question = ModSheetWindow()
    // The question that's open, or was last.
    private var asked: ModQuestion?
    private var mods: [String: ModSheetWindow] = [:]
    var talk: ModTalk?
    /// What the city calls its mayor.
    var mayorTitle: () -> String = { "" }

    init(city: CitySimulation, portraits: AdvisorPortraits) {
        (self.city, self.portraits) = (city, portraits)
        question.onPress = { [unowned self] button in if let asked { talk?.answer(asked, button) } }
    }

    private func name(of mod: String) -> String { city.definitions.mods.first { $0.id == mod }?.name ?? mod }

    private func filled(_ text: String) -> String { NewsDesk.filled(text, for: city, mayor: mayorTitle()) }

    private func filled(_ sheet: ModSheet) -> ModSheet {
        var sheet = sheet
        (sheet.title, sheet.text) = (filled(sheet.title), filled(sheet.text))
        for index in sheet.figures.indices { (sheet.figures[index].label, sheet.figures[index].value) = (filled(sheet.figures[index].label), filled(sheet.figures[index].value)) }
        for index in sheet.buttons.indices { sheet.buttons[index].text = filled(sheet.buttons[index].text) }
        return sheet
    }

    // Nobody, when whoever it was has gone since, as with a mod that's changed.
    private func speaker(of sheet: ModSheet) -> ModSheetWindow.Speaker? {
        guard let id = sheet.from else { return nil }
        if let petitioner = city.definitions.petitioners.first(where: { $0.id == id }) {
            return .init(name: petitioner.name, role: gameText.group(of: petitioner, city: city.name), portrait: portraits.portrait(of: petitioner))
        }
        return city.definitions.advisors.first { $0.id == id }.map { advisor in
            .init(name: advisor.name, role: gameText.words(for: advisor, mayor: mayorTitle(), city: city.name).role, portrait: portraits.portrait(of: advisor))
        }
    }

    private static func link(to question: ModQuestion) -> String { "\(questionLink)\(question.mod)/\(question.id)" }

    // MARK: On the ticker

    /// A script's headline, which opens its mod's window if there is one.
    func headline(_ text: String, of mod: String) -> NewsItem {
        NewsItem(filled(text), kind: .headline, link: talk?.windows()[mod] == nil ? nil : Self.windowLink + mod)
    }

    /// A question's line, which opens it.
    func line(for question: ModQuestion) -> NewsItem { NewsItem(filled(question.sheet.title), kind: .ordinance, link: Self.link(to: question)) }

    // MARK: In the Meet window

    /// A title with its mod's name before it, unless they're the same.
    private func row(_ title: String, from mod: String) -> String { title == name(of: mod) ? title : "\(name(of: mod)): \(title)" }

    var questions: [Row] { (talk?.questions() ?? []).map { Row(text: row(filled($0.sheet.title), from: $0.mod), link: Self.link(to: $0)) } }

    var windows: [Row] {
        (talk?.windows() ?? [:]).sorted { $0.key < $1.key }.map { mod, sheet in Row(text: row(filled(sheet.title), from: mod), link: Self.windowLink + mod) }
    }

    // MARK: Their windows

    static func isLink(_ link: String) -> Bool { link.hasPrefix(windowLink) || link.hasPrefix(questionLink) }

    /// Opens what a link is to. False when it's gone, as one that's been answered is.
    func open(_ link: String, in manager: WindowManager) -> Bool {
        if link.hasPrefix(Self.windowLink) {
            let mod = String(link.dropFirst(Self.windowLink.count))
            guard let sheet = talk?.windows()[mod] else { return false }
            let window = mods[mod] ?? ModSheetWindow()
            window.onPress = { [unowned self] button in talk?.press(button, mod) }
            mods[mod] = window
            window.show(filled(sheet), from: speaker(of: sheet))
            window.open(in: manager)
            return true
        }
        guard let found = talk?.questions().first(where: { Self.link(to: $0) == link }) else { return false }
        asked = found
        question.show(filled(found.sheet), from: speaker(of: found.sheet))
        question.open(in: manager)
        return true
    }

    /// Draws one of its windows, and returns false for any other.
    func draw(_ frame: WindowFrame, in bounds: Rectangle) -> Bool {
        guard let window = ([question] + mods.values).first(where: { $0.frame === frame }) else { return false }
        window.draw(in: bounds)
        return true
    }

    /// Puts what's open in step with the scripts, and closes what's gone. Call each frame.
    func refresh(in manager: WindowManager) {
        if manager.isOpen(question.frame), let last = asked {
            if let now = talk?.questions().first(where: { $0.mod == last.mod && $0.id == last.id }) {
                asked = now
                question.show(filled(now.sheet), from: speaker(of: now.sheet))
            } else {
                manager.close(question.frame)
            }
        }
        guard mods.values.contains(where: { manager.isOpen($0.frame) }) else { return }
        let sheets = talk?.windows() ?? [:]
        for (mod, window) in mods where manager.isOpen(window.frame) {
            if let sheet = sheets[mod] { window.show(filled(sheet), from: speaker(of: sheet)) } else { manager.close(window.frame) }
        }
    }
}
