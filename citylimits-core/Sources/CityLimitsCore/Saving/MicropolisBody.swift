/// What a Micropolis city file holds, `.cty`, and what a `.ctyx` or a `.scn` starts with: 27,120
/// bytes of big-endian 16-bit words. First six histories of 240, then a block of 120 settings,
/// then the 120 by 100 map, column by column.
struct MicropolisBody: Equatable, Sendable {
    static let bytes = (histories.count * historyLength + settingsLength + width * height) * 2
    static let width = 120
    static let height = 100
    static let historyLength = 240
    static let settingsLength = 120
    /// The histories, in the order the file holds them.
    static let histories = ["residential", "commercial", "industrial", "crime", "pollution", "money"]

    /// Every word as it is in the file, 0 to 65535; the map's are row by row.
    private(set) var histories: [[Int]]
    private(set) var settings: [Int]
    private(set) var map: [Int]

    /// Makes a body from its words, refusing the wrong number of them or one that isn't 16 bits.
    init(histories: [[Int]], settings: [Int], map: [Int]) throws(FormatError) {
        func check(_ words: [Int], _ count: Int, _ what: String) throws(FormatError) {
            guard words.count == count else { throw FormatError("\(what): needs \(count) numbers, not \(words.count).") }
            if let wrong = words.first(where: { !(0...0xFFFF).contains($0) }) {
                throw FormatError("\(what): needs numbers from 0 to 65535, not \(wrong).")
            }
        }
        guard histories.count == Self.histories.count else {
            throw FormatError("histories: needs \(Self.histories.count) histories, not \(histories.count).")
        }
        for (name, history) in zip(Self.histories, histories) { try check(history, Self.historyLength, "histories.\(name)") }
        try check(settings, Self.settingsLength, "settings")
        try check(map, Self.width * Self.height, "map")
        self.histories = histories
        self.settings = settings
        self.map = map
    }

    /// Reads a body from its bytes, which must be as many as a body has.
    init(_ data: ArraySlice<UInt8>) throws(FormatError) {
        guard data.count == Self.bytes else { throw FormatError("A Micropolis city is \(Self.bytes) bytes, not \(data.count).") }
        var position = data.startIndex
        func words(_ count: Int) -> [Int] {
            (0..<count).map { _ in
                defer { position += 2 }
                return Int(data[position]) << 8 | Int(data[position + 1])
            }
        }
        histories = Self.histories.map { _ in words(Self.historyLength) }
        settings = words(Self.settingsLength)
        let columns = words(Self.width * Self.height)
        map = (0..<(Self.width * Self.height)).map { columns[$0 % Self.width * Self.height + $0 / Self.width] }
    }

    func encoded() -> [UInt8] {
        var data: [UInt8] = []
        data.reserveCapacity(Self.bytes)
        for history in histories {
            for word in history { MapRows.appendUInt16(word, to: &data) }
        }
        for word in settings { MapRows.appendUInt16(word, to: &data) }
        for x in 0..<Self.width {
            for y in 0..<Self.height { MapRows.appendUInt16(map[y * Self.width + x], to: &data) }
        }
        return data
    }
}
