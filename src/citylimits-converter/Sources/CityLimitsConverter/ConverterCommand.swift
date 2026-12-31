import ArgumentParser
import CityLimitsFiles
import Foundation

/// `citylimits-converter`: turns one kind of city or challenge file into another, and early ones into
/// finished ones.
struct ConverterCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "citylimits-converter",
        abstract: "Makes cities and challenges from before City Limits 0.8 ones it opens, or writes one as another kind.",
        discussion: """
            The extensions say what each is: .ctyx a city, .scn a challenge, .ctyf either of them as \
            JSON, to look into or to compare, and .cty a Micropolis city, which can only be written.

            A .ctyx or .scn from CityLimits 0.6 or 0.7 is written as this version has it. Give a \
            folder, such as your Cities or a region, to have a copy of it with every one in it so. \
            What you give is never changed.

            Exit codes: 0 done; 1 a file couldn't be read or written; 2 the command line was wrong.
            """,
        version: "CityLimits Converter \(GitVersion.version)")

    @Argument(help: ArgumentHelp("The file or folder to read.", valueName: "from"))
    var source: String

    @Argument(help: ArgumentHelp("The file or folder to write.", valueName: "to"))
    var destination: String

    @Flag(help: "Replace the file to write if it's there. A folder never is.")
    var replace = false

    /// Does it, and returns what there is to say and what went wrong.
    func convert() throws(FormatError) -> (said: String, problems: [String]) {
        let file = URL(fileURLWithPath: destination), from = URL(fileURLWithPath: source)
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(atPath: source, isDirectory: &isFolder), isFolder.boolValue {
            let report = try FolderConversion.convert(from, to: file)
            return ("Wrote \(destination), with \(report.moved) early \(report.moved == 1 ? "file made a finished one" : "files made finished ones")", report.problems)
        }
        guard from.resolvingSymlinksInPath().standardizedFileURL != file.resolvingSymlinksInPath().standardizedFileURL else {
            throw FormatError("\(destination) is the file to read; give another name.")
        }
        guard replace || !FileManager.default.fileExists(atPath: file.path) else {
            throw FormatError("\(destination) is already there; --replace writes over it.")
        }
        try FileConversion.convert(from, to: file)
        return ("Wrote \(destination)", [])
    }
}

/// The command line, run apart from the program so tests can run it as a script does.
struct ConverterRunner {
    private enum Exit { static let success: Int32 = 0, failure: Int32 = 1, usage: Int32 = 2 }

    let output: (String) -> Void
    let error: (String) -> Void

    /// Runs the command line, without the program's name, and returns the exit code.
    func run(_ arguments: [String]) -> Int32 {
        let command: ConverterCommand
        do {
            command = try ConverterCommand.parse(arguments)
        } catch let refusal {
            // Help and the version come this way too.
            let asked = ConverterCommand.exitCode(for: refusal) == .success
            (asked ? output : error)(ConverterCommand.fullMessage(for: refusal))
            return asked ? Exit.success : Exit.usage
        }
        do throws(FormatError) {
            let (said, problems) = try command.convert()
            output(said)
            for problem in problems { error("error: \(problem)") }
            return problems.isEmpty ? Exit.success : Exit.failure
        } catch let problem {
            error("error: \(problem.message)")
            return Exit.failure
        }
    }
}
