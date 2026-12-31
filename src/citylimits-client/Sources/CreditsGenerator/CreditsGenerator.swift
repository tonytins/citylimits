import Foundation

/// Writes who worked on CityLimits as Swift, for About CityLimits: `CreditsGenerator <folder> <file>`,
/// a folder in the repository and the file to write. Without the history, as in a source archive,
/// it writes that nobody is known and says so, and the game still builds.
@main
enum CreditsGenerator {
    static func main() throws {
        let arguments = CommandLine.arguments.dropFirst()
        guard arguments.count == 2, let folder = arguments.first, let file = arguments.last else {
            say("error: usage: CreditsGenerator <folder in the repository> <file to write>")
            exit(2)
        }
        var log = ""
        do {
            if try git(["rev-parse", "--is-shallow-repository"], in: folder).hasPrefix("true") {
                say("warning: this clone has only part of the history, so About City Limits may miss people.")
            }
            log = try git(["log", "--format=" + Credits.logFormat], in: folder)
        } catch {
            say("warning: About City Limits will name nobody, as the Git history couldn't be read: \(error)")
        }
        let source = Credits(log: log).source
        // Written only when it's different, so a commit by somebody known doesn't build more than it has to.
        if (try? String(contentsOfFile: file, encoding: .utf8)) != source {
            try source.write(toFile: file, atomically: true, encoding: .utf8)
        }
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static func say(_ line: String) { FileHandle.standardError.write(Data((line + "\n").utf8)) }

    private static func git(_ arguments: [String], in folder: String) throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", folder] + arguments
        // Git sets some of these in a hook, and they'd name another repository. SwiftPM may set
        // DEVELOPER_DIR to a toolchain that Apple's git can't use.
        process.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") && $0.key != "DEVELOPER_DIR" }
        process.standardOutput = output
        try process.run()
        let said = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(description: "git \(arguments[0]) ended with \(process.terminationStatus)") }
        return String(decoding: said, as: UTF8.self)
    }
}
