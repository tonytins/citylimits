@testable import CityLimitsCore

/// Writes the binary 2.0 saves 0.5 and earlier 0.6 wrote, for the tests of their reader, which
/// stays until 0.7. The game writes none.
enum OldSaves {
    private static let magic = Array("CLCITY".utf8)

    /// The city as a binary 2.0 save.
    static func binaryBytes(_ city: CitySimulation) -> [UInt8] {
        let save = city.capture()
        func section(_ name: String) -> JSON {
            guard case .object(let fields) = save else { return .null }
            return fields.first { $0.key == name }?.value ?? .null
        }
        var bytes = magic
        MapRows.appendUInt16(CitySaveFormat.version.major, to: &bytes)
        var minor: [UInt8] = []
        MapRows.appendUInt16(CitySaveFormat.version.minor, to: &minor)
        appendChunk("VERS", minor, to: &bytes)
        var names: [String] = []
        if case .array(let listed) = section("features") {
            for case .string(let name) in listed { names.append(name) }
        }
        let features = names.flatMap { name in
            SaveShapes.features.filter { $0.feature == name }.map { JSON.object([("name", .string(name)), ("chunk", .string($0.chunk))]) }
        }
        appendChunk("FEAT", SectionCodec.encode(.object([("features", .array(features))]), SaveShapes.featureList), to: &bytes)
        appendChunk("CITY", SectionCodec.encode(save, SaveShapes.city), to: &bytes)
        appendChunk("MODS", SectionCodec.encode(save, SaveShapes.mods), to: &bytes)
        appendChunk("MAP ", encodeWords(city.map, city.hazards), to: &bytes)
        for part in SaveShapes.core {
            appendChunk(part.chunk, SectionCodec.encode(section(part.name), part.shape), to: &bytes)
        }
        for part in SaveShapes.features where section(part.name) != .null {
            appendChunk(part.chunk, SectionCodec.encode(section(part.name), part.shape), to: &bytes)
        }
        return bytes
    }

    private static func appendChunk(_ tag: String, _ payload: [UInt8], to bytes: inout [UInt8]) {
        let tagBytes = Array(tag.utf8)
        bytes += tagBytes
        CityFiles.appendUInt32(UInt32(payload.count), to: &bytes)
        bytes += payload
        CityFiles.appendUInt32(CRC32.compute(payload, continuing: CRC32.compute(tagBytes)), to: &bytes)
    }

    private static func encodeWords(_ map: TileMap, _ hazards: Hazards) -> [UInt8] {
        let tiles = MapRows.wholeTiles(map, hazards)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(4 + map.width * map.height * 2)
        MapRows.appendUInt16(map.width, to: &bytes)
        MapRows.appendUInt16(map.height, to: &bytes)
        for x in 0..<map.width {
            for y in 0..<map.height {
                let state = tiles[y * map.width + x]
                let extra = state.isBuildingCenter ? state.development | (state.valueClass << (MapRows.classShift - MapRows.extraShift)) : state.house
                let word = state.kind.rawValue | (state.use.rawValue << MapRows.useShift) | ((state.hasFootprint ? state.zonePart : 0) << MapRows.partShift)
                    | (state.powered ? MapRows.poweredBit : 0) | (extra << MapRows.extraShift)
                MapRows.appendUInt16(word, to: &bytes)
            }
        }
        return bytes
    }
}
