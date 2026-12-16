import CityLimitsText
import Foundation

extension GameText {
    /// The game's own text, read from its tables.
    static let english = GameText(
        folder: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CityLimits/Resources/Text/english.dir"))
}
