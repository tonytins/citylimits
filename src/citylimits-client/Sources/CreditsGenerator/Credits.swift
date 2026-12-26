import Foundation

/// Who worked on CityLimits, out of its Git history: everyone who wrote a commit, or is named in one
/// as a co-author, with how many they had a part in, the most first. AI models and tools are named as
/// co-authors too, and are kept apart from the people.
struct Credits: Equatable {
    struct Credit: Equatable {
        let name: String
        var commits: Int
    }

    private(set) var people: [Credit] = []
    private(set) var models: [Credit] = []

    /// What `git log` is asked for: each commit's author, then its co-authors as their trailers have
    /// them, a name and an address a line, and a line of its own at the end. `.mailmap`, if the
    /// repository has one, settles what authors are called.
    static let logFormat = "%aN <%aE>%n%(trailers:key=Co-Authored-By,valueonly)" + end
    private static let end = "--end--"

    // The addresses AI models and tools sign with.
    private static let modelAddresses: Set = [
        "noreply@anthropic.com", "223556219+copilot@users.noreply.github.com", "kilo@local", "noreply@openai.com", "cursoragent@cursor.com",
    ]

    init(log: String) {
        var inCommit = Set<String>()
        for line in log.split(whereSeparator: \.isNewline) {
            if line == Self.end {
                inCommit = []
                continue
            }
            // A name can have a `<` in it, and an address can't.
            guard let open = line.lastIndex(of: "<"), line.last == ">" else { continue }
            let name = String(line[..<open].filter { !$0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } })
                .trimmingCharacters(in: .whitespaces)
            // Bots that keep the repository, such as `dependabot[bot]`, are neither.
            guard !name.isEmpty, !name.hasSuffix("[bot]"), inCommit.insert(name.lowercased()).inserted else { continue }
            if Self.modelAddresses.contains(line[line.index(after: open)...].dropLast().lowercased()) {
                Self.count(name, in: &models)
            } else {
                Self.count(name, in: &people)
            }
        }
        for list in [\Credits.people, \.models] {
            self[keyPath: list].sort { ($1.commits, $0.name) < ($0.commits, $1.name) }
        }
    }

    private static func count(_ name: String, in credits: inout [Credit]) {
        if let known = credits.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
            credits[known].commits += 1
        } else {
            credits.append(Credit(name: name, commits: 1))
        }
    }

    /// The Swift the game is built with.
    var source: String {
        func list(_ credits: [Credit]) -> String {
            credits.isEmpty ? "[]" : "[\n" + credits.map { "        (\($0.name.debugDescription), \($0.commits)),\n" }.joined() + "    ]"
        }
        return """
            // Made by CreditsGenerator from the Git history as it was at this build.
            enum GitCredits {
                static let people: [(name: String, commits: Int)] = \(list(people))
                static let models: [(name: String, commits: Int)] = \(list(models))
            }

            """
    }
}
