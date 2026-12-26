import CityLimitsAgent
import CityLimitsCommands
import CityLimitsCore
import Foundation

@main
struct Main {
    static func main() {
        DebugSwitches().bootstrapLogging()
        let programFolder = Bundle.main.executableURL?.deletingLastPathComponent() ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        // Written straight through, as whoever reads the news waits for each line.
        func write(_ line: String, to handle: FileHandle) { try? handle.write(contentsOf: Data((line + "\n").utf8)) }
        let runner = AgentRunner(
            version: GitVersion.version, folder: AgentFolder(GameFolders.detect(programFolder: programFolder)),
            input: { readLine() }, output: { write($0, to: .standardOutput) }, error: { write($0, to: .standardError) })
        exit(runner.run(Array(CommandLine.arguments.dropFirst())))
    }
}
