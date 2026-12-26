import CityLimitsFiles

/// Opens the city files of Micropolis and SimCity Classic, `.cty`: a `MicropolisBody`, after a
/// 128-byte header in some editions. What CityLimits keeps beyond it starts as in a new city.
public enum MicropolisImport {
    public static let fileExtension = MicropolisBody.fileExtension
    public static let fileBytes = MicropolisBody.bytes
    public static let headerBytes = 128

    /// Opens a Micropolis city, to run on `definitions`. `name` is the file's name, which becomes
    /// the city's.
    public static func read(_ given: [UInt8], name: String, definitions: CityDefinitions = .base) throws(FormatError) -> LoadedCity {
        var bytes = given[...]
        if bytes.count == fileBytes + headerBytes { bytes = bytes.dropFirst(headerBytes) }
        guard bytes.count == fileBytes else {
            throw FormatError("A Micropolis city is \(fileBytes) bytes, or \(fileBytes + headerBytes) with a header, not \(given.count).")
        }
        let body = try MicropolisBody(bytes)
        let (map, broken) = MicropolisTiles.repaired(body.map, width: MicropolisBody.width, height: MicropolisBody.height)
        let whole = try MicropolisBody(histories: body.histories, settings: body.settings, map: map)
        let loaded = try CitySimulation.open(whole, fileName: name, seed: seed(of: bytes), definitions: definitions)
        let repairs = broken == 0 ? [] : ["\(broken) tile\(broken == 1 ? "" : "s") of broken buildings became bare ground."]
        return LoadedCity(city: loaded.city, notes: loaded.notes + repairs)
    }

    // The file says nothing of a seed, so one is made from its contents: the same file always
    // opens as the same city.
    private static func seed(of bytes: ArraySlice<UInt8>) -> Int32 {
        var hash: UInt32 = 2_166_136_261
        for byte in bytes { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return Int32(bitPattern: hash)
    }
}
