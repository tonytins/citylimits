import Foundation
import PackagePlugin

/// Has CreditsGenerator write who worked on CityLimits each time there's a new commit.
@main
struct CreditsPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let output = context.pluginWorkDirectoryURL.appending(path: "GitCredits.swift")
        // The package is in `src/`, in the repository.
        let root = context.package.directoryURL.deletingLastPathComponent().deletingLastPathComponent()
        let git = gitFolder(in: root)
        return [
            .buildCommand(
                displayName: "Reading who worked on City Limits",
                executable: try context.tool(named: "CreditsGenerator").url,
                arguments: [root.path(percentEncoded: false), output.path(percentEncoded: false)],
                // One that isn't there would stop the build.
                inputFiles: [git.appending(path: "HEAD"), git.appending(path: "logs/HEAD"), root.appending(path: ".mailmap")]
                    .filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) },
                outputFiles: [output])
        ]
    }

    // In a worktree, `.git` is a file that says where the folder is.
    private func gitFolder(in root: URL) -> URL {
        let entry = root.appending(path: ".git")
        guard let text = try? String(contentsOf: entry, encoding: .utf8), text.hasPrefix("gitdir:") else { return entry }
        return URL(filePath: text.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: root)
    }
}
