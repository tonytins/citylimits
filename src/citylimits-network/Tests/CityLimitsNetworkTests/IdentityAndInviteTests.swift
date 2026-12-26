import CityLimitsCore
import Foundation
import Testing

@testable import CityLimitsNetwork

struct IdentityTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("citylimits-identity-\(UUID().uuidString)")

    private func withFile(_ body: (URL) throws -> Void) throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder.appendingPathComponent("deep/identity.json"))
    }

    @Test func anIdentityIsMadeOnceAndKeptForItsOwnerAlone() throws {
        try withFile { file in
            let made = try Identity.load(orMakeAt: file)
            #expect(made.publicIdentity.hasHybrid == KeyExchange.hasHybrid)
            #expect(try Identity.load(orMakeAt: file).publicIdentity == made.publicIdentity)
            let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
            #expect(permissions == 0o600)
            #expect(try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path) == ["identity.json"])
        }
    }

    @Test func aFileThatCannotBeReadIsLeftAlone() throws {
        try withFile { file in
            _ = try Identity.load(orMakeAt: file)
            let seed = String(repeating: "0a", count: 32)
            for text in [
                "", "{}", #"{"format":"citylimits-identity","version":2,"classical":"\#(seed)"}"#, #"{"format":"citylimits-identity","version":1}"#,
                #"{"format":"citylimits-identity","version":1,"classical":"0a"}"#, #"{"format":"citylimits-identity","version":1,"classical":"\#(seed)","hybrid":"zz"}"#,
                String(repeating: " ", count: 5000),
            ] {
                try text.write(to: file, atomically: true, encoding: .utf8)
                #expect(throws: FormatError.self, "\(text.prefix(80))") { try Identity.load(orMakeAt: file) }
                #expect(try String(contentsOf: file, encoding: .utf8) == text)
            }
            // A folder in its place isn't a missing file either.
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
            #expect(throws: FormatError.self) { try Identity.load(orMakeAt: file) }
        }
    }
}

struct InviteTests {
    private static let host = try! Identity.make().publicIdentity

    @Test(arguments: ["example.org", "192.168.1.20", "fd00::1", "::ffff:10.0.0.1"])
    func anInviteReadsBackAsItWasPasted(address: String) throws {
        let invite = try Invite(address: address, port: 2026, host: Self.host)
        #expect(try Invite(text: invite.text) == invite)
        #expect(try Invite(text: "\n  \(invite.text) ") == invite)
        #expect(invite.exchange == (Self.host.hasHybrid ? .hybrid : .classical) && invite.fingerprint == Self.host.fingerprint)
        #expect(try Invite(address: address, port: 2026, host: Self.host).code != invite.code)
    }

    @Test func anInviteThatWasChangedOrCutShortIsRefused() throws {
        let text = try Invite(address: "example.org", port: 2026, host: Self.host).text
        let changed = [
            "", "example.org", String(text.dropLast()), String(text.dropLast(33)), text + "/", text + "0", text.uppercased(),
            text.replacingOccurrences(of: "example.org", with: ""), text.replacingOccurrences(of: "example.org", with: "fd00::1"),
            text.replacingOccurrences(of: "example.org", with: "[example.org]"), text.replacingOccurrences(of: "example.org", with: "a@b"),
            text.replacingOccurrences(of: ":2026", with: ""), text.replacingOccurrences(of: ":2026", with: ":0"), text.replacingOccurrences(of: ":2026", with: ":65536"),
            text.replacingOccurrences(of: "/1/", with: "/2/"), text.replacingOccurrences(of: "hybrid", with: "none"), text + String(repeating: "0", count: 5000),
        ]
        for text in changed { #expect(throws: FormatError.self, "\(text.prefix(200))") { try Invite(text: text) } }
        // Cut short before its version, it isn't taken for another version's.
        let start = "citylimits://example.org:2026"
        for text in [start, start + "/"] {
            #expect(throws: FormatError("Part of the invite is missing or changed.")) { try Invite(text: text) }
        }
        for (address, port) in [("", 1), ("a b", 1), ("a/b", 1), ("example.org", 0), ("example.org", 70000)] {
            #expect(throws: FormatError.self) { try Invite(address: address, port: port, host: Self.host) }
        }
    }
}
