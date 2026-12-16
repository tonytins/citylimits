/// The file a city or a challenge is kept in: a Micropolis city, then a CityLimits trailer with
/// what Micropolis has no place for. The trailer is a signature, the format's version as a 16-bit
/// number, boxes, and last a CRC-32 of everything before it. Numbers are big-endian.
///
/// A box is a type of four capitals or digits, a byte of flags, its length in 32 bits, and its
/// contents. A file holds one box of a type, in any order, and the boxes themselves are the only
/// list of what is in it.
struct CityContainer: Equatable, Sendable {
    /// What a file is, each kind with a signature and a version of its own.
    enum Kind: String, CaseIterable, Sendable {
        case city = "ctyx"
        case challenge = "scn"

        /// The bytes around the name are PNG's, which show when a file was damaged by being sent as text.
        var signature: [UInt8] { [0x89] + Array((self == .city ? "CTYX" : "SCNX").utf8) + [0x0D, 0x0A, 0x1A, 0x0A] }

        /// The version this CityLimits writes, and the latest it reads.
        var version: Int { 1 }

        var name: String { self == .city ? "city" : "challenge" }
    }

    struct Box: Equatable, Sendable {
        /// The flag of a box a reader can't leave out: one that doesn't know it refuses the file.
        /// The other flags have no meaning yet, so they're 0, and a reader that finds one keeps it.
        static let criticalFlag: UInt8 = 1

        let type: String
        let flags: UInt8
        let contents: [UInt8]

        var isCritical: Bool { flags & Self.criticalFlag != 0 }

        init(type: String, flags: UInt8, contents: [UInt8]) throws(FormatError) {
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

    private static let boxOverhead = 9
    private static let checksumBytes = 4

    let kind: Kind
    let body: MicropolisBody
    let boxes: [Box]

    init(_ kind: Kind, body: MicropolisBody, boxes: [Box]) throws(FormatError) {
        var types: Set<String> = []
        for box in boxes {
            guard types.insert(box.type).inserted else { throw FormatError("\(box.type): the file holds it twice.") }
        }
        self.kind = kind
        self.body = body
        self.boxes = boxes
    }

    subscript(type: String) -> Box? { boxes.first { $0.type == type } }

    /// The boxes whose types aren't `known`, to keep as they are and write back. A critical one is
    /// refused: the city can't be read right without it.
    func unknownBoxes(knowing known: Set<String>) throws(FormatError) -> [Box] {
        let unknown = boxes.filter { !known.contains($0.type) }
        if let needed = unknown.first(where: \.isCritical) {
            throw FormatError("\(needed.type): a newer CityLimits saved this \(kind.name) with a part it can't be opened without. Open it in that version.")
        }
        return unknown
    }

    // MARK: Writing

    func encoded() -> [UInt8] {
        var bytes = body.encoded() + kind.signature
        MapRows.appendUInt16(kind.version, to: &bytes)
        for box in boxes {
            bytes += Array(box.type.utf8)
            bytes.append(box.flags)
            CityFiles.appendUInt32(UInt32(box.contents.count), to: &bytes)
            bytes += box.contents
        }
        CityFiles.appendUInt32(CRC32.compute(bytes), to: &bytes)
        return bytes
    }

    // MARK: Reading

    /// Reads a file of one kind, refusing it whole when it's another kind, a later version, or damaged.
    static func read(_ bytes: [UInt8], as kind: Kind) throws(FormatError) -> CityContainer {
        guard bytes.count <= CitySaveFormat.maxBytes else { throw CityFiles.tooBig }
        guard bytes.count != MicropolisBody.bytes else { throw FormatError("The file is a plain Micropolis city, with nothing of CityLimits' in it.") }
        guard bytes.count > MicropolisBody.bytes, let found = Kind.allCases.first(where: { bytes[MicropolisBody.bytes...].starts(with: $0.signature) }) else {
            throw FormatError("The file isn't a CityLimits \(kind.name), or it's damaged.")
        }
        guard found == kind else { throw FormatError("The file is a CityLimits \(found.name), not a \(kind.name).") }

        var position = MicropolisBody.bytes + kind.signature.count
        guard bytes.count >= position + 2 + checksumBytes else { throw FormatError("The file ends too soon.") }
        let version = MapRows.readUInt16(bytes[...], position)
        position += 2
        // A later version may lay out the rest another way, so it's refused before anything else is read.
        guard version > 0 else { throw FormatError("The file is damaged: there is no version 0.") }
        guard version <= kind.version else {
            throw FormatError("The file is a version \(version) \(kind.name); this CityLimits reads up to version \(kind.version). Open it in a newer one.")
        }
        let end = bytes.count - checksumBytes
        guard CRC32.compute(bytes[..<end]) == CityFiles.readUInt32(bytes, end) else {
            throw FormatError("The file is damaged: its checksum doesn't match.")
        }

        var boxes: [Box] = []
        while position < end {
            guard end - position >= boxOverhead else { throw FormatError("The file ends partway through a box, at byte \(position).") }
            let typeBytes = Array(bytes[position..<(position + 4)])
            guard Box.isType(typeBytes) else { throw FormatError("The file has something that isn't a box, at byte \(position).") }
            let type = String(decoding: typeBytes, as: UTF8.self)
            let flags = bytes[position + 4]
            let length = Int(CityFiles.readUInt32(bytes, position + 5))
            position += boxOverhead
            guard length <= end - position else { throw FormatError("\(type): says it is \(length) bytes, more than the file has left.") }
            boxes.append(try Box(type: type, flags: flags, contents: Array(bytes[position..<(position + length)])))
            position += length
        }
        return try CityContainer(kind, body: MicropolisBody(bytes[..<MicropolisBody.bytes]), boxes: boxes)
    }
}

/// What one type of box holds: its fields in order, by the shapes a save's sections use. Only
/// the box itself can gain fields, at its end, each with the value an older file is read as
/// having; the entries of a list inside it can't, since nothing says where each ends.
struct BoxShape: Sendable {
    let type: String
    /// The box's name in the JSON mirror and in messages.
    let name: String
    let isCritical: Bool
    let fields: [(String, Shape)]
    let added: [(name: String, shape: Shape, default: JSON)]

    init(
        _ type: String, _ name: String, isCritical: Bool = false, fields: [(String, Shape)],
        added: [(name: String, shape: Shape, default: JSON)] = []
    ) {
        self.type = type
        self.name = name
        self.isCritical = isCritical
        self.fields = fields
        self.added = added
    }

    private var allFields: [(String, Shape)] { fields + added.map { ($0.name, $0.shape) } }

    /// The box with these fields, which must be ones its shape has. `path` names them in messages.
    func box(_ value: JSON, at path: String? = nil) throws(FormatError) -> CityContainer.Box {
        let filled = fillingIn(value)
        try SectionCodec.check(filled, .object(allFields), at: path ?? name)
        return try CityContainer.Box(
            type: type, flags: isCritical ? CityContainer.Box.criticalFlag : 0, contents: SectionCodec.encode(filled, allFields))
    }

    /// A box's fields, with the ones it doesn't have filled in, and whether it has more after
    /// them, which a newer version added and which are lost if this version writes the box again.
    func read(_ box: CityContainer.Box) throws(FormatError) -> (value: JSON, hasNewerFields: Bool) {
        let (value, isWhole) = try SectionCodec.decodeStart(box.contents[...], fields, added: added.map { ($0.name, $0.shape) }, chunk: type)
        return (fillingIn(value), !isWhole)
    }

    private func fillingIn(_ value: JSON) -> JSON {
        guard case .object(var found) = value else { return value }
        for field in added where !found.contains(where: { $0.key == field.name }) { found.append((field.name, field.default)) }
        return .object(found)
    }
}
