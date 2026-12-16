/// The text code asks for from one table: a case for each value, whose raw value is the name
/// written after the value's number in the table, as `notSavedTitle` is in `1.notSavedTitle`.
/// A value only a UIScript document shows has no case, since the document asks for its number.
public protocol TextKey: CaseIterable, Sendable, RawRepresentable<String> {
    /// The number of the table, as in its file's name.
    static var table: Int { get }
    /// How many placeholders, such as `%s`, code fills in this value.
    var variables: Int { get }
}

extension TextKey {
    public var variables: Int { 0 }
}

/// What the game tells the player in a notice or a question.
public enum AlertText: String, TextKey {
    public static let table = 2

    case notSavedTitle
    case notSavedDuringDisaster
}
