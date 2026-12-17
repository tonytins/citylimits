import ArgumentParser
import CityLimitsFiles
import Foundation

/// `citylimits-converter`: turns one kind of city or challenge file into another.
struct ConverterCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "citylimits-converter",
        abstract: "Writes a CityLimits city or challenge file as another kind.",
        discussion: """
            The extensions say what each is: .ctyx a city, .scn a challenge, .ctyf either of them as \
            JSON, to look into or to compare, and .cty a Micropolis city, which can only be written.

            Exit codes: 0 done; 1 a file couldn't be read or written; 2 the command line was wrong.
            """,
        version: "CityLimits Converter \(GitVersion.version)")

    @Argument(help: ArgumentHelp("The file to read.", valueName: "from"))
    var source: String

    @Argument(help: ArgumentHelp("The file to write.", valueName: "to"))
    var destination: String

    @Flag(help: "Replace the file to write if it's there.")
    var replace = false

    func convert() throws(FormatError) {
        let file = URL(fileURLWithPath: destination)
        guard replace || !FileManager.default.fileExists(atPath: file.path) else {
            throw FormatError("\(destination) is already there; --replace writes over it.")
        }
        try FileConversion.convert(URL(fileURLWithPath: source), to: file)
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
            try command.convert()
        } catch let problem {
            error("error: \(problem.message)")
            return Exit.failure
        }
        output("Wrote \(command.destination)")
        return Exit.success
    }
}
