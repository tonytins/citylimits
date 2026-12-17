import CityLimitsCommands
import CityLimitsCore
import CityLimitsServer
import Foundation
import Synchronization

@main
struct Main {
    static func main() {
        DebugSwitches().bootstrapLogging()
        // Nobody reading what it says any more is no reason to stop.
        signal(SIGPIPE, SIG_IGN)
        let programFolder = Bundle.main.executableURL?.deletingLastPathComponent() ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let folders = GameFolders.detect(programFolder: programFolder)
        // Written straight through, as a program waiting for an answer can't wait for a buffer.
        func write(_ line: String, to handle: FileHandle) { try? handle.write(contentsOf: Data((line + "\n").utf8)) }
        let input = InputLines()
        let runner = ServerRunner(
            version: GitVersion.version,
            definitions: { mods in
                let loaded = folders.definitions(build: GitVersion.version, mods: mods)
                return (loaded.definitions, (folders.problem.map { [$0] } ?? []) + loaded.problems)
            },
            input: { input.next() },
            output: { write($0, to: .standardOutput) },
            error: { write($0, to: .standardError) })
        exit(runner.run(Array(CommandLine.arguments.dropFirst())))
    }
}

/// The lines of the standard input. `readLine` holds C's lock on it while it waits, and on Linux
/// `exit` waits for that lock, so a server told to stop by a signal would never end.
private final class InputLines: Sendable {
    private static let chunkBytes = 4096
    private let waiting = Mutex<[UInt8]>([])

    /// The next line, or nil at the end. The last needs no line break.
    func next() -> String? {
        waiting.withLock { waiting in
            // Only what's new is searched, so a long line doesn't take ever longer.
            var searched = 0
            while true {
                if let end = waiting[searched...].firstIndex(of: UInt8(ascii: "\n")) {
                    defer { waiting.removeFirst(end + 1) }
                    return String(decoding: waiting[..<end], as: UTF8.self)
                }
                searched = waiting.count
                var chunk = [UInt8](repeating: 0, count: Self.chunkBytes)
                let count = read(STDIN_FILENO, &chunk, chunk.count)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else {
                    defer { waiting = [] }
                    return waiting.isEmpty ? nil : String(decoding: waiting, as: UTF8.self)
                }
                waiting += chunk[..<count]
            }
        }
    }
}
