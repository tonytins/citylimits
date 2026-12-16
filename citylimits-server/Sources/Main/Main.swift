import CityLimitsCommands
import CityLimitsCore
import CityLimitsServer
import Foundation

@main
struct Main {
    static func main() {
        DebugSwitches().bootstrapLogging()
        let programFolder = Bundle.main.executableURL?.deletingLastPathComponent() ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let folders = GameFolders.detect(programFolder: programFolder)
        // Written straight through, as a program waiting for an answer can't wait for a buffer.
        func write(_ line: String, to handle: FileHandle) { try? handle.write(contentsOf: Data((line + "\n").utf8)) }
        let runner = ServerRunner(
            version: GitVersion.version,
            definitions: {
                let loaded = folders.definitions(build: GitVersion.version)
                return (loaded.definitions, (folders.problem.map { [$0] } ?? []) + loaded.problems)
            },
            input: { readLine() },
            output: { write($0, to: .standardOutput) },
            error: { write($0, to: .standardError) })
        exit(runner.run(Array(CommandLine.arguments.dropFirst())))
    }
}
