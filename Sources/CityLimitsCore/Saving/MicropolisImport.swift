extension JSON {
    /// The value with the field at a path of object keys set; missing objects along it are made.
    func setting(_ path: ArraySlice<String>, to value: JSON) -> JSON {
        guard let key = path.first else { return value }
        var fields: [(key: String, value: JSON)] = if case .object(let existing) = self { existing } else { [] }
        if let index = fields.firstIndex(where: { $0.key == key }) {
            fields[index].value = fields[index].value.setting(path.dropFirst(), to: value)
        } else {
            fields.append((key, JSON.null.setting(path.dropFirst(), to: value)))
        }
        return .object(fields)
    }

    func setting(_ path: String, to value: JSON) -> JSON {
        setting(path.split(separator: ".").map(String.init)[...], to: value)
    }
}

/// Opens the city files of Micropolis and SimCity Classic, `.cty`: a `MicropolisBody`, after a
/// 128-byte header in some editions. What CityLimits keeps beyond it starts as in a new city.
public enum MicropolisImport {
    public static let fileExtension = "cty"
    public static let fileBytes = MicropolisBody.bytes
    public static let headerBytes = 128

    /// Opens a Micropolis city. `name` is the file's name, which becomes the city's.
    public static func read(_ given: [UInt8], name: String) throws(FormatError) -> LoadedCity {
        var bytes = given[...]
        if bytes.count == fileBytes + headerBytes { bytes = bytes.dropFirst(headerBytes) }
        guard bytes.count == fileBytes else {
            throw FormatError("A Micropolis city is \(fileBytes) bytes, or \(fileBytes + headerBytes) with a header, not \(given.count).")
        }
        let body = try MicropolisBody(bytes)
        let (map, broken) = MicropolisTiles.repaired(body.map, width: MicropolisBody.width, height: MicropolisBody.height)
        let whole = try MicropolisBody(histories: body.histories, settings: body.settings, map: map)
        let city = try CitySimulation.open(whole, fileName: name, seed: seed(of: bytes))
        return LoadedCity(city: city, notes: broken == 0 ? [] : ["\(broken) tile\(broken == 1 ? "" : "s") of broken buildings became bare ground."])
    }

    // The file says nothing of a seed, so one is made from its contents: the same file always
    // opens as the same city.
    private static func seed(of bytes: ArraySlice<UInt8>) -> Int32 {
        var hash: UInt32 = 2_166_136_261
        for byte in bytes { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return Int32(bitPattern: hash)
    }
}
