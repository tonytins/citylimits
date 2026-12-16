# How connections are sealed

This is the start of the protocol a player and a region's host will talk over: who each is, the invite that brings them together, and the lines that begin a connection and seal the rest. Nothing listens or connects yet; that's the next step of [online play](./ROADMAP.md#yokohama-online-play).

What it's for: nobody on the way can read what's sent, change it without its being noticed, or pass for either side. There are no certificates and no central server to trust. The code is `citylimits-server/Sources/CityLimitsNetwork/`, over Apple's swift-crypto.

Nobody outside the project has reviewed it. The parts are standard and the handshake is a published one, but putting them together is ours.

## Key exchanges

| Name | What it is | Public key | Locked secret |
|---|---|---:|---:|
| `hybrid` | X-Wing, [draft-connolly-cfrg-xwing-kem](https://datatracker.ietf.org/doc/draft-connolly-cfrg-xwing-kem/): X25519 and ML-KEM-768 | 1,216 bytes | 1,120 bytes |
| `classical` | X25519 alone | 32 bytes | 32 bytes |

Either way, anyone can make a secret and lock it to a public key, and only that key's private half opens it. The hybrid holds while either of its halves does, so a recording made today stays shut to a future quantum computer unless ML-KEM is broken too. X-Wing is still a draft; a change to it would make a new `hybrid` under a new protocol version.

Linux always has the hybrid. A Mac has it from macOS 26, and before that uses `classical`.

In `classical`, the side locking a secret makes an X25519 key for the occasion, and its public half is the locked secret. The secret is 32 bytes of HKDF-SHA-256, with no salt, over the X25519 result, with the info `citylimits/1 x25519`, then the locked secret, then the public key.

## Identities

A player and a host each have an identity, made once and kept in a file only they can read: an X25519 key, and an X-Wing key if their system has it. Each is kept as its 32-byte seed. The file never leaves the computer. Whoever has a copy can pass for its owner, and an identity that's lost can't be made again.

A **fingerprint** names an identity: SHA-256 of the ASCII text `citylimits/1 identity `, with its last space, then the X25519 public key, then the X-Wing one if there is one. It covers both, so a hybrid key can't be taken out on the way unnoticed.

An identity made on a Mac older than macOS 26 stays classical after the Mac is updated. Giving it a hybrid key would make it another identity.

## Invites

```
citylimits://<address>:<port>/1/<hybrid or classical>/<fingerprint>/<code>
```

The fingerprint is the host's, 64 hexadecimal digits, and is what keeps anyone from passing for the host. The code is 16 random bytes as 32 digits. An IPv6 address goes in brackets. An invite is as private as the way it's sent: whoever reads it first can use its code, which is why the host is still asked whether to trust them.

## The handshake

Lines are UTF-8 text ending with `\n`, at most 8,192 bytes without it. Four begin a connection:

| | Line | What its base64 holds |
|---|---|---|
| 1 | player: `hello citylimits/1 <hybrid or classical> <base64>` | `e` |
| 2 | host: `shake <base64>` | `ekem`, `s` |
| 3 | player: `shake <base64>` | `skem`, `s` |
| 4 | host: `shake <base64>` | `skem` |

It's `pqXX` from [Post-Quantum Noise](https://eprint.iacr.org/2022/539), by Yawning Angel, Benjamin Dowling, Andreas Hülsing, Peter Schwabe, and Florian Weber, which replaces the Diffie-Hellman of the [Noise protocol](https://noiseprotocol.org/noise.html)'s XX with locked secrets:

- `e` is a public key the player made for this connection.
- `ekem` is a secret locked to it, in the clear. The secret then goes into the state with Noise's `MixKey`.
- `s` is the sender's public identity, X25519 key then X-Wing key, sealed with `EncryptAndHash`.
- `skem` is a secret locked to the other side's identity key of the chosen kind, its bytes sealed with `EncryptAndHash`. Then the secret goes in with `MixKey`.
- Each line ends with an empty payload, as Noise has it: nothing in line 1, and a 16-byte tag in the others.

The rest is Noise's, revision 34. The name is `Noise_pqXX_XWing_ChaChaPoly_SHA256`, or `Noise_pqXX_25519_ChaChaPoly_SHA256`, and the prologue `citylimits/1 hybrid` or `citylimits/1 classical`.

What each side makes sure of:

- **The player** checks the host's identity against the fingerprint from the invite, or the one remembered, before sending anything of their own. That the host can write line 4 shows it has the private key.
- **The host** is sure of the player once their first sealed line opens, and takes nothing they say as theirs before that.
- **Neither is talked down.** The player uses the hybrid when both can. If the host's identity has a hybrid key after an invite that said `classical`, the player stops, and the host does the same for a player who has one and didn't use it. A host can also turn away anyone without it.

The throwaway key gives forward secrecy: someone who later gets both sides' identities still can't open a conversation they recorded.

## Sealed lines

Every line after those is `sealed <base64>`, in both directions: the line's text, sealed with ChaCha20-Poly1305 and followed by its 16-byte tag. A line has no line break in it and is at most 8,192 bytes before it's sealed, or 10,951 after.

The two keys come from Noise's `Split`: the first for the player's lines, the second for the host's. The nonce is four zero bytes, then how many lines went that way before, as a little-endian 64-bit number. It isn't sent, so a line that's dropped, repeated, moved, or changed doesn't open. The first that doesn't ends the connection.

What an onlooker still sees: the two addresses, when lines are sent and how long they are, and which key exchange is used.

## Recorded conversations

`citylimits-server/Tests/CityLimitsNetworkTests/Conversations/` has a whole conversation of each kind, which both sides play again in the tests. In each file:

- `!` is something that was random or secret: `player` and `host` their identities' seeds, `once` the seed of the player's throwaway key, and each `lock` a locked secret, then the secret, in the order they were made.
- `>` is a line the player sent, and `<` one the host did.
- `=` is what's inside the sealed line after it.

They were recorded on a Mac, so on Linux they check swift-crypto's own cryptography against Apple's. `check.py` beside them reads them with none of CityLimits' code, to check that they are what this page says.
