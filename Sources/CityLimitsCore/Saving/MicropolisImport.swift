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

/// Imports the city files of Micropolis and SimCity Classic, `.cty`; CityLimits never writes them.
/// A file is 27,120 bytes, or 27,248 with the header some editions add, of big-endian 16-bit
/// numbers: six histories of 240, a block of 120 settings, then the 120 by 100 map, column by
/// column, a Micropolis tile number in the low 10 bits and power in the highest.
public enum MicropolisImport {
    public static let fileExtension = "cty"
    public static let fileBytes = 27120
    public static let headerBytes = 128

    private static let width = 120
    private static let height = 100
    private static let historyLength = 240
    private static let histories = 6
    private static let miscLength = 120
    private static let mapOffset = (histories * historyLength + miscLength) * 2

    // The settings block's numbers, by their place in it, as Micropolis writes them.
    private static let residentialPopulationAt = 2, commercialPopulationAt = 3, industrialPopulationAt = 4
    private static let residentialValveAt = 5, commercialValveAt = 6, industrialValveAt = 7
    private static let cityTimeAt = 8, landValueAverageAt = 12, fundsAt = 50, taxAt = 56
    private static let policeFundingAt = 58, fireFundingAt = 60, roadFundingAt = 62
    private static let fullFundingFixed = 65536.0

    /// Imports a Micropolis city. `name` is the file's name, which becomes the city's.
    public static func read(_ given: [UInt8], name: String) throws(FormatError) -> LoadedCity {
        var bytes = given[...]
        if bytes.count == fileBytes + headerBytes { bytes = bytes.dropFirst(headerBytes) }
        guard bytes.count == fileBytes else {
            throw FormatError("A Micropolis city is \(fileBytes) bytes, or \(fileBytes + headerBytes) with a header, not \(given.count).")
        }
        let data = Array(bytes)
        var replaced: [String: Int] = [:]
        let map = try readMap(data, &replaced)
        let city = try build(data, map, name: cityName(name), seed: seed(of: data))
        let notes = replaced.keys.sorted().map { what in
            let count = replaced[what]!
            return "\(count) \(what)\(count == 1 ? "" : "s") became bare ground: CityLimits doesn't have them yet."
        }
        return LoadedCity(city: city, notes: notes)
    }

    // The tiles a tile at a time, then the buildings from their centres, so each comes in whole.
    private static func readMap(_ bytes: [UInt8], _ replaced: inout [String: Int]) throws(FormatError) -> TileMap {
        var numbers = Array(repeating: 0, count: width * height)
        for x in 0..<width {
            for y in 0..<height { numbers[y * width + x] = word(bytes, mapOffset + (x * height + y) * 2) }
        }
        let meanings = numbers.map { MicropolisTiles.meaning(of: $0 & MicropolisTiles.numberMask) }
        var tiles = meanings.map { tile($0, &replaced) }
        var covered = Array(repeating: false, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                guard case .building(let center) = meanings[y * width + x], center.isCenter else { continue }
                let powered = numbers[y * width + x] & MicropolisTiles.poweredFlag != 0
                try stamp(center, powered: powered, meanings, x, y, &tiles, &covered)
            }
        }
        // A building's tile with no centre to belong to is what's left of one, and becomes ground.
        for index in tiles.indices where !covered[index] {
            switch meanings[index] {
            case .building, .house: replaced["part of a building with no centre", default: 0] += 1
            case .tile, .hazard, .unused: break
            }
        }
        let map = TileMap(width: width, height: height, tiles: tiles)!
        try MapRows.checkFootprints(map)
        return map
    }

    private static func tile(_ meaning: MicropolisTiles.Meaning, _ replaced: inout [String: Int]) -> TileState {
        switch meaning {
        case .tile(let state, _): return state
        case .hazard(let hazard):
            let name = switch hazard {
            case .fire: "burning tile"
            case .flood: "flooded tile"
            case .radiation: "radioactive tile"
            }
            replaced[name, default: 0] += 1
            return .grass
        // A building's tiles are stamped from its centre; anything else, such as an animation, is ground.
        case .building, .house, .unused: return .grass
        }
    }

    // Stamps the building with this centre, whole: a zone at the level and class its number says,
    // with the houses on an empty residential zone's outer tiles.
    private static func stamp(
        _ center: MicropolisTiles.BuildingPart, powered: Bool, _ meanings: [MicropolisTiles.Meaning], _ x: Int, _ y: Int,
        _ tiles: inout [TileState], _ covered: inout [Bool]
    ) throws(FormatError) {
        let size = center.use.footprint
        for part in 0..<Footprint.parts(size) {
            let offset = Footprint.offsetFromCenter(part: part, size: size)
            let (tileX, tileY) = (x + offset.dx, y + offset.dy)
            guard (0..<width).contains(tileX), (0..<height).contains(tileY) else {
                throw FormatError("map at \(x), \(y): the building centred here runs off the map.")
            }
            let index = tileY * width + tileX
            covered[index] = true
            var house = 0
            if center.use == .residential, center.development == 0, case .house(let standing) = meanings[index] { house = standing }
            tiles[index] = TileState(
                .grass, center.use, development: center.development, zonePart: part, valueClass: center.valueClass, house: house, powered: powered)
        }
    }

    // A city made from the map, saved, and given the file's numbers, then loaded, so an import
    // passes every check a save does; power is traced at once, as Micropolis does when it loads.
    private static func build(_ bytes: [UInt8], _ map: TileMap, name: String, seed: Int32) throws(FormatError) -> CitySimulation {
        let misc = histories * historyLength * 2
        func signedWord(_ at: Int) -> Int { Int(Int16(truncatingIfNeeded: word(bytes, misc + at * 2))) }
        func long(_ at: Int) -> Int { Int(Int32(truncatingIfNeeded: word(bytes, misc + at * 2) << 16 | word(bytes, misc + at * 2 + 2))) }
        func percent(_ fixed: Int) -> JSON {
            .int(min(max(Int((Double(fixed) / fullFundingFixed * Double(CityBudget.fullFunding)).rounded(.toNearestOrEven)), 0), CityBudget.fullFunding))
        }
        func history(_ index: Int) -> JSON {
            .array((0..<CityCensus.historyMonths).map { month in
                .int(max(0, Int(Int16(truncatingIfNeeded: word(bytes, (index * historyLength + month) * 2)))))
            })
        }

        var save = CitySimulation(map: map, seed: seed, funds: 0).capture()
        let cityTime = max(0, long(cityTimeAt))
        // Micropolis puts a tax outside 0 to 20 back to 7, and the funding is a fraction in 16.16.
        let tax = signedWord(taxAt)
        let taxRate = (0...CityBudget.maxTaxRate).contains(tax) ? tax : CityBudget.defaultTaxRate
        let (residents, commerce, industry) = (max(0, signedWord(residentialPopulationAt)), max(0, signedWord(commercialPopulationAt)), max(0, signedWord(industrialPopulationAt)))
        let changes: [(String, JSON)] = [
            ("name", .string(name)), ("cityTime", .int(cityTime)), ("tick", .int(cityTime * CityCalendar.stepsPerCount)),
            ("funds", .int(long(fundsAt))), ("budget.taxRate", .int(taxRate)), ("budget.taxEffect", .int(taxRate)),
            ("budget.roadFunding", percent(long(roadFundingAt))), ("budget.fireFunding", percent(long(fireFundingAt))),
            ("budget.policeFunding", percent(long(policeFundingAt))),
            ("census.residentPopulation", .int(residents * 20)), ("census.commercialPopulation", .int(commerce * 8 * 20)),
            ("census.industrialPopulation", .int(industry * 8 * 20)),
            ("census.residentialHistory", history(0)), ("census.commercialHistory", history(1)), ("census.industrialHistory", history(2)),
            ("demand.residential", .int(min(max(signedWord(residentialValveAt), -CityDemand.residentialLimit), CityDemand.residentialLimit))),
            ("demand.commercial", .int(min(max(signedWord(commercialValveAt), -CityDemand.businessLimit), CityDemand.businessLimit))),
            ("demand.industrial", .int(min(max(signedWord(industrialValveAt), -CityDemand.businessLimit), CityDemand.businessLimit))),
            ("cityMaps.landValueAverage", .int(min(max(signedWord(landValueAverageAt), 0), CityMaps.maxLandValue))),
        ]
        for (path, value) in changes { save = save.setting(path, to: value) }
        // An imported city runs on the base game, as Micropolis' cities were played.
        let city = try CitySimulation.restore(save, definitions: .base).city
        city.tracePowerNow()
        return city
    }

    private static func word(_ bytes: [UInt8], _ at: Int) -> Int { Int(bytes[at]) << 8 | Int(bytes[at + 1]) }

    // The file says nothing of a seed, so one is made from its contents: the same file always
    // imports as the same city.
    private static func seed(of bytes: [UInt8]) -> Int32 {
        var hash: UInt32 = 2_166_136_261
        for byte in bytes { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return Int32(bitPattern: hash)
    }

    private static func cityName(_ fileName: String) -> String {
        let name = String(fileName.trimmingWhitespace.prefix(CitySimulation.maxNameLength)).trimmingWhitespace
        return CitySimulation.isValidName(name) ? name : "Micropolis city"
    }
}
