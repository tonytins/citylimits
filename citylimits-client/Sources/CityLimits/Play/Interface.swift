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

    /// What the windows and the game's own drawing take their colours, font, and text sizes from.
    static let theme: InterfaceTheme = {
        let plain = InterfaceTheme()
        guard let appearance else { return plain }
        for resource in appearance.fonts.values { _ = font(resource) }
        let loaded = fonts
        return plain.withAppearance(appearance, mode: nil) { loaded[$0] }
    }()

    /// The theme in bold, for a heading or a value the game draws itself.
    static let boldTheme: InterfaceTheme = {
        guard let appearance, let resource = appearance.fonts["bold"], let bold = font(resource) else { return theme }
        return theme.withFonts(from: appearance) { _ in bold }
    }()

    /// A window around a view, with its title in bold. Hudini draws a title in the font of the text
    /// under it, so the frame has the bold theme, and the view gets the plain one back.
    static func frame(_ view: UIView, title: String = "") -> WindowFrame {
        let frame = WindowFrame(view: view, title: title)
        frame.theme = boldTheme
        view.theme = theme
        return frame
    }

    private static func file(_ path: String) -> URL? {
        let url = Bundle.module.resourceURL?.appendingPathComponent("Interface").appendingPathComponent(path)
        return url.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }

    // A font that's missing or can't be loaded is reported, and raylib's own stands in.
    private static func font(_ resource: UIScript.FontResource) -> Font? {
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

    /// The windows' bold font with only the characters of `text`, for text bigger than the theme's is
    /// loaded for, or nil, reported, if it can't be loaded. The caller unloads it.
    static func font(for text: String, size: Int) -> Font? {
        let path = "fonts/Figtree-Bold.ttf"
        let needed = Set(text.unicodeScalars).map { Int32($0.value) }.sorted()
        guard let url = file(path), !needed.isEmpty else {
            warn("Interface/\(path) is missing, so the windows' font stands in")
            return nil
        }
        var font = LoadFontEx(url.path, size, needed, needed.count)
        guard IsFontValid(font), font.texture.id != GetFontDefault().texture.id else {
            warn("Interface/\(path) couldn't be loaded, so the windows' font stands in")
            return nil
        }
        GenTextureMipmaps(&font.texture)
        SetTextureFilter(font.texture, .trilinear)
        return font
    }

    /// Releases the fonts. Call before `CloseWindow`, after the last thing is drawn.
    static func unload() {
        for font in fonts.values { UnloadFont(font) }
        fonts.removeAll()
    }

    /// The view of a document. A document that's missing or can't be read is reported, and an
    /// empty one of the given size stands in, so the game goes on without that part of the screen.
    static func view(_ name: String, fallbackSize: Vector2) -> UIView {
        do {
            guard let url = file("\(name).uix") else { throw CocoaError(.fileNoSuchFile) }
            let script = if let appearance { try UIScript(contentsOf: url, appearance: appearance) } else { try UIScript(contentsOf: url) }
            let view = UIView(
                script: script, theme: theme,
                resolveString: { gameText.string(table: $0.table, index: $0.index) }, loadFont: font)
            view.drawButton = { [unowned view] name, bounds, state in
                guard state == .pressed, let style = script.control(named: name)?.style, style == "option" || style == "mode" else { return false }
                drawChosen(view.text(named: name) ?? "", in: bounds, size: style == "mode" ? theme.textSizes.tooltip : theme.textSizes.body)
                return true
            }
            for missing in view.missingImages + view.missingStrings + view.missingFonts {
                warn("Interface/\(name).uix refers to \(missing), which it doesn't have")
            }
            return view
        } catch {
            warn("Interface/\(name).uix couldn't be read, so it's left out: \(error)")
            return UIView(script: empty(fallbackSize), theme: theme)
        }
    }

    // A style can't fill a chosen button differently, so the game draws the chosen one of a row.
    private static func drawChosen(_ label: String, in bounds: Rectangle, size: Int) {
        theme.fillRectangle(bounds, theme.accent)
        theme.drawText(
            label, x: Int(bounds.x + (bounds.width - Float(theme.textWidth(of: label, size: size))) / 2),
            y: Int(bounds.y + (bounds.height - Float(size)) / 2), size: size, color: Palette.onAccent)
    }

    /// Draws the ground of the strip over the bar, across the screen.
    static func drawStrip(top: Float, height: Float) {
        DrawRectangleRec(Rectangle(x: 0, y: top, width: Float(GetScreenWidth()), height: height), theme.panel)
        DrawRectangleRec(Rectangle(x: 0, y: top, width: Float(GetScreenWidth()), height: 1), theme.border)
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
