import CityLimitsCore
import Crypto
import Foundation
import Testing

@testable import CityLimitsNetwork

struct KeyExchangeTests {
    @Test(arguments: KeyExchange.allCases)
    func aLockedSecretOpensForItsKeyAlone(exchange: KeyExchange) throws {
        let key = try exchange.makeKey()
        #expect(key.publicKey.count == exchange.publicKeyBytes && key.seed.count == KeyExchange.seedBytes)
        let locked = try exchange.lock(to: key.publicKey)
        #expect(locked.bytes.count == exchange.lockedBytes)
        #expect(try key.open(locked.bytes) == locked.secret)
        #expect(try exchange.key(seed: key.seed).open(locked.bytes) == locked.secret)
        // Another key's is a wrong secret, or an error.
        #expect((try? exchange.makeKey().open(locked.bytes)) != locked.secret)
        #expect(try exchange.lock(to: key.publicKey).secret != locked.secret)
    }

    @Test(arguments: KeyExchange.allCases)
    func aKeyOfTheWrongSizeIsRefused(exchange: KeyExchange) throws {
        for count in [0, 31, 33] {
            #expect(throws: FormatError.self) { try exchange.lock(to: Data(count: count)) }
            #expect(throws: FormatError.self) { try exchange.key(seed: Data(count: count)) }
            #expect(throws: FormatError.self) { try exchange.makeKey().open(Data(count: count)) }
        }
    }

    /// A public key that makes the same secret whatever the other is.
    @Test func aKeyOfZeroesIsRefused() {
        #expect(throws: FormatError.self) { try KeyExchange.classical.lock(to: Data(count: 32)) }
    }
}
