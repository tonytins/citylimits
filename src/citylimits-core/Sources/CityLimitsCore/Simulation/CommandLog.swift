import Foundation

/// What players did to a city, in order, each command at the step it was taken, with checksums
/// along the way. The same city replayed from its log comes out as it was played.
public struct CommandLog: Equatable, Sendable {
    /// The most steps a log covers, so one from outside can't keep a replay running for good.
    public static let maxSteps = 100_000
    static let header = "citylimits-log 1"

    public enum Entry: Hashable, Sendable {
        case command(CityCommand)
        /// What the city's checksum was before its next step.
        case checksum(UInt64)
        /// What a mod's script remembers from here on, or nil for nothing. No checksum covers it.
        case memory(mod: String, String?)
    }

    /// The step the city was at when the log began, and its checksum then.
    public let startStep: Int
    public let startChecksum: UInt64
    public private(set) var entries: [(step: Int, entry: Entry)] = []

    /// Begins a log of a city as it stands. Its first entry is which disasters may strike, as no
    /// save holds that. Begin from a city just opened from a save, or just founded, to replay it.
    public init(of city: CitySimulation) {
        startStep = city.tickCount
        startChecksum = city.checksum()
        entries = [(startStep, .command(.setDisasters(city.randomDisasters)))]
    }

    /// Writes down a command the city took. Set it as the city's `onCommand`.
    public mutating func record(_ command: CityCommand, at step: Int) {
        entries.append((step, .command(command)))
    }

    /// Writes down the city's checksum, for a replay to compare.
    public mutating func recordChecksum(of city: CitySimulation) {
        entries.append((city.tickCount, .checksum(city.checksum())))
    }

    /// Whether nothing has happened since the log began, so there's nothing to play again.
    public var isFresh: Bool {
        entries.allSatisfy { step, entry in
            if step != startStep { return false }
            return switch entry {
            case .checksum, .command(.setDisasters): true
            case .command, .memory: false
            }
        }
    }

    /// Plays the log again on the city it began from, and leaves the city at the last entry's
    /// step. It stops at the first thing that doesn't go as it went, and says what.
    public func replay(on city: CitySimulation) throws(FormatError) {
        guard city.tickCount == startStep else {
            throw FormatError("The log begins at step \(startStep), but the city is at step \(city.tickCount).")
        }
        guard city.checksum() == startChecksum else { throw FormatError("The city isn't the one the log begins from.") }
        for (step, entry) in entries {
            guard step >= city.tickCount else { throw FormatError("The log goes back from step \(city.tickCount) to step \(step).") }
            guard step - startStep <= Self.maxSteps else { throw FormatError("The log runs over \(Self.maxSteps) steps.") }
            city.run(steps: step - city.tickCount)
            switch entry {
            case .command(let command):
                guard city.perform(command).wasTaken else {
                    throw FormatError("At step \(step), the city refused a command it took before: \(command.line)")
                }
            case .checksum(let expected):
                guard city.checksum() == expected else { throw FormatError("By step \(step), the city isn't as it was played.") }
            case .memory(let mod, let memory): city.remember(memory, forScriptOf: mod)
            }
        }
    }

    public static func == (lhs: CommandLog, rhs: CommandLog) -> Bool {
        lhs.startStep == rhs.startStep && lhs.startChecksum == rhs.startChecksum
            && lhs.entries.elementsEqual(rhs.entries) { $0.step == $1.step && $0.entry == $1.entry }
    }
}

// MARK: - As text

extension CommandLog {
    /// The log as text: a header, the step and checksum it began at, then an entry a line.
    public func text() -> String {
        var lines = [Self.header, "\(startStep) checksum \(startChecksum.hex)"]
        for (step, entry) in entries { lines.append(Self.line(entry, at: step)) }
        return lines.joined(separator: "\n") + "\n"
    }

    /// An entry as its line, without the line break, for adding to a log already in a file.
    public static func line(_ entry: Entry, at step: Int) -> String {
        switch entry {
        case .command(let command): "\(step) \(command.line)"
        case .checksum(let checksum): "\(step) checksum \(checksum.hex)"
        case .memory(let mod, let memory): "\(step) \(memoryWord)\(mod) \(memory ?? noMemory)"
        }
    }

    private static let memoryWord = "memory "
    private static let noMemory = "none"

    /// A log's text without what scripts remember, which only whoever runs them needs.
    public static func withoutMemories(_ log: Data) -> Data {
        let end = UInt8(ascii: "\n"), space = UInt8(ascii: " ")
        guard log.range(of: Data(" \(memoryWord)".utf8)) != nil else { return log }
        return Data(log.split(separator: end, omittingEmptySubsequences: true).filter { line in
            !line.drop { $0 != space }.dropFirst().starts(with: memoryWord.utf8)
        }.map { $0 + [end] }.joined())
    }

    /// Reads a log from its text.
    public init(text: String) throws(FormatError) {
        var lines = text.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).map { String(Substring($0)) }
        if lines.last == "" { lines.removeLast() }
        guard lines.first == Self.header else { throw FormatError("It isn't a command log, which begins '\(Self.header)'.") }
        guard lines.count > 1, case (let step, .checksum(let checksum)) = try Self.entry(lines[1], at: 2) else {
            throw FormatError("line 2: needs the step the log begins at, and the city's checksum.")
        }
        (startStep, startChecksum) = (step, checksum)
        for (index, line) in lines.enumerated().dropFirst(2) { entries.append(try Self.entry(line, at: index + 1)) }
    }

    private static func entry(_ line: String, at number: Int) throws(FormatError) -> (step: Int, entry: Entry) {
        let parts = line.utf8.split(separator: UInt8(ascii: " "), maxSplits: 1).map { String(Substring($0)) }
        guard parts.count == 2, let step = Int(parts[0]), (0...Int(Int32.max)).contains(step) else {
            throw FormatError("line \(number): needs a step, then what happened at it.")
        }
        let checksumWord = "checksum "
        if parts[1].hasPrefix(checksumWord) {
            let digits = parts[1].dropFirst(checksumWord.count)
            guard digits.utf8.count == 16, digits.allSatisfy(\.isHexDigit), let checksum = UInt64(digits, radix: 16) else {
                throw FormatError("line \(number): a checksum is 16 hexadecimal digits.")
            }
            return (step, .checksum(checksum))
        }
        if parts[1].hasPrefix(memoryWord) {
            let words = parts[1].utf8.dropFirst(memoryWord.utf8.count).split(separator: UInt8(ascii: " "), maxSplits: 1).map { String(Substring($0)) }
            guard words.count == 2, SpecFormat.isValidId(words[0]) else { throw FormatError("line \(number): memory needs a mod's id, and what its script remembers.") }
            return (step, .memory(mod: words[0], words[1] == noMemory ? nil : words[1]))
        }
        do throws(FormatError) {
            return (step, .command(try CityCommand(line: parts[1])))
        } catch {
            throw FormatError("line \(number): \(error.message)")
        }
    }
}

// MARK: - Checksums

extension CitySimulation {
    /// A number two copies of a city share while they're the same, and almost surely don't once
    /// they aren't. It covers everything a save does but the city's id. Which disasters may strike
    /// is a rule of play, and isn't in it. It takes some milliseconds, so take it now and then
    /// rather than each step.
    public func checksum() -> UInt64 { CitySnapshot(of: self).checksum }
}

/// The 64-bit FNV-1a hash. Swift's own `Hasher` gives other numbers in every process.
struct FNV1a {
    private(set) var value: UInt64 = 0xCBF2_9CE4_8422_2325

    mutating func add(_ byte: UInt8) {
        value = (value ^ UInt64(byte)) &* 0x100_0000_01B3
    }

    /// Adds a number's eight bytes, the lowest first.
    mutating func add(number: UInt64) {
        for shift in stride(from: 0, to: 64, by: 8) { add(UInt8(truncatingIfNeeded: number >> UInt64(shift))) }
    }
}

extension UInt64 {
    /// Its 16 hexadecimal digits, as a checksum is written.
    public var hex: String {
        let digits = String(self, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }
}
