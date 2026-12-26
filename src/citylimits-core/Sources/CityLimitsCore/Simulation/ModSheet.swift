/// What a mod's script has to show the mayor, in a window: some words, some figures, and some buttons. A question
/// is one, whose buttons are its answers, and so is a window of the mod's own. It has `{city}`, `{mayor}`, and
/// `{year}` in it still, for whoever shows it to fill in.
public struct ModSheet: Hashable, Sendable {
    /// A line of figures: what it is, and how it stands.
    public struct Figure: Hashable, Sendable {
        public var label: String
        public var value: String

        public init(_ label: String, _ value: String) { (self.label, self.value) = (label, value) }
    }

    public struct Button: Hashable, Sendable {
        /// What the script knows it by.
        public var id: String
        public var text: String
        /// Whether it can be pressed. One that can't is shown, but dimmed.
        public var isEnabled: Bool

        public init(_ id: String, _ text: String, isEnabled: Bool = true) { (self.id, self.text, self.isEnabled) = (id, text, isEnabled) }
    }

    public static let maxTitleLength = 40
    public static let maxTextLength = 320
    /// How many lines the text may be broken into, so a window of them fits the smallest screen.
    public static let mostLines = 5
    public static let mostFigures = 8
    public static let maxLabelLength = 24
    public static let maxValueLength = 32
    public static let mostButtons = 6
    public static let maxButtonLength = 24
    /// How much it may come to in all, in bytes of `json`, since a character can be made of any number of marks. It
    /// has to fit in a line to a region's player.
    public static let maxBytes = 6000

    public var title: String
    /// The id of the petitioner or the advisor who's speaking, for their name and portrait, or nil for nobody.
    public var from: String?
    public var text: String
    public var figures: [Figure]
    public var buttons: [Button]

    public init(title: String, from: String? = nil, text: String = "", figures: [Figure] = [], buttons: [Button] = []) {
        (self.title, self.from, self.text, self.figures, self.buttons) = (title, from, text, figures, buttons)
    }

    /// Whether it has a button by this id that can be pressed.
    public func canPress(_ button: String) -> Bool { buttons.contains { $0.id == button && $0.isEnabled } }

    /// Whether text is 1 to `length` characters, on one line, with no space around it.
    public static func isLine(_ text: String, upTo length: Int) -> Bool {
        (1...length).contains(text.count) && text == text.trimmingWhitespace && !text.unicodeScalars.contains(where: isBreak)
    }

    private static func isBreak(_ scalar: Unicode.Scalar) -> Bool {
        [.control, .lineSeparator, .paragraphSeparator].contains(scalar.properties.generalCategory)
    }

    /// What's wrong with it, or nil when it can be shown.
    public var problem: String? {
        guard Self.isLine(title, upTo: Self.maxTitleLength) else { return "its title needs 1 to \(Self.maxTitleLength) characters, on one line" }
        guard from.map(SpecFormat.isValidOrdinanceId) != false else { return "'\(from ?? "")' can't name a petitioner or an advisor" }
        guard text.count <= Self.maxTextLength, text.count(where: { $0 == "\n" }) < Self.mostLines, text == text.trimmingWhitespace,
            !text.unicodeScalars.contains(where: { $0 != "\n" && Self.isBreak($0) })
        else { return "its text can have \(Self.maxTextLength) characters, on up to \(Self.mostLines) lines, with no space around it" }
        guard figures.count <= Self.mostFigures else { return "it can have \(Self.mostFigures) figures" }
        for figure in figures {
            guard Self.isLine(figure.label, upTo: Self.maxLabelLength) else { return "a figure's label needs 1 to \(Self.maxLabelLength) characters, on one line" }
            guard Self.isLine(figure.value, upTo: Self.maxValueLength) else { return "a figure's value needs 1 to \(Self.maxValueLength) characters, on one line" }
        }
        guard buttons.count <= Self.mostButtons else { return "it can have \(Self.mostButtons) buttons" }
        for button in buttons {
            guard SpecFormat.isValidOrdinanceId(button.id) else { return "'\(button.id)' can't name a button: it needs 1 to 64 letters and digits, starting with a letter" }
            guard Self.isLine(button.text, upTo: Self.maxButtonLength) else { return "a button's text needs 1 to \(Self.maxButtonLength) characters, on one line" }
        }
        guard Set(buttons.map(\.id)).count == buttons.count else { return "two of its buttons have the same id" }
        guard json.line().utf8.count <= Self.maxBytes else { return "it comes to more than \(Self.maxBytes) bytes" }
        return nil
    }

    // MARK: As JSON

    /// It for a save, or for a line to a region's player.
    public var json: JSON { .object(fields) }

    var fields: [(key: String, value: JSON)] {
        [("title", .string(title))] + (from.map { [("from", .string($0))] } ?? []) + [
            ("text", .string(text)),
            ("figures", .array(figures.map { .object([("label", .string($0.label)), ("value", .string($0.value))]) })),
            ("buttons", .array(buttons.map { .object([("id", .string($0.id)), ("text", .string($0.text)), ("enabled", .bool($0.isEnabled))]) })),
        ]
    }

    /// Reads what `json` wrote.
    public init(_ json: JSON, at path: String = "") throws(FormatError) {
        var fields = try JSONFields(json, at: path)
        try self.init(&fields)
    }

    init(_ fields: inout JSONFields) throws(FormatError) {
        title = try fields.requiredString("title")
        from = try fields.string("from")
        text = try fields.requiredString("text")
        (figures, buttons) = ([], [])
        for (index, item) in try fields.requiredArray("figures").enumerated() {
            var figure = try JSONFields(item, at: "\(fields.at("figures"))[\(index)]")
            figures.append(Figure(try figure.requiredString("label"), try figure.requiredString("value")))
        }
        for (index, item) in try fields.requiredArray("buttons").enumerated() {
            var button = try JSONFields(item, at: "\(fields.at("buttons"))[\(index)]")
            buttons.append(Button(try button.requiredString("id"), try button.requiredString("text"), isEnabled: try button.bool("enabled") ?? true))
        }
        if let problem { throw FormatError("\(fields.path.isEmpty ? "It" : fields.path): \(problem).") }
    }
}

/// Something a mod's script has asked the mayor, which waits in the city until it's answered or taken back.
public struct ModQuestion: Hashable, Sendable {
    /// How many one mod may have waiting at once.
    public static let mostPerMod = 5

    /// The id of the mod whose it is.
    public var mod: String
    /// What the mod knows it by. Asking another by the same id takes its place.
    public var id: String
    /// Its buttons are the answers.
    public var sheet: ModSheet

    public init(mod: String, id: String, _ sheet: ModSheet) { (self.mod, self.id, self.sheet) = (mod, id, sheet) }

    /// What's wrong with it, or nil when it can be asked.
    public var problem: String? {
        guard SpecFormat.isValidId(mod) else { return "'\(mod)' can't name a mod" }
        guard SpecFormat.isValidOrdinanceId(id) else { return "'\(id)' can't name a question: it needs 1 to 64 letters and digits, starting with a letter" }
        if let problem = sheet.problem { return problem }
        // One with no answer to give would wait for good.
        return sheet.buttons.contains(where: \.isEnabled) ? nil : "it needs an answer that can be picked"
    }
}

extension CitySimulation {
    /// Has a question of a mod's wait for the mayor, in place of the one with its id. False when it
    /// can't be asked, or the mod has as many waiting as it may. Nothing in the city goes by it, so it's no command, and only whoever runs the scripts asks.
    public func ask(_ question: ModQuestion) -> Bool {
        guard question.problem == nil else { return false }
        if let index = modQuestions.firstIndex(where: { $0.mod == question.mod && $0.id == question.id }) {
            modQuestions[index] = question
            return true
        }
        guard modQuestions.count(where: { $0.mod == question.mod }) < ModQuestion.mostPerMod else { return false }
        modQuestions.append(question)
        return true
    }

    /// Takes a question away, answered or not. False when it wasn't there.
    @discardableResult
    public func withdrawQuestion(_ id: String, of mod: String) -> Bool {
        guard let index = modQuestions.firstIndex(where: { $0.mod == mod && $0.id == id }) else { return false }
        modQuestions.remove(at: index)
        return true
    }
}
