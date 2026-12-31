import CityLimitsContent
import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Logging
import Raylib

/// The game's UIScript documents, in `Resources/Interface`, and the look they share, which
/// `appearance.xml` beside them sets. Used once the window is open, since the look has a font.
@MainActor
enum Interface {
    // Letters, accents, and the punctuation a name or a mod's text may hold. raylib loads only
    // ASCII unless told. The last two are the icons for players and agents.
    private static let characters: [Int32] = [0x20...0x7E, 0xA0...0x17F, 0x2013...0x2026, 0x20AC...0x20AC, 0xE000...0xE001].flatMap { Array($0) }

    private static var fonts: [UIScript.FontResource: Font] = [:]

    // One that can't be read is reported, and leaves Hudini's own look. The windows need its
    // styles, so they're left out too.
    private static let appearance: Appearance? = {
        do {
            guard let url = file("appearance.xml") else { throw CocoaError(.fileNoSuchFile) }
            let appearance = try Appearance(contentsOf: url)
            for attribute in appearance.ignoredAttributes { warn("Interface/appearance.xml has \(attribute), which isn't known") }
            return appearance
        } catch {
            warn("Interface/appearance.xml couldn't be read, so the game's windows can't be shown: \(error)")
            return nil
        }
    }()

    // MARK: Size

    /// The sizes the settings offer, in percent.
    nonisolated static let sizes = [100, 125, 150, 200]
    // The least the interface can do with, in its own units: the bar's width, and the tallest window
    // with some of the city beside it.
    nonisolated private static let room = SIMD2(800, 576)

    /// The size the player chose, in percent. A window with no room for it has the largest it does have
    /// room for, until it's bigger.
    static var chosenSize = 100

    /// Whether menus slide in from the side and what's on them moves, which the player can turn off.
    static var slidesMenus = true

    /// How much larger than its documents the interface is drawn. What's in the interface goes by its
    /// own units, and the city by the screen's pixels.
    static private(set) var scale = InterfaceScale.normal

    /// The screen's size in the interface's units, up to the next whole one, so that what's placed by
    /// it is on a whole one too.
    static var screen: Vector2 {
        let size = scale.screenSize
        return Vector2(x: size.x.rounded(.up), y: size.y.rounded(.up))
    }

    /// Where the pointer is, in the interface's units.
    static var pointer: Vector2 { scale.pointer }

    /// Whether a screen this many pixels across and down has room for the interface at `size`.
    nonisolated static func fits(_ size: Int, onScreen width: Int, _ height: Int) -> Bool {
        room.x * size <= width * 100 && room.y * size <= height * 100
    }

    /// The largest of the sizes that's no more than the one `chosen` and has room, or 100.
    nonisolated static func size(for chosen: Int, onScreen width: Int, _ height: Int) -> Int {
        sizes.last { $0 <= chosen && fits($0, onScreen: width, height) } ?? sizes[0]
    }

    /// Handles a frame's input, or opens or places windows, in the interface's units. The size is only
    /// changed here, so it's the same from a frame's input to its drawing.
    static func update<Result>(_ body: () throws -> Result) rethrows -> Result {
        let size = size(for: chosenSize, onScreen: GetScreenWidth(), GetScreenHeight())
        let fitting = InterfaceScale(Float(size) / 100)
        if fitting != scale { resize(to: fitting) }
        return try scale.apply(body)
    }

    // Text is only sharp in a font loaded at the size it's drawn, so every view has to be given new ones.
    private static func resize(to new: InterfaceScale) {
        scale = new
        guard made != nil else { return }
        let old = fonts
        fonts = [:]
        made = nil
        shown.removeAll { $0.view == nil }
        for each in shown {
            guard let view = each.view else { continue }
            let theme = each.isOnSky ? skyTheme : theme
            if let frame = each.frame { frame.theme = theme }
            view.theme = theme
            view.reloadFonts(font)
        }
        // Once they all have their fonts, as one may be fitted to another.
        for each in shown {
            guard let view = each.view else { continue }
            for (_, refit) in each.refits { refit(view) }
        }
        for font in old.values { UnloadFont(font) }
    }

    /// Has `refit` done again when the size changes, in place of the last one with the same `name`, for
    /// what a view was given that goes by how wide its text is.
    static func whenResized(_ view: UIView, _ name: String, _ refit: @escaping (UIView) -> Void) {
        guard let index = shown.firstIndex(where: { $0.view === view }) else { return }
        shown[index].refits.removeAll { $0.name == name }
        shown[index].refits.append((name, refit))
    }

    // A view, and what it needs when the size changes.
    private struct Shown {
        weak var view: UIView?
        weak var frame: WindowFrame?
        let isOnSky: Bool
        var refits: [(name: String, refit: (UIView) -> Void)] = []
    }

    private static var shown: [Shown] = []

    /// Darkens everything so far, for a window that has to be answered first.
    static func dim() { DrawRectangleV(.zero, screen, theme.overlay) }

    // MARK: Look

    private struct Look {
        let windows, bold, sign, sky: InterfaceTheme
    }

    private static var made: Look?

    // Made when it's first asked for, and again at another size.
    private static var look: Look {
        if let made { return made }
        let new = makeLook()
        made = new
        return new
    }

    private static func makeLook() -> Look {
        let plain = InterfaceTheme()
        var windows = plain
        if let appearance {
            for resource in appearance.fonts.values { _ = font(resource) }
            let (loaded, scale) = (fonts, scale)
            windows = plain.withAppearance(appearance, mode: nil) { loaded[$0.scaled(by: scale)] }
        }
        func theme(in name: String) -> InterfaceTheme {
            guard let appearance, let resource = appearance.fonts[name], let named = font(resource) else { return windows }
            return windows.withFonts(from: appearance) { _ in named }
        }
        return Look(
            windows: windows, bold: theme(in: "bold"), sign: theme(in: "sign"),
            sky: InterfaceTheme(
                accent: Palette.skylineWindow, font: windows.font, titleFont: windows.titleFont, fontSpacing: windows.fontSpacing, cornerRadius: windows.cornerRadius))
    }

    /// What the windows and the game's own drawing take their colours, font, and text sizes from. Ask
    /// for it each time rather than keep it: its fonts are gone once the size changes.
    static var theme: InterfaceTheme { look.windows }

    /// The theme in bold, for a heading or a value the game draws itself.
    static var boldTheme: InterfaceTheme { look.bold }

    /// The theme in the font of the town's sign, on the main menu and in Milestones.
    static var signTheme: InterfaceTheme { look.sign }

    /// For a view over the sky, where the windows' accent wouldn't show around a control Tab is on.
    static var skyTheme: InterfaceTheme { look.sky }

    /// A window around a view.
    static func frame(_ view: UIView, title: String = "") -> WindowFrame {
        let frame = WindowFrame(view: view, title: title)
        if let index = shown.firstIndex(where: { $0.view === view }) { shown[index].frame = frame }
        return frame
    }

    /// Whether the main menu, or the look every window needs, is missing.
    static var isMissing: Bool { file("appearance.xml") == nil || file("mainmenu.uix") == nil }

    private static func file(_ path: String) -> URL? {
        let url = resources.appendingPathComponent("Interface").appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // The font at the size the interface is drawn at. One that's missing or can't be loaded is reported,
    // and raylib's own stands in.
    private static func font(_ unscaled: UIScript.FontResource) -> Font? {
        let resource = unscaled.scaled(by: scale)
        if let loaded = fonts[resource] { return loaded }
        guard let url = file(resource.path) else {
            warn("Interface/\(resource.path) is missing, so raylib's font stands in")
            return nil
        }
        var font = LoadFontEx(url.path, resource.size, characters, characters.count)
        guard IsFontValid(font), font.texture.id != GetFontDefault().texture.id else {
            warn("Interface/\(resource.path) couldn't be loaded, so raylib's font stands in")
            return nil
        }
        // Text is drawn smaller than the font is loaded, where thin strokes drop out without these.
        GenTextureMipmaps(&font.texture)
        SetTextureFilter(font.texture, .trilinear)
        fonts[resource] = font
        return font
    }

    /// Releases the fonts. Call before `CloseWindow`, after the last thing is drawn.
    static func unload() {
        for font in fonts.values { UnloadFont(font) }
        fonts.removeAll()
        made = nil
    }

    /// The view of a document. A document that's missing or can't be read is reported, and an
    /// empty one of the given size stands in, so the game goes on without that part of the screen. One
    /// that's `onSky` has the look for it.
    static func view(_ name: String, fallbackSize: Vector2, onSky: Bool = false) -> UIView {
        let view = document(name, fallbackSize: fallbackSize, theme: onSky ? skyTheme : theme)
        shown.removeAll { $0.view == nil }
        shown.append(Shown(view: view, isOnSky: onSky))
        return view
    }

    private static func document(_ name: String, fallbackSize: Vector2, theme: InterfaceTheme) -> UIView {
        do {
            guard let url = file("\(name).uix") else { throw CocoaError(.fileNoSuchFile) }
            let script = if let appearance { try UIScript(contentsOf: url, appearance: appearance) } else { try UIScript(contentsOf: url) }
            let view = UIView(
                script: script, theme: theme,
                resolveString: { gameText.string(table: $0.table, index: $0.index) }, loadFont: font)
            for missing in view.missingImages + view.missingStrings + view.missingFonts {
                warn("Interface/\(name).uix refers to \(missing), which it doesn't have")
            }
            return view
        } catch {
            warn("Interface/\(name).uix couldn't be read, so it's left out: \(error)")
            return UIView(script: empty(fallbackSize), theme: theme)
        }
    }

    /// Text cut short to fit `width`, with an ellipsis when it was.
    static func shortened(_ text: String, size: Int, to width: Float, theme: InterfaceTheme = theme) -> String {
        func fits(_ text: String) -> Bool { Float(theme.textWidth(of: text, size: size)) <= width }
        guard !fits(text) else { return text }
        var kept = text
        while !kept.isEmpty, !fits(kept + "…") { kept.removeLast() }
        return kept + "…"
    }

    private static func empty(_ size: Vector2) -> UIScript {
        let text = #"<UIScript version="1"><Window width="\#(Int(size.x))" height="\#(Int(size.y))"/></UIScript>"#
        // A document this plain always reads; if it somehow didn't, there'd be nothing to show.
        guard let script = try? UIScript(data: Data(text.utf8)) else { preconditionFailure("an empty UIScript document didn't read") }
        return script
    }
}

/// The folder of the game's own art, documents, and licences.
let resources = ResourceFolder.named("CityLimits_CityLimits")

/// The game's text, which the core's package carries.
let gameText = GameText.english

/// Logs a warning in the game's log.
func warn(_ line: String) {
    gameLog.warning("\(line)")
}

/// The game's log, through swift-log; `DebugSwitches` sends it to stderr at its level.
let gameLog = Logger(label: "citylimits.game")

/// How the bar and the windows write money and counts.
enum Figures {
    /// An amount of money, such as $20,000 or -$1,500.
    static func money(_ amount: Int) -> String {
        amount < 0 ? "-$\(NewsDesk.grouped(-amount))" : "$\(NewsDesk.grouped(amount))"
    }

    /// An amount of money gained or lost, such as +$244 or -$774.
    static func change(_ amount: Int) -> String { amount > 0 ? "+" + money(amount) : money(amount) }

    static func count(_ value: Int) -> String { NewsDesk.grouped(value) }

    /// A whole number the player typed, with the dollar sign and commas the game writes or without.
    static func typed(_ text: String?) -> Int? {
        let digits = (text ?? "").filter { !"$, ".contains($0) }
        guard !digits.isEmpty, digits.allSatisfy({ ("0"..."9").contains($0) }) else { return nil }
        return Int(digits)
    }
}

extension Figures {
    /// A month as the bar shows it, such as 03/1922.
    static func month(_ date: GameDate) -> String { gameText.string(SharedText.month, date.month, date.year) }

    /// The city's month and its age, such as 03/1922, 12 years old.
    static func monthAndAge(_ city: CitySimulation) -> String {
        let age = city.date.year - city.foundedYear
        let words = switch age {
        case 0: gameText.string(SharedText.foundedThisYear)
        case 1: gameText.string(SharedText.oneYearOld)
        default: gameText.string(SharedText.yearsOld, age)
        }
        return "\(month(city.date)), \(words)"
    }

    /// Who the population is, by the kind of zone they fill.
    static func breakdown(_ census: CityCensus) -> String {
        gameText.string(
            SharedText.breakdown, count(census.residentPopulation), count(census.commercialPopulation), count(census.industrialPopulation))
    }
}

extension Disaster {
    /// How a window names it.
    var title: String {
        switch self {
        case .fire: gameText.string(SharedText.fire)
        case .flood: gameText.string(SharedText.flood)
        case .earthquake: gameText.string(SharedText.earthquake)
        case .meltdown: gameText.string(SharedText.meltdown)
        case .planeCrash: gameText.string(SharedText.planeCrash)
        case .shipwreck: gameText.string(SharedText.shipwreck)
        case .tornado: gameText.string(SharedText.tornado)
        case .monster: gameText.string(SharedText.monster)
        }
    }
}

extension Side {
    /// How a window names it. Its `name` is for saves and specs.
    var title: String {
        switch self {
        case .north: gameText.string(SharedText.north)
        case .east: gameText.string(SharedText.east)
        case .south: gameText.string(SharedText.south)
        case .west: gameText.string(SharedText.west)
        }
    }
}
