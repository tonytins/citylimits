import CityLimitsFiles
import Foundation

/// A challenge as its file, `.scn`: the city it starts from, as a `.ctyx` holds one, with a box
/// saying what's asked of the player.
public enum ChallengeFile {
    public static let fileExtension = CityContainer.Kind.challenge.rawValue

    /// Makes a challenge of a scenario in XML, with the city it starts from, whether that's saved or
    /// grown from its seed. `file` is replaced if it's there, as `CityFiles.replaceKeeping` does.
    /// Returns what opening the city said.
    public static func write(_ script: URL, to file: URL) throws(FormatError) -> [String] {
        guard script.pathExtension.lowercased() == ScenarioLoader.fileExtension else {
            throw FormatError("\(script.lastPathComponent) isn't a scenario in XML.")
        }
        guard file.pathExtension.lowercased() == fileExtension else { throw FormatError("\(file.lastPathComponent): a challenge is a .\(fileExtension).") }
        let scenario = try ScenarioLoader.load(script)
        let opened = try ScenarioRunner.open(scenario)
        let container = try container(scenario, city: opened.city)
        // It has to open as a challenge before it's written as one.
        _ = try ScenarioLoader.read(container, file: file)
        guard let kept = try CityFiles.replaceKeeping(file, with: container.encoded()) else { return opened.notes }
        return opened.notes + ["\(file.lastPathComponent) was one this version can't open, and is kept as \(kept.path)."]
    }

    /// The file of a scenario that starts from this city as it stands. A challenge being played on
    /// the city is left out: the file is the challenge not yet begun.
    static func container(_ scenario: Scenario, city: CitySimulation) throws(FormatError) -> CityContainer {
        let text = try ScenarioWriter.text(scenario, citySaved: true)
        try ScenarioLoader.checkSize(text)
        return try city.file(startingAs: CityBoxes.scenario.box(.object([("xml", .string(text))])))
    }

    /// The scenario's XML in a file.
    static func text(_ file: CityContainer) throws(FormatError) -> String {
        guard let box = file[CityBoxes.scenario.type] else { throw FormatError("The file is missing its \(CityBoxes.scenario.type) part, which says what the challenge is.") }
        guard case .string(let text) = try CityBoxes.scenario.read(box).value.field("xml") else {
            throw FormatError("\(CityBoxes.scenario.type): needs the challenge as XML.")
        }
        return text
    }
}
