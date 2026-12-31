import Foundation

/// What a photo of a city says of it: whose it is, and how it stood when the photo was taken.
public struct PhotoDetails: Equatable, Sendable {
    /// The city's own id, which stays when it's renamed and differs between two of one name.
    public var cityID: UUID
    public var city: String
    /// The mayor's name, or nil for one with none.
    public var mayor: String?
    public var year: Int
    /// From 1 to 12.
    public var month: Int
    public var people: Int
    public var funds: Int
    /// What the player wrote about it, or nil for nothing.
    public var caption: String?

    public init(cityID: UUID, city: String, mayor: String?, year: Int, month: Int, people: Int, funds: Int, caption: String? = nil) {
        (self.cityID, self.city, self.mayor, self.caption) = (cityID, city, mayor, caption)
        (self.year, self.month, self.people, self.funds) = (year, month, people, funds)
    }
}

/// A photo of a city: a PNG with its details in a text chunk, which other programs skip. The chunk
/// comes right after the header, so the details are read without reading the picture.
public enum PhotoFile {
    public static let fileExtension = "png"
    /// The details' version, which moves only for a change older readers can't safely read.
    public static let version = 1
    /// The biggest photo that's read.
    public static let maxBytes = 64 * 1024 * 1024

    static let keyword = "CityLimits"
    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    // The signature, then the header's length, type, 13 bytes, and checksum.
    private static let headerEnd = 8 + 4 + 4 + 13 + 4
    // The most of a file's start that's looked through for its details.
    private static let headBytes = 64 * 1024
    private static let mostNameLength = 200
    /// The longest caption, in characters, and in bytes of UTF-8, since one character may take many.
    public static let mostCaptionLength = 300
    private static let mostCaptionBytes = 8 * 1024

    // MARK: Writing

    /// The PNG with the details in it.
    public static func adding(_ details: PhotoDetails, to png: [UInt8]) throws(FormatError) -> [UInt8] {
        guard png.starts(with: signature), png.count > headerEnd, Array(png[12..<16]) == Array("IHDR".utf8), BigEndian.read32(png, 8) == 13 else {
            throw FormatError("The picture isn't a PNG.")
        }
        return Array(png[..<headerEnd]) + chunk(json(details).line()) + Array(png[headerEnd...])
    }

    /// A photo with another caption, or none for a blank one. The picture and the rest of its details stay
    /// as they are, those from a later version too.
    public static func captioning(_ photo: [UInt8], _ caption: String) throws(FormatError) -> [UInt8] {
        guard let place = try detailsPlace(in: photo) else { throw FormatError("The photo doesn't say whose city it is.") }
        let text = try text(in: photo[place])
        _ = try read(text)
        guard case .object(var fields) = try JSON.parse(text) else { throw FormatError("The photo's details aren't an object.") }
        let caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        fields.removeAll { $0.key == "caption" }
        if !caption.isEmpty { fields.append(("caption", .string(try checked(caption: caption)))) }
        // The chunk's length and type come before its contents, and its checksum after them.
        return Array(photo[..<(place.lowerBound - 8)]) + chunk(JSON.object(fields).line()) + Array(photo[(place.upperBound + 4)...])
    }

    private static func checked(caption: String) throws(FormatError) -> String {
        guard caption.count <= mostCaptionLength, caption.utf8.count <= mostCaptionBytes else { throw FormatError("photo.caption: is too long.") }
        guard !caption.unicodeScalars.contains(where: { $0.properties.generalCategory == .control && $0 != "\n" }) else {
            throw FormatError("photo.caption: isn't plain text.")
        }
        return caption
    }

    // PNG's international text: the keyword, no compression, and no language, then the text in UTF-8.
    private static func chunk(_ text: String) -> [UInt8] {
        let contents = Array("iTXt".utf8) + Array(keyword.utf8) + [0, 0, 0, 0, 0] + Array(text.utf8)
        var bytes: [UInt8] = []
        BigEndian.append32(UInt32(contents.count - 4), to: &bytes)
        bytes += contents
        BigEndian.append32(CRC32.compute(contents), to: &bytes)
        return bytes
    }

    private static func json(_ details: PhotoDetails) -> JSON {
        var fields: [(key: String, value: JSON)] = [
            ("version", .int(version)), ("cityId", .string(details.cityID.uuidString.lowercased())), ("city", .string(details.city)),
        ]
        if let mayor = details.mayor { fields.append(("mayor", .string(mayor))) }
        fields += [("year", .int(details.year)), ("month", .int(details.month)), ("people", .int(details.people)), ("funds", .int(details.funds))]
        if let caption = details.caption { fields.append(("caption", .string(caption))) }
        return .object(fields)
    }

    // MARK: Reading

    /// How big a PNG's picture is, by its header, so one too big to open is known before it's opened.
    public static func size(of png: [UInt8]) throws(FormatError) -> (width: Int, height: Int) {
        guard png.starts(with: signature), png.count >= headerEnd, Array(png[12..<16]) == Array("IHDR".utf8) else { throw FormatError("The file isn't a PNG.") }
        return (Int(BigEndian.read32(png, 16)), Int(BigEndian.read32(png, 20)))
    }

    /// A photo's details, or nil for a PNG with none, such as one from another program.
    public static func details(of file: URL) throws(FormatError) -> PhotoDetails? {
        let head: Data
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            head = try handle.read(upToCount: headBytes) ?? Data()
        } catch {
            throw FormatError("\(file.lastPathComponent) couldn't be read: \(error.localizedDescription)")
        }
        return try details(in: Array(head))
    }

    /// The details in a PNG, or in as much of its start as is given.
    public static func details(in png: [UInt8]) throws(FormatError) -> PhotoDetails? {
        guard let place = try detailsPlace(in: png) else { return nil }
        return try read(text(in: png[place]))
    }

    // Where the contents of the chunk with the details are, or nil when there's none.
    private static func detailsPlace(in png: [UInt8]) throws(FormatError) -> Range<Int>? {
        guard png.starts(with: signature) else { throw FormatError("The file isn't a PNG.") }
        let start = Array("iTXt".utf8) + Array(keyword.utf8) + [0]
        var position = signature.count
        // A chunk is its length, its type, its contents, and a checksum.
        while png.count - position >= 12 {
            let length = Int(BigEndian.read32(png, position))
            guard length <= png.count - position - 12 else { return nil }
            let contents = png[(position + 4)..<(position + 8 + length)]
            if contents.starts(with: start) {
                guard CRC32.compute(contents) == BigEndian.read32(png, position + 8 + length) else {
                    throw FormatError("The photo's details are damaged: their checksum doesn't match.")
                }
                return (position + 8)..<(position + 8 + length)
            }
            position += 12 + length
        }
        return nil
    }

    // The text in the chunk, after its keyword and what PNG says of the text.
    private static func text(in contents: ArraySlice<UInt8>) throws(FormatError) -> String {
        let rest = contents.dropFirst(keyword.utf8.count + 1)
        // Another program may have rewritten the chunk compressed, or with a language.
        guard rest.first == 0 else { throw FormatError("The photo's details are compressed, which City Limits doesn't read.") }
        let parts = rest.dropFirst(2).split(separator: 0, maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw FormatError("The photo's details end too soon.") }
        return String(decoding: parts[2], as: UTF8.self)
    }

    private static func read(_ text: String) throws(FormatError) -> PhotoDetails {
        var fields = try JSONFields(JSON.parse(text), at: "photo")
        let found = try fields.requiredInt("version")
        guard found == version else {
            throw FormatError("The photo's details are version \(found); this City Limits reads version \(version).")
        }
        guard let id = UUID(uuidString: try fields.requiredString("cityId")) else { throw FormatError("photo.cityId: isn't an id.") }
        // A key it doesn't know is from a later version, and is skipped.
        return PhotoDetails(
            cityID: id, city: try name(fields.requiredString("city"), at: "photo.city"), mayor: try fields.string("mayor").map { text throws(FormatError) in try name(text, at: "photo.mayor") },
            year: try fields.requiredInt("year", in: 0...1_000_000), month: try fields.requiredInt("month", in: 1...12),
            people: try fields.requiredInt("people", in: 0...Int(Int32.max)), funds: try fields.requiredInt("funds"),
            caption: try fields.string("caption").map { text throws(FormatError) in try checked(caption: text) })
    }

    // Names are drawn on the screen, so one that couldn't be is refused.
    private static func name(_ text: String, at path: String) throws(FormatError) -> String {
        guard !text.isEmpty, text.count <= mostNameLength, !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
            throw FormatError("\(path): isn't a name.")
        }
        return text
    }
}
