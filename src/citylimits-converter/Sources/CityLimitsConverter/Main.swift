import Foundation

@main
struct Main {
    static func main() {
        func write(_ line: String, to handle: FileHandle) { try? handle.write(contentsOf: Data((line + "\n").utf8)) }
        let runner = ConverterRunner(output: { write($0, to: .standardOutput) }, error: { write($0, to: .standardError) })
        exit(runner.run(Array(CommandLine.arguments.dropFirst())))
    }
}
