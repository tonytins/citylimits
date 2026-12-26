import CityLimitsCore
import Foundation
import Synchronization

/// Giving a closed region other rules, as `Region.changeRules` does, on a thread of its own, as
/// its cities are opened and saved first. A program with a window looks at `result` each frame.
public final class RulesChange: Sendable {
    public struct Done: Sendable {
        /// What of the new mods was left out, such as art that's missing.
        public let leftOut: [String]
        /// All there is to warn of, what was left out among it.
        public let warnings: [String]
    }

    private let warnings = Mutex<[String]>([])
    private let finished = Mutex<Result<Done, FormatError>?>(nil)

    /// Nil until it's done. A region that can't have the rules keeps those it had.
    public var result: Result<Done, FormatError>? { finished.withLock { $0 } }

    public init(of folder: URL, to definitions: CityDefinitions) {
        Thread.detachNewThread { [self] in
            let result: Result<Done, FormatError>
            do throws(FormatError) {
                let leftOut = try Region.changeRules(of: folder, to: definitions, installed: definitions) { text in self.warnings.withLock { $0.append(text) } }
                result = .success(Done(leftOut: leftOut, warnings: warnings.withLock { $0 }))
            } catch {
                result = .failure(error)
            }
            finished.withLock { $0 = result }
        }
    }
}
