import CityLimitsScripts
import Foundation
import Testing

struct ScriptValueTests {
    /// What a script remembers will be in saves, so what's written has to go on being read.
    @Test func aValueIsWrittenAsItAlwaysWas() throws {
        let value: ScriptValue = ["grants": 1, "names": ["Ann", 2.5, true]]
        let text = #"{"table":[{"name":"grants","value":{"integer":1}},{"name":"names","value":{"table":[{"index":1,"value":{"string":"Ann"}},{"index":2,"value":{"number":2.5}},{"index":3,"value":{"boolean":true}}]}}]}"#
        #expect(try JSONDecoder().decode(ScriptValue.self, from: Data(text.utf8)) == value)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(decoding: try encoder.encode(value), as: UTF8.self) == text)
    }
}
