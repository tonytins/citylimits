/// The file a city or a challenge is kept in: a Micropolis city, then a CityLimits trailer with
/// what Micropolis has no place for. The trailer is a signature, the format's version as a 16-bit
/// number, five spare bytes, boxes, and last a CRC-32 of everything before it. Numbers are
/// big-endian.
///
/// A box is a type of four capitals or digits, a byte of flags, its length in 32 bits, and its
/// contents. A file holds one box of a type, in any order, and the boxes themselves are the only
/// list of what is in it.
public struct CityContainer: Equatable, Sendable {
    /// What a file is, each kind with a signature and a version of its own.
    public enum Kind: String, CaseIterable, Sendable {
        case city = "ctyx"
        case challenge = "scn"

        /// The bytes around the name are PNG's, which show when a file was damaged by being sent as text.
        public var signature: [UInt8] { [0x89] + Array((self == .city ? "CTYX" : "SCNX").utf8) + [0x0D, 0x0A, 0x1A, 0x0A] }

        /// The version this CityLimits writes, and the latest it reads.
        public var version: Int { 1 }

        public var name: String { self == .city ? "city" : "challenge" }
    }

    public struct Box: Equatable, Sendable {
        /// The flag of a box a reader can't leave out: one that doesn't know it refuses the file.
        /// The other flags have no meaning yet, so they're 0, and a reader that finds one keeps it.
        public static let criticalFlag: UInt8 = 1

        public let type: String
        public let flags: UInt8
        public let contents: [UInt8]

        public var isCritical: Bool { flags & Self.criticalFlag != 0 }

        public init(type: String, flags: UInt8, contents: [UInt8]) throws(FormatError) {
            guard Self.isType(Array(type.utf8)) else { throw FormatError("'\(type)' isn't a box's type, which is four capitals or digits.") }
            self.type = type
            self.flags = flags
            self.contents = contents
        }

        static func isType(_ bytes: [UInt8]) -> Bool {
            bytes.count == 4 && bytes.allSatisfy {
                (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains($0) || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0)
            }
        }
    }

    /// The most a file may be, so one from outside can't fill the memory.
    public static let maxBytes = 16 * 1024 * 1024

    /// What the saves before version 1 were called. A few early ones are a `.ctyx`, and start with
    /// a name of their own.
    public static let olderExtensions = ["cl", "fcl"]
    private static let olderSignature = Array("CLCITY".utf8)
    /// Why one of those isn't read, and what opens it.
    public static let older = FormatError(
        "It's a save from before version 1 of the city file. City Limits 0.6 opens it, and citylimits-converter makes what that saves a city for this version.")

    /// Zeros after the version, for something a later CityLimits can't be read without: what it can
    /// be is a box. The first is never a capital or a digit, which an early file has there.
    private static let spareBytes = 5
    private static let boxOverhead = 9
    private static let checksumBytes = 4

    public let kind: Kind
    public let body: MicropolisBody
    public let boxes: [Box]

    public init(_ kind: Kind, body: MicropolisBody, boxes: [Box]) throws(FormatError) {
        var types: Set<String> = []
        for box in boxes {
            guard types.insert(box.type).inserted else { throw FormatError("\(box.type): the file holds it twice.") }
        }
        self.kind = kind
        self.body = body
        self.boxes = boxes
    }

    public subscript(type: String) -> Box? { boxes.first { $0.type == type } }

    /// The boxes whose types aren't `known`, to keep as they are and write back. A critical one is
    /// refused: the city can't be read right without it.
    public func unknownBoxes(knowing known: Set<String>) throws(FormatError) -> [Box] {
        let unknown = boxes.filter { !known.contains($0.type) }
        if let needed = unknown.first(where: \.isCritical) {
            throw FormatError("\(needed.type): a newer City Limits saved this \(kind.name) with a part it can't be opened without. Open it in that version.")
        }
        return unknown
    }

    // MARK: Writing

    public func encoded() -> [UInt8] {
        var bytes = body.encoded() + kind.signature
        BigEndian.append16(kind.version, to: &bytes)
        bytes += Array(repeating: 0, count: Self.spareBytes)
        for box in boxes {
            bytes += Array(box.type.utf8)
            bytes.append(box.flags)
            BigEndian.append32(UInt32(box.contents.count), to: &bytes)
            bytes += box.contents
        }
        BigEndian.append32(CRC32.compute(bytes), to: &bytes)
        return bytes
    }

    // MARK: Reading

    private static var tooBig: FormatError {
        FormatError("The file is bigger than \(maxBytes / (1024 * 1024)) MB, so City Limits didn't save it.")
    }

    /// Reads a file of one kind, refusing it whole when it's another kind, a later version, early, or
    /// damaged.
    public static func read(_ bytes: [UInt8], as kind: Kind) throws(FormatError) -> CityContainer {
        let start = try boxesStart(bytes, as: kind)
        guard !isEarly(bytes) else { throw early(kind) }
        try checkSum(bytes)
        guard start + spareBytes + checksumBytes <= bytes.count else { throw FormatError("The file ends too soon.") }
        guard bytes[start..<(start + spareBytes)].allSatisfy({ $0 == 0 }) else {
            throw FormatError("A newer City Limits saved this \(kind.name) in a way it can't be opened here. Open it in that version.")
        }
        return try read(bytes, as: kind, from: start + spareBytes)
    }

    // Where the version ends, once it's known to be one this CityLimits reads.
    private static func boxesStart(_ bytes: [UInt8], as kind: Kind) throws(FormatError) -> Int {
        guard bytes.count <= maxBytes else { throw tooBig }
        guard !bytes.starts(with: olderSignature) else { throw older }
        guard bytes.count != MicropolisBody.bytes else { throw FormatError("The file is a plain Micropolis city, with nothing of City Limits' in it.") }
        guard bytes.count > MicropolisBody.bytes, let found = Kind.allCases.first(where: { bytes[MicropolisBody.bytes...].starts(with: $0.signature) }) else {
            throw FormatError("The file isn't a City Limits \(kind.name), or it's damaged.")
        }
        guard found == kind else { throw FormatError("The file is a City Limits \(found.name), not a \(kind.name).") }

        let position = MicropolisBody.bytes + kind.signature.count
        guard bytes.count >= position + 2 + checksumBytes else { throw FormatError("The file ends too soon.") }
        let version = BigEndian.read16(bytes, position)
        // A later version may lay out the rest another way, so it's refused before anything else is read.
        guard version > 0 else { throw FormatError("The file is damaged: there is no version 0.") }
        guard version <= kind.version else {
            throw FormatError("The file is a version \(version) \(kind.name); this City Limits reads up to version \(kind.version). Open it in a newer one.")
        }
        return position + 2
    }

    private static func checkSum(_ bytes: [UInt8]) throws(FormatError) {
        let end = bytes.count - checksumBytes
        guard CRC32.compute(bytes[..<end]) == BigEndian.read32(bytes, end) else {
            throw FormatError("The file is damaged: its checksum doesn't match.")
        }
    }

    // Reads the boxes from `position` to the checksum.
    private static func read(_ bytes: [UInt8], as kind: Kind, from start: Int) throws(FormatError) -> CityContainer {
        var position = start
        let end = bytes.count - checksumBytes
        var boxes: [Box] = []
        while position < end {
            guard end - position >= boxOverhead else { throw FormatError("The file ends partway through a box, at byte \(position).") }
            let typeBytes = Array(bytes[position..<(position + 4)])
            guard Box.isType(typeBytes) else { throw FormatError("The file has something that isn't a box, at byte \(position).") }
            let type = String(decoding: typeBytes, as: UTF8.self)
            let flags = bytes[position + 4]
            let length = Int(BigEndian.read32(bytes, position + 5))
            position += boxOverhead
            guard length <= end - position else { throw FormatError("\(type): says it is \(length) bytes, more than the file has left.") }
            boxes.append(try Box(type: type, flags: flags, contents: Array(bytes[position..<(position + length)])))
            position += length
        }
        return try CityContainer(kind, body: MicropolisBody(bytes[..<MicropolisBody.bytes]), boxes: boxes)
    }

    // MARK: Early files

    /// Whether these are a file of version 1 as 0.6 and 0.7 wrote it, before it was finished. It has
    /// its first box where the spare bytes are now, or, with no boxes, its checksum.
    public static func isEarly(_ bytes: [UInt8]) -> Bool {
        guard bytes.count > MicropolisBody.bytes, let kind = Kind.allCases.first(where: { bytes[MicropolisBody.bytes...].starts(with: $0.signature) }) else {
            return false
        }
        let start = MicropolisBody.bytes + kind.signature.count + 2
        guard bytes.count >= start + checksumBytes, BigEndian.read16(bytes, start - 2) == 1 else { return false }
        return bytes.count == start + checksumBytes || Box.isType(Array(bytes[start..<(start + 4)]))
    }

    /// Why an early file isn't read, and what makes one that is of it.
    public static func early(_ kind: Kind) -> FormatError {
        FormatError("It's a \(kind.name) from before City Limits 0.8. The citylimits-converter program makes it one for this version.")
    }

    /// Reads an early file's boxes, whose fields are laid out in another way, for the program that
    /// makes a finished file of it.
    public static func readEarly(_ bytes: [UInt8], as kind: Kind) throws(FormatError) -> CityContainer {
        let start = try boxesStart(bytes, as: kind)
        try checkSum(bytes)
        return try read(bytes, as: kind, from: start)
    }
}
